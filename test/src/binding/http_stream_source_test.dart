import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:test/test.dart';
import 'package:zuraffa_tui/src/binding/http_stream_source.dart';

void main() {
  group('HttpBackoff', () {
    test('grows exponentially and caps at maxDelay without jitter', () {
      final backoff = HttpBackoff(
        initialDelay: const Duration(milliseconds: 100),
        maxDelay: const Duration(milliseconds: 500),
        multiplier: 2,
        jitter: 0,
      );

      expect(backoff.delayFor(0), const Duration(milliseconds: 100));
      expect(backoff.delayFor(1), const Duration(milliseconds: 200));
      expect(backoff.delayFor(2), const Duration(milliseconds: 400));
      expect(backoff.delayFor(3), const Duration(milliseconds: 500));
      expect(backoff.delayFor(10), const Duration(milliseconds: 500));
    });

    test('applies jitter inside the configured bounds', () {
      final backoff = HttpBackoff(
        initialDelay: const Duration(milliseconds: 100),
        maxDelay: const Duration(seconds: 1),
        multiplier: 2,
        jitter: 0.5,
        random: Random(7),
      );

      for (var attempt = 0; attempt < 6; attempt++) {
        final uncapped = 100000 * pow(2, attempt);
        final ceiling = min(uncapped, 1000000).toDouble();
        final delay = backoff.delayFor(attempt).inMicroseconds;

        expect(
          delay,
          greaterThanOrEqualTo((ceiling * 0.5).floor()),
          reason: 'attempt $attempt stays above the jitter floor',
        );
        expect(
          delay,
          lessThanOrEqualTo(ceiling.ceil()),
          reason: 'attempt $attempt stays below the exponential ceiling',
        );
      }
    });
  });

  group('HttpStreamSource (SSE)', () {
    test('decodes data events, exposes connecting -> live, and tracks the last '
        'event id', () async {
      final transport = _FakeTransport();
      final body = StreamController<List<int>>();
      transport.enqueue(() async => _response(body.stream));

      final values = <String>[];
      final statuses = <HttpStreamStatus>[];
      final source = HttpStreamSource<String>(
        uri: Uri.parse('https://example.test/events'),
        decode: (payload) => payload,
        transport: transport,
      );
      source.statusChanges.listen(statuses.add);

      final subscription = source.listen(values.add);
      await _settle();

      expect(source.status, HttpStreamStatus.live);
      expect(transport.requests.single['Accept'], 'text/event-stream');

      body.add(utf8.encode('id: 7\ndata: hello\n\n'));
      await _settle();

      expect(values, ['hello']);
      expect(source.lastEventId, '7');

      await subscription.cancel();
      await body.close();
      expect(statuses, [HttpStreamStatus.connecting, HttpStreamStatus.live]);
    });

    test('reconnects after a dropped connection with backoff and resumes from '
        'the last event id', () async {
      final transport = _FakeTransport();
      final first = StreamController<List<int>>();
      final second = StreamController<List<int>>();
      transport.enqueue(() async => _response(first.stream));
      transport.enqueue(() async => _response(second.stream));

      final statuses = <HttpStreamStatus>[];
      final values = <String>[];
      final source = HttpStreamSource<String>(
        uri: Uri.parse('https://example.test/events'),
        decode: (payload) => payload,
        transport: transport,
        backoff: HttpBackoff(
          initialDelay: const Duration(milliseconds: 1),
          maxDelay: const Duration(milliseconds: 4),
          jitter: 0,
        ),
      );
      source.statusChanges.listen(statuses.add);

      final subscription = source.listen(values.add);
      await _settle();

      first.add(utf8.encode('id: 11\ndata: one\n\n'));
      await _settle();
      await first.close();
      await _settle(const Duration(milliseconds: 20));

      expect(transport.requestCount, 2);
      expect(transport.requests[1]['Last-Event-ID'], '11');
      expect(source.status, HttpStreamStatus.live);

      second.add(utf8.encode('data: two\n\n'));
      await _settle();

      expect(values, ['one', 'two']);
      expect(statuses, [
        HttpStreamStatus.connecting,
        HttpStreamStatus.live,
        HttpStreamStatus.retrying,
        HttpStreamStatus.live,
      ]);

      await subscription.cancel();
      await second.close();
    });

    test(
      'cancelling the subscription closes the underlying connection',
      () async {
        final transport = _FakeTransport();
        final body = StreamController<List<int>>();
        var bodyCancelled = false;
        var connectionClosed = false;
        body.onCancel = () => bodyCancelled = true;
        transport.enqueue(
          () async => _response(
            body.stream,
            close: () async => connectionClosed = true,
          ),
        );

        final source = HttpStreamSource<String>(
          uri: Uri.parse('https://example.test/events'),
          decode: (payload) => payload,
          transport: transport,
        );

        final subscription = source.listen((_) {});
        await _settle();
        expect(bodyCancelled, isFalse);

        await subscription.cancel();
        await _settle();

        expect(bodyCancelled, isTrue);
        expect(connectionClosed, isTrue);
        expect(
          transport.requestCount,
          1,
          reason: 'a cancelled source must not schedule a reconnect',
        );

        await body.close();
      },
    );

    test('exposes failed and stops reconnecting after maxAttempts', () async {
      final transport = _FakeTransport();
      transport.enqueue(
        () async => _response(const Stream.empty(), statusCode: 500),
      );
      transport.enqueue(
        () async => _response(const Stream.empty(), statusCode: 500),
      );

      final statuses = <HttpStreamStatus>[];
      final errors = <Object>[];
      final source = HttpStreamSource<String>(
        uri: Uri.parse('https://example.test/events'),
        decode: (payload) => payload,
        transport: transport,
        maxAttempts: 2,
        backoff: HttpBackoff(
          initialDelay: const Duration(milliseconds: 1),
          maxDelay: const Duration(milliseconds: 2),
          jitter: 0,
        ),
      );
      source.statusChanges.listen(statuses.add);

      final subscription = source.listen((_) {}, onError: errors.add);
      await _settle(const Duration(milliseconds: 20));

      expect(transport.requestCount, 2);
      expect(source.status, HttpStreamStatus.failed);
      expect(statuses, [
        HttpStreamStatus.connecting,
        HttpStreamStatus.retrying,
        HttpStreamStatus.failed,
      ]);
      expect(errors, hasLength(1));

      await subscription.cancel();
    });

    test('a non-retryable HTTP status fails immediately', () async {
      final transport = _FakeTransport();
      transport.enqueue(
        () async => _response(const Stream.empty(), statusCode: 404),
      );

      final statuses = <HttpStreamStatus>[];
      final source = HttpStreamSource<String>(
        uri: Uri.parse('https://example.test/events'),
        decode: (payload) => payload,
        transport: transport,
        backoff: HttpBackoff(
          initialDelay: const Duration(milliseconds: 1),
          jitter: 0,
        ),
      );
      source.statusChanges.listen(statuses.add);

      final subscription = source.listen((_) {}, onError: (_) {});
      await _settle();

      expect(transport.requestCount, 1);
      expect(source.status, HttpStreamStatus.failed);
      expect(statuses, [HttpStreamStatus.connecting, HttpStreamStatus.failed]);

      await subscription.cancel();
    });

    test(
      'sends a caller-provided last event id on the first request',
      () async {
        final transport = _FakeTransport();
        final body = StreamController<List<int>>();
        transport.enqueue(() async => _response(body.stream));

        final source = HttpStreamSource<String>(
          uri: Uri.parse('https://example.test/events'),
          decode: (payload) => payload,
          transport: transport,
          lastEventId: '42',
        );

        final subscription = source.listen((_) {});
        await _settle();

        expect(transport.requests.single['Last-Event-ID'], '42');

        await subscription.cancel();
        await body.close();
      },
    );
  });

  group('HttpStreamSource (polling)', () {
    test('re-reads a plain JSON endpoint on a period', () async {
      final transport = _FakeTransport();
      transport.enqueue(
        () async => _response(Stream.value(utf8.encode('{"n": 1}'))),
      );
      transport.enqueue(
        () async => _response(Stream.value(utf8.encode('{"n": 2}'))),
      );
      final third = StreamController<List<int>>();
      transport.enqueue(() async => _response(third.stream));

      final values = <int>[];
      final source = HttpStreamSource<int>(
        uri: Uri.parse('https://example.test/data.json'),
        decode: (payload) =>
            (jsonDecode(payload) as Map<String, dynamic>)['n'] as int,
        transport: transport,
        pollInterval: const Duration(milliseconds: 1),
      );

      final subscription = source.listen(values.add);
      await _settle(const Duration(milliseconds: 30));

      expect(values, [1, 2]);
      expect(transport.requestCount, 3);
      expect(transport.requests.first.containsKey('Accept'), isFalse);
      expect(source.status, HttpStreamStatus.live);

      await subscription.cancel();
      await third.close();
    });

    test('cancelling a poll closes the in-flight connection', () async {
      final transport = _FakeTransport();
      final body = StreamController<List<int>>();
      var bodyCancelled = false;
      body.onCancel = () => bodyCancelled = true;
      transport.enqueue(() async => _response(body.stream));

      final source = HttpStreamSource<int>(
        uri: Uri.parse('https://example.test/data.json'),
        decode: int.parse,
        transport: transport,
        pollInterval: const Duration(milliseconds: 1),
      );

      final subscription = source.listen((_) {});
      await _settle();

      await subscription.cancel();
      await _settle();

      expect(bodyCancelled, isTrue);
      expect(transport.requestCount, 1);

      await body.close();
    });
  });
}

/// Polls the event loop until queued microtasks and timers have run.
Future<void> _settle([Duration wait = Duration.zero]) async {
  await Future<void>.delayed(wait);
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HttpStreamResponse _response(
  Stream<List<int>> body, {
  int statusCode = 200,
  Future<void> Function()? close,
}) => HttpStreamResponse(statusCode: statusCode, body: body, close: close);

/// A transport whose responses are queued up front and recorded per request.
class _FakeTransport implements HttpStreamTransport {
  final List<Map<String, String>> requests = <Map<String, String>>[];
  final List<FutureOr<HttpStreamResponse> Function()> _responses =
      <FutureOr<HttpStreamResponse> Function()>[];

  int get requestCount => requests.length;

  void enqueue(FutureOr<HttpStreamResponse> Function() response) {
    _responses.add(response);
  }

  @override
  Future<HttpStreamResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    requests.add(headers);
    if (_responses.isEmpty) {
      throw StateError('no queued response for $uri');
    }
    return _responses.removeAt(0)();
  }
}
