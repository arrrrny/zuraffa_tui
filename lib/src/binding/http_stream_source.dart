/// HTTP/SSE stream sources for TUI bindings (issue #18).
///
/// A [HttpStreamSource] turns an HTTP endpoint into the `Stream<T>` a
/// [Binding] observes: either a Server-Sent Events stream or, with
/// [HttpStreamSource.pollInterval], a periodically polled JSON endpoint.
///
/// The transport is injectable ([HttpStreamTransport]) so tests drive it with
/// a fake; [IoHttpStreamTransport] is the `dart:io` default for real apps.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

/// The lifecycle status of a [HttpStreamSource], exposed for the UI.
enum HttpStreamStatus {
  /// An attempt is in flight and no connection has succeeded yet.
  connecting,

  /// The source is connected and delivering values.
  live,

  /// The connection dropped; the source is waiting out the backoff delay
  /// before its next attempt.
  retrying,

  /// The source gave up: retries were exhausted or the error was terminal.
  failed,
}

/// Exponential backoff with optional jitter, used between reconnects.
///
/// The delay for attempt `n` (0-based) is
/// `min(initialDelay * multiplier^n, maxDelay)` scaled by a jitter factor in
/// `[1 - jitter, 1]`. A [jitter] of `0` is deterministic; `0.5` spreads the
/// retries over the upper half of the exponential window so a fleet of
/// clients reconnecting at once does not stampede the endpoint.
class HttpBackoff {
  /// Creates a backoff policy.
  ///
  /// [random] is injectable so tests can make jitter reproducible.
  HttpBackoff({
    this.initialDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 30),
    this.multiplier = 2,
    this.jitter = 0.5,
    math.Random? random,
  }) : assert(jitter >= 0 && jitter <= 1, 'jitter must be in [0, 1]'),
       _random = random ?? math.Random();

  /// The delay before the first retry.
  final Duration initialDelay;

  /// The upper bound of any retry delay.
  final Duration maxDelay;

  /// The exponential growth factor between attempts.
  final double multiplier;

  /// The fraction of the window that is randomized, in `[0, 1]`.
  final double jitter;

  final math.Random _random;

  /// The delay to wait before retry number [attempt] (0-based).
  Duration delayFor(int attempt) {
    final exponential =
        initialDelay.inMicroseconds * math.pow(multiplier, attempt);
    final capped = math.min(
      exponential.toDouble(),
      maxDelay.inMicroseconds.toDouble(),
    );
    final factor = 1 - jitter + jitter * _random.nextDouble();
    return Duration(microseconds: (capped * factor).round());
  }
}

/// A streaming HTTP response body, as returned by [HttpStreamTransport].
class HttpStreamResponse {
  /// Creates a response.
  ///
  /// [close] is the connection teardown hook; cancelling [body] alone is
  /// enough for transports whose body stream owns the socket (the `dart:io`
  /// transport), while a fake can use [close] to observe cancellation.
  HttpStreamResponse({
    required this.statusCode,
    required this.body,
    this.headers = const <String, String>{},
    Future<void> Function()? close,
  }) : _close = close;

  /// The HTTP status code.
  final int statusCode;

  /// The response headers (lower-cased names when the transport provides
  /// them).
  final Map<String, String> headers;

  /// The response body bytes.
  final Stream<List<int>> body;

  final Future<void> Function()? _close;

  /// Releases the underlying connection.
  Future<void> close() => _close?.call() ?? Future<void>.value();
}

/// The injectable HTTP capability a [HttpStreamSource] consumes.
///
/// Implementations open one `GET` and hand back a [HttpStreamResponse] whose
/// [HttpStreamResponse.body] is cancelled to close the connection.
abstract interface class HttpStreamTransport {
  /// Opens a `GET` for [uri] with [headers].
  Future<HttpStreamResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  });
}

/// The default [HttpStreamTransport], backed by `dart:io`'s [HttpClient].
class IoHttpStreamTransport implements HttpStreamTransport {
  /// Creates a transport over [client] (a fresh [HttpClient] by default).
  IoHttpStreamTransport({HttpClient? client})
    : _client = client ?? HttpClient();

  final HttpClient _client;
  bool _closed = false;

  @override
  Future<HttpStreamResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    if (_closed) {
      throw StateError('IoHttpStreamTransport is closed');
    }
    final request = await _client.getUrl(uri);
    headers.forEach(request.headers.set);
    final response = await request.close();
    final responseHeaders = <String, String>{};
    response.headers.forEach(
      (name, values) => responseHeaders[name] = values.join(', '),
    );
    return HttpStreamResponse(
      statusCode: response.statusCode,
      headers: responseHeaders,
      // Cancelling this subscription tears down the socket.
      body: response,
    );
  }

  /// Closes the underlying client. Call once the source is disposed.
  void close() {
    if (_closed) return;
    _closed = true;
    _client.close(force: true);
  }
}

/// A `Stream<T>` backed by an SSE endpoint or a polled JSON endpoint.
///
/// - **SSE mode** (the default): `GET` [uri] with
///   `Accept: text/event-stream`, parse `data:` events and hand each payload to
///   [decode]. The `id:` field is tracked as [lastEventId] and replayed as the
///   `Last-Event-ID` request header on reconnect.
/// - **Polling mode** ([pollInterval] set): `GET` [uri] every
///   [pollInterval] and decode the whole body.
///
/// A dropped or failed connection is retried per [backoff] until
/// [maxAttempts] consecutive failures (never, when it is `null`) or a
/// non-retryable HTTP status. The lifecycle is exposed through [status] and
/// [statusChanges]. The stream is single-subscription; cancelling the
/// subscription closes the connection and stops all retries.
class HttpStreamSource<T> extends Stream<T> {
  /// Creates a source for [uri] decoding payloads with [decode].
  HttpStreamSource({
    required this.uri,
    required this.decode,
    required this.transport,
    this.headers = const <String, String>{},
    this.pollInterval,
    HttpBackoff? backoff,
    this.maxAttempts,
    String? lastEventId,
  }) : backoff = backoff ?? HttpBackoff(),
       _lastEventId = lastEventId;

  /// The endpoint to connect to.
  final Uri uri;

  /// Turns one payload (an SSE `data:` value or a whole polled body) into a
  /// domain value.
  final T Function(String payload) decode;

  /// The HTTP transport that opens connections.
  final HttpStreamTransport transport;

  /// Extra request headers; they override the defaults the source sets.
  final Map<String, String> headers;

  /// When set, the source polls [uri] every [pollInterval] instead of
  /// consuming SSE events.
  final Duration? pollInterval;

  /// The reconnect policy applied after a dropped connection.
  final HttpBackoff backoff;

  /// The number of consecutive failed attempts before the source gives up.
  ///
  /// `null` retries forever.
  final int? maxAttempts;

  String? _lastEventId;

  /// The id of the last SSE event seen, replayed on reconnect.
  String? get lastEventId => _lastEventId;

  HttpStreamStatus _status = HttpStreamStatus.connecting;

  /// The current lifecycle status.
  HttpStreamStatus get status => _status;

  final StreamController<HttpStreamStatus> _statusChanges =
      StreamController<HttpStreamStatus>.broadcast();

  /// Broadcast status transitions for the UI to render.
  ///
  /// Read [status] for the current value; this stream carries only changes.
  Stream<HttpStreamStatus> get statusChanges => _statusChanges.stream;

  late final StreamController<T> _controller = StreamController<T>(
    onListen: _start,
    onCancel: dispose,
  );

  StreamSubscription<Object?>? _bodySubscription;
  HttpStreamResponse? _response;
  Timer? _retryTimer;
  Timer? _pollTimer;
  Completer<void>? _pollDone;
  int _failures = 0;
  bool _cancelled = false;
  bool _closed = false;

  final List<String> _data = <String>[];

  @override
  StreamSubscription<T> listen(
    void Function(T event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _controller.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  void _start() {
    _emitStatus(HttpStreamStatus.connecting);
    unawaited(_attempt());
  }

  void _emitStatus(HttpStreamStatus next) {
    _status = next;
    if (!_statusChanges.isClosed) _statusChanges.add(next);
  }

  void _setStatus(HttpStreamStatus next) {
    if (_status == next) return;
    _emitStatus(next);
  }

  Map<String, String> _requestHeaders() => <String, String>{
    if (pollInterval == null) 'Accept': 'text/event-stream',
    if (pollInterval == null &&
        _lastEventId != null &&
        _lastEventId!.isNotEmpty)
      'Last-Event-ID': _lastEventId!,
    // Caller headers are spread last so they override the defaults above.
    ...headers,
  };

  Future<void> _attempt() async {
    if (_cancelled || _closed) return;

    HttpStreamResponse? response;
    try {
      response = await transport.get(uri, headers: _requestHeaders());
      if (_cancelled || _closed) {
        // The response body was never listened to or cancelled, so a
        // transport whose close() is a no-op (the dart:io one) would leak
        // the socket: cancel the body first, then close.
        await response.body.listen(null).cancel();
        await response.close();
        return;
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = HttpStreamException(
          'HTTP ${response.statusCode} for $uri',
          statusCode: response.statusCode,
        );
        await response.close();
        if (_isRetryable(response.statusCode)) {
          _scheduleRetry(error, StackTrace.current);
        } else {
          _fail(error, StackTrace.current);
        }
        return;
      }

      // Do not reset _failures here: a 2xx that closes without delivering
      // anything must still count toward maxAttempts. The reset happens once
      // the connection actually delivers (an SSE event, a polled body).
      _response = response;
      _setStatus(HttpStreamStatus.live);

      if (pollInterval != null) {
        await _poll(response);
      } else {
        _listenSse(response);
      }
    } on Object catch (error, stackTrace) {
      if (_cancelled || _closed) return;
      await response?.close();
      _scheduleRetry(error, stackTrace);
    }
  }

  static bool _isRetryable(int statusCode) =>
      statusCode == 408 || statusCode == 429 || statusCode >= 500;

  void _listenSse(HttpStreamResponse response) {
    _bodySubscription = response.body
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          _onLine,
          onError: _onConnectionLost,
          onDone: () => _onConnectionLost(
            HttpStreamException('SSE connection closed for $uri'),
            StackTrace.current,
          ),
          cancelOnError: true,
        );
  }

  Future<void> _poll(HttpStreamResponse response) async {
    final bytes = <int>[];
    final done = Completer<void>();
    _pollDone = done;
    _bodySubscription = response.body.listen(
      bytes.addAll,
      onError: (Object error, StackTrace stackTrace) {
        if (!done.isCompleted) done.completeError(error, stackTrace);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );

    try {
      await done.future;
      // The poll delivered a complete body: this connection succeeded.
      _failures = 0;
    } on Object catch (error, stackTrace) {
      if (_cancelled || _closed) return;
      await response.close();
      _response = null;
      _scheduleRetry(error, stackTrace);
      return;
    } finally {
      _bodySubscription = null;
      _pollDone = null;
    }

    if (_cancelled || _closed) return;
    await response.close();
    _response = null;

    try {
      final value = decode(utf8.decode(bytes, allowMalformed: true));
      if (!_cancelled && !_closed) _controller.add(value);
    } on Object catch (error, stackTrace) {
      if (!_cancelled && !_closed) _controller.addError(error, stackTrace);
    }

    if (_cancelled || _closed) return;
    _pollTimer = Timer(pollInterval!, () {
      _pollTimer = null;
      if (!_cancelled && !_closed) unawaited(_attempt());
    });
  }

  void _onLine(String line) {
    if (line.isEmpty) {
      _dispatchEvent();
      return;
    }
    // A line starting with ':' is an SSE comment.
    if (line.startsWith(':')) return;

    final colon = line.indexOf(':');
    final field = colon == -1 ? line : line.substring(0, colon);
    var value = colon == -1 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);

    switch (field) {
      case 'data':
        _data.add(value);
      case 'id':
        if (!value.contains('\u0000')) _lastEventId = value;
      // 'event' and 'retry' carry no meaning for a typed source yet.
    }
  }

  void _dispatchEvent() {
    if (_data.isEmpty) return;
    final payload = _data.join('\n');
    _data.clear();
    // A delivered event proves the connection works: reset the retry count.
    _failures = 0;
    if (_cancelled || _closed) return;
    try {
      _controller.add(decode(payload));
    } on Object catch (error, stackTrace) {
      // A bad payload is data-level noise: report it and keep the
      // connection open so later events still arrive.
      _controller.addError(error, stackTrace);
    }
  }

  void _onConnectionLost(Object error, StackTrace stackTrace) {
    if (_cancelled || _closed) return;
    // The stream ended mid-event: the SSE spec discards pending data, and a
    // kept buffer would be joined into the next connection's first event.
    _data.clear();
    _bodySubscription = null;
    final response = _response;
    _response = null;
    unawaited(response?.close() ?? Future<void>.value());
    _scheduleRetry(error, stackTrace);
  }

  void _scheduleRetry(Object error, StackTrace stackTrace) {
    if (_cancelled || _closed) return;
    _failures++;
    if (maxAttempts != null && _failures >= maxAttempts!) {
      _fail(error, stackTrace);
      return;
    }
    _setStatus(HttpStreamStatus.retrying);
    _retryTimer = Timer(backoff.delayFor(_failures - 1), () {
      _retryTimer = null;
      if (!_cancelled && !_closed) unawaited(_attempt());
    });
  }

  void _fail(Object error, StackTrace stackTrace) {
    if (_cancelled || _closed) return;
    _closed = true;
    _setStatus(HttpStreamStatus.failed);
    _controller.addError(error, stackTrace);
    unawaited(_controller.close());
    unawaited(_statusChanges.close());
  }

  /// Releases the source: cancels the live body subscription, stops the retry
  /// and poll timers and closes the status channel.
  ///
  /// Runs as the stream controller's `onCancel` and is also callable directly;
  /// the first call wins, later calls are no-ops. The body subscription is
  /// cancelled directly on the field so the analyzer's `cancel_subscriptions`
  /// check can see the cancellation.
  Future<void> dispose() async {
    if (_cancelled) return;
    _cancelled = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;

    final pollDone = _pollDone;
    if (pollDone != null && !pollDone.isCompleted) pollDone.complete();

    await _bodySubscription?.cancel();
    _bodySubscription = null;

    final response = _response;
    _response = null;
    await response?.close();

    if (!_statusChanges.isClosed) await _statusChanges.close();
  }
}

/// An HTTP or connection failure raised by a [HttpStreamSource].
class HttpStreamException implements Exception {
  /// Creates an exception with [message] and an optional HTTP status.
  HttpStreamException(this.message, {this.statusCode});

  /// The human-readable failure.
  final String message;

  /// The HTTP status code, when the failure was a response status.
  final int? statusCode;

  @override
  String toString() => 'HttpStreamException: $message';
}
