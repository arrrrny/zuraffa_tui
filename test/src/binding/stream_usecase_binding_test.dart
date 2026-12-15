import 'dart:async';

import 'package:test/test.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/binding/binding.dart';

void main() {
  group('StreamPortBinding (FR-007, SC-004)', () {
    test('A11 / U26: subscribes to a TuiStreamPort, propagates each successful '
        'domain value into the screen via onValue, with no developer-written '
        'listener and no TUI-local duplicate store', () async {
      final events = <String>[];
      final port = _FakeStreamPort<String, String>(
        (params, context) => Stream.fromIterable(['a', 'b', 'c']),
      );

      final binding = StreamPortBinding<String, String>(
        port: port,
        params: 'p',
        onValue: events.add,
      );

      binding.start();
      // Give the stream subscription a turn to pump events.
      await Future<void>.delayed(Duration.zero);

      expect(events, ['a', 'b', 'c']);
      expect(binding.value, 'c');
      expect(binding.state.hasFailure, isFalse);

      binding.dispose();
    });

    test(
      'A12: on failure, exposes a renderable failure state while retaining '
      'the last successful value; non-terminal source remains subscribed',
      () async {
        final events = <Object?>[];
        final controller = StreamController<String>.broadcast();
        final port = _FakeStreamPort<String, String>(
          (params, context) => controller.stream,
        );

        final binding = StreamPortBinding<String, String>(
          port: port,
          params: 'p',
          onValue: (v) => events.add(v),
          onFailure: (f) => events.add(f),
        );

        binding.start();
        await Future<void>.delayed(Duration.zero);

        // First: success.
        controller.add('first');
        await Future<void>.delayed(Duration.zero);
        expect(binding.value, 'first');
        expect(binding.state.hasFailure, isFalse);

        // Inject an unwrapped AppFailure (the v8 port error contract) — the
        // binding observes it while retaining the last successful value.
        controller.addError(AppFailure.unexpected(message: 'boom'));
        await Future<void>.delayed(Duration.zero);
        expect(binding.state.hasFailure, isTrue);
        expect(
          binding.value,
          'first',
          reason: 'last successful value must be retained on failure',
        );
        expect(
          events,
          containsAll(['first', predicate((f) => f is AppFailure)]),
        );

        // FR-007: "a non-terminal source remains subscribed" — the binding
        // has not auto-disposed after the failure.
        expect(
          binding.cancelToken.isCancelled,
          isFalse,
          reason: 'binding must NOT auto-cancel on failure',
        );

        await controller.close();
        binding.dispose();
      },
    );

    test('mount records an unwrapped AppFailure, retains the last value and '
        'keeps the non-terminal source subscribed', () async {
      final controller = StreamController<String>.broadcast();
      final port = _FakeStreamPort<String, String>(
        (params, context) => controller.stream,
      );

      final binding = StreamPortBinding<String, String>(
        port: port,
        params: 'p',
      );

      await binding.mount();
      controller.add('first');
      await Future<void>.delayed(Duration.zero);
      expect(binding.value, 'first');

      controller.addError(AppFailure.unexpected(message: 'boom'));
      await Future<void>.delayed(Duration.zero);

      expect(binding.state.hasFailure, isTrue);
      expect(binding.value, 'first');
      expect(binding.cancelToken.isCancelled, isFalse);
      expect(controller.hasListener, isTrue);

      binding.dispose();
      await controller.close();
    });

    test('A13 / U25: on screen disposal, the binding unsubscribes and cancels '
        'any in-flight refresh', () async {
      final controller = StreamController<String>.broadcast();
      var subscribed = false;
      var cancelled = false;
      final port = _FakeStreamPort<String, String>((params, context) {
        subscribed = true;
        context.cancellation.onCancel.whenComplete(() => cancelled = true);
        return controller.stream;
      });

      final binding = StreamPortBinding<String, String>(
        port: port,
        params: 'p',
      );

      binding.start();
      await Future<void>.delayed(Duration.zero);
      expect(subscribed, isTrue);

      binding.dispose();
      await Future<void>.delayed(Duration.zero);

      expect(
        cancelled,
        isTrue,
        reason: 'dispose MUST cancel the binding\'s CancellationToken',
      );
      expect(
        controller.hasListener,
        isFalse,
        reason: 'dispose MUST unsubscribe from the stream',
      );

      await controller.close();
    });

    test('A18: parent context cancellation propagates to the binding', () {
      final parent = ZfaContext.root();
      final port = _FakeStreamPort<String, String>(
        (params, context) => const Stream.empty(),
      );

      final binding = StreamPortBinding<String, String>(
        port: port,
        params: 'p',
        context: parent,
      );

      binding.start();
      expect(binding.cancelToken.isCancelled, isFalse);

      // Cancel the parent — the child must follow.
      parent.cancellation.cancel('user quit');
      expect(binding.cancelToken.isCancelled, isTrue);

      binding.dispose();
    });
  });

  group('RequestPortBinding (FR-007, U28)', () {
    test('A11: refresh() invokes the port and propagates the result; the '
        'state transitions initial → inFlight → value', () async {
      final port = _FakeRequestPort<int, String>(
        (params, context) async => const Ok<int, AppFailure>(42),
      );

      final events = <int>[];
      final binding = RequestPortBinding<int, String>(
        port: port,
        params: 'p',
        onValue: events.add,
      );

      expect(binding.state.isInitial, isTrue);

      await binding.mount();

      expect(events, [42]);
      expect(binding.value, 42);
      expect(binding.state.isInFlight, isFalse);
      expect(binding.state.hasFailure, isFalse);
    });

    test('A12: failure retains the last successful value', () async {
      var callCount = 0;
      final port = _FakeRequestPort<int, String>((params, context) async {
        callCount++;
        if (callCount == 1) return const Ok<int, AppFailure>(100);
        return Err<int, AppFailure>(
          AppFailure.unexpected(message: 'refresh failed'),
        );
      });

      final binding = RequestPortBinding<int, String>(port: port, params: 'p');

      await binding.mount();
      expect(binding.value, 100);
      expect(binding.state.hasFailure, isFalse);

      await binding.refresh();
      expect(binding.value, 100, reason: 'last value retained on failure');
      expect(binding.state.hasFailure, isTrue);
      expect(binding.state.failure, isA<UnexpectedFailure>());
    });

    test('start() fires the initial refresh fire-and-forget and propagates '
        'the result', () async {
      final port = _FakeRequestPort<int, String>(
        (params, context) async => const Ok<int, AppFailure>(7),
      );

      final events = <int>[];
      final binding = RequestPortBinding<int, String>(
        port: port,
        params: 'p',
        onValue: events.add,
      );

      expect(binding.state.isInitial, isTrue);

      binding.start();
      // start() is synchronous; let the fired refresh complete.
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(events, [7]);
      expect(binding.value, 7);
      expect(binding.state.hasFailure, isFalse);
    });

    test('start() is idempotent: a second call does not trigger a second '
        'refresh', () async {
      var calls = 0;
      final port = _FakeRequestPort<int, String>((params, context) async {
        calls++;
        return Ok<int, AppFailure>(calls);
      });

      final binding = RequestPortBinding<int, String>(port: port, params: 'p');

      binding.start();
      binding.start();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(calls, 1, reason: 'second start() must be a no-op');
    });

    test('a cancelled context does not start a refresh', () async {
      var calls = 0;
      final parent = ZfaContext.root();
      final port = _FakeRequestPort<int, String>((params, context) async {
        calls++;
        return const Ok<int, AppFailure>(1);
      });
      final binding = RequestPortBinding<int, String>(
        port: port,
        params: 'p',
        context: parent,
      );

      parent.cancellation.cancel('quit');
      await binding.refresh();

      expect(calls, 0);
      binding.dispose();
    });
  });

  group('RepositoryBinding (FR-007, U27)', () {
    test('observes a repository stream / notifier', () async {
      final events = <int>[];
      final controller = StreamController<int>.broadcast();
      final binding = RepositoryBinding<int>(
        source: (context) => controller.stream,
        onValue: events.add,
      );

      await binding.mount();
      controller.add(1);
      controller.add(2);
      await Future<void>.delayed(Duration.zero);

      expect(events, [1, 2]);
      expect(binding.value, 2);

      binding.dispose();
      expect(controller.hasListener, isFalse);
      await controller.close();
    });
  });
}

/// A minimal fake [TuiStreamPort] delegating to a function.
class _FakeStreamPort<T, P> implements TuiStreamPort<T, P> {
  _FakeStreamPort(this._fn);

  final Stream<T> Function(P params, ZfaContext context) _fn;

  @override
  Stream<T> call(P params, ZfaContext context) => _fn(params, context);
}

/// A minimal fake [TuiRequestPort] delegating to a function, so tests can
/// simulate both the `Ok` and `Err` paths uniformly.
class _FakeRequestPort<T, P> implements TuiRequestPort<T, P> {
  _FakeRequestPort(this._fn);

  final Future<Result<T, AppFailure>> Function(P params, ZfaContext context)
  _fn;

  @override
  Future<Result<T, AppFailure>> call(P params, ZfaContext context) =>
      _fn(params, context);
}
