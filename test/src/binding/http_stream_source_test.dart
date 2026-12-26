import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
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
        'event id', () {
      fakeAsync((async) {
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
        async.flushMicrotasks();

        expect(source.status, HttpStreamStatus.live);
        expect(transport.requests.single['Accept'], 'text/event-stream');

        body.add(utf8.encode('id: 7\ndata: hello\n\n'));
        async.flushMicrotasks();

        expect(values, ['hello']);
        expect(source.lastEventId, '7');

        subscription.cancel();
        async.flushMicrotasks();
        body.close();
        async.flushMicrotasks();
        expect(statuses, [HttpStreamStatus.connecting, HttpStreamStatus.live]);
      });
    });

    test('reconnects after a dropped connection with backoff and resumes from '
        'the last event id', () {
      fakeAsync((async) {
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
        async.flushMicrotasks();

        first.add(utf8.encode('id: 11\ndata: one\n\n'));
        async.flushMicrotasks();
        first.close();
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 20));

        expect(transport.requestCount, 2);
        expect(transport.requests[1]['Last-Event-ID'], '11');
        expect(source.status, HttpStreamStatus.live);

        second.add(utf8.encode('data: two\n\n'));
        async.flushMicrotasks();

        expect(values, ['one', 'two']);
        expect(statuses, [
          HttpStreamStatus.connecting,
          HttpStreamStatus.live,
          HttpStreamStatus.retrying,
          HttpStreamStatus.live,
        ]);

        subscription.cancel();
        async.flushMicrotasks();
        second.close();
        async.flushMicrotasks();
      });
    });

    test('discards a partial event when the connection drops mid-event', () {
      fakeAsync((async) {
        final transport = _FakeTransport();
        final first = StreamController<List<int>>();
        final second = StreamController<List<int>>();
        transport.enqueue(() async => _response(first.stream));
        transport.enqueue(() async => _response(second.stream));

        final values = <String>[];
        final source = HttpStreamSource<String>(
          uri: Uri.parse('https://example.test/events'),
          decode: (payload) => payload,
          transport: transport,
          backoff: HttpBackoff(
            initialDelay: const Duration(milliseconds: 1),
            jitter: 0,
          ),
        );

        final subscription = source.listen(values.add);
        async.flushMicrotasks();

        // A data line with no terminating blank line, then a dropped
        // connection: the pending event must be discarded, not merged into
        // the next connection's first event.
        first.add(utf8.encode('data: par'));
        async.flushMicrotasks();
        first.close();
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 5));

        expect(transport.requestCount, 2);

        second.add(utf8.encode('data: tial\n\n'));
        async.flushMicrotasks();

        expect(values, ['tial']);

        subscription.cancel();
        async.flushMicrotasks();
        second.close();
        async.flushMicrotasks();
      });
    });

    // Teardown tests run on the real event loop: awaiting a
    // StreamSubscription.cancel() future never completes inside fakeAsync
    // (the SDK completes it through a root-zone microtask), and these tests
    // involve no timers, so awaiting the real futures is deterministic.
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
        await _drain();
        expect(bodyCancelled, isFalse);

        await subscription.cancel();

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

    test('cancelling while the connect is in flight cancels the response '
        'body', () async {
      final transport = _FakeTransport();
      final body = StreamController<List<int>>();
      var bodyCancelled = false;
      var connectionClosed = false;
      body.onCancel = () => bodyCancelled = true;
      final response = Completer<HttpStreamResponse>();
      transport.enqueue(() => response.future);

      final source = HttpStreamSource<String>(
        uri: Uri.parse('https://example.test/events'),
        decode: (payload) => payload,
        transport: transport,
      );

      final subscription = source.listen((_) {});
      await _drain();
      expect(transport.requestCount, 1);

      final cancelled = subscription.cancel();
      response.complete(
        _response(body.stream, close: () async => connectionClosed = true),
      );
      await cancelled;
      await _drain();

      expect(bodyCancelled, isTrue);
      expect(connectionClosed, isTrue);

      await body.close();
    });

    test('closes the response when the SSE body errors', () {
      fakeAsync((async) {
        final transport = _FakeTransport();
        final body = StreamController<List<int>>();
        var connectionClosed = false;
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
          backoff: HttpBackoff(
            initialDelay: const Duration(milliseconds: 1),
            jitter: 0,
          ),
        );

        final subscription = source.listen((_) {}, onError: (_) {});
        async.flushMicrotasks();

        body.addError(StateError('boom'));
        async.flushMicrotasks();

        expect(connectionClosed, isTrue);

        subscription.cancel();
        async.flushMicrotasks();
        body.close();
        async.flushMicrotasks();
      });
    });

    test('maxAttempts bounds a server that answers 200 and closes without '
        'delivering anything', () {
      fakeAsync((async) {
        final transport = _FakeTransport();
        transport.enqueue(() async => _response(const Stream.empty()));
        transport.enqueue(() async => _response(const Stream.empty()));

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

        final subscription = source.listen((_) {}, onError: errors.add);
        async.elapse(const Duration(milliseconds: 20));

        expect(transport.requestCount, 2);
        expect(source.status, HttpStreamStatus.failed);
        expect(errors, hasLength(1));

        subscription.cancel();
        async.flushMicrotasks();
      });
    });

    test('retries a retryable status and recovers on the next connection', () {
      fakeAsync((async) {
        final transport = _FakeTransport();
        transport.enqueue(
          () async => _response(const Stream.empty(), statusCode: 503),
        );
        final body = StreamController<List<int>>();
        transport.enqueue(() async => _response(body.stream));

        final values = <String>[];
        final source = HttpStreamSource<String>(
          uri: Uri.parse('https://example.test/events'),
          decode: (payload) => payload,
          transport: transport,
          backoff: HttpBackoff(
            initialDelay: const Duration(milliseconds: 1),
            jitter: 0,
          ),
        );

        final subscription = source.listen(values.add);
        async.flushMicrotasks();
        expect(source.status, HttpStreamStatus.retrying);

        async.elapse(const Duration(milliseconds: 10));
        expect(transport.requestCount, 2);
        expect(source.status, HttpStreamStatus.live);

        body.add(utf8.encode('data: ok\n\n'));
        async.flushMicrotasks();
        expect(values, ['ok']);

        subscription.cancel();
        async.flushMicrotasks();
        body.close();
        async.flushMicrotasks();
      });
    });

    test('exposes failed and stops reconnecting after maxAttempts', () {
      fakeAsync((async) {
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
        async.elapse(const Duration(milliseconds: 20));

        expect(transport.requestCount, 2);
        expect(source.status, HttpStreamStatus.failed);
        expect(statuses, [
          HttpStreamStatus.connecting,
          HttpStreamStatus.retrying,
          HttpStreamStatus.failed,
        ]);
        expect(errors, hasLength(1));

        subscription.cancel();
        async.flushMicrotasks();
      });
    });

    test('a non-retryable HTTP status fails immediately', () {
      fakeAsync((async) {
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
        async.flushMicrotasks();

        expect(transport.requestCount, 1);
        expect(source.status, HttpStreamStatus.failed);
        expect(statuses, [
          HttpStreamStatus.connecting,
          HttpStreamStatus.failed,
        ]);

        subscription.cancel();
        async.flushMicrotasks();
      });
    });

    test('sends a caller-provided last event id on the first request', () {
      fakeAsync((async) {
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
        async.flushMicrotasks();

        expect(transport.requests.single['Last-Event-ID'], '42');

        subscription.cancel();
        async.flushMicrotasks();
        body.close();
        async.flushMicrotasks();
      });
    });

    test('ignores an id containing a NUL character', () {
      fakeAsync((async) {
        final transport = _FakeTransport();
        final body = StreamController<List<int>>();
        transport.enqueue(() async => _response(body.stream));

        final values = <String>[];
        final source = HttpStreamSource<String>(
          uri: Uri.parse('https://example.test/events'),
          decode: (payload) => payload,
          transport: transport,
        );

        final subscription = source.listen(values.add);
        async.flushMicrotasks();

        body.add(utf8.encode('id: 1\u00002\ndata: x\n\n'));
        async.flushMicrotasks();

        expect(source.lastEventId, isNull);
        expect(values, ['x']);

        subscription.cancel();
        async.flushMicrotasks();
        body.close();
        async.flushMicrotasks();
      });
    });
  });

  group('HttpStreamSource (polling)', () {
    test('re-reads a plain JSON endpoint on a period', () {
      fakeAsync((async) {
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
        async.elapse(const Duration(milliseconds: 30));

        expect(values, [1, 2]);
        expect(transport.requestCount, 3);
        expect(transport.requests.first.containsKey('Accept'), isFalse);
        expect(source.status, HttpStreamStatus.live);

        subscription.cancel();
        async.flushMicrotasks();
        third.close();
        async.flushMicrotasks();
      });
    });

    test('retries a poll whose body errors', () {
      fakeAsync((async) {
        final transport = _FakeTransport();
        transport.enqueue(
          () async => _response(Stream.error(StateError('boom'))),
        );
        final second = StreamController<List<int>>();
        transport.enqueue(() async => _response(second.stream));

        final source = HttpStreamSource<int>(
          uri: Uri.parse('https://example.test/data.json'),
          decode: int.parse,
          transport: transport,
          pollInterval: const Duration(milliseconds: 5),
          backoff: HttpBackoff(
            initialDelay: const Duration(milliseconds: 1),
            jitter: 0,
          ),
        );

        final subscription = source.listen((_) {}, onError: (_) {});
        async.flushMicrotasks();
        expect(source.status, HttpStreamStatus.retrying);

        async.elapse(const Duration(milliseconds: 10));
        expect(transport.requestCount, 2);

        subscription.cancel();
        async.flushMicrotasks();
        second.close();
        async.flushMicrotasks();
      });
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
      await _drain();

      await subscription.cancel();

      expect(bodyCancelled, isTrue);
      expect(transport.requestCount, 1);

      await body.close();
    });
  });
}

/// Lets the real event loop run pending microtasks (a few zero-delay turns).
Future<void> _drain() async {
  for (var i = 0; i < 4; i++) {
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
