import 'dart:async';

import 'package:test/test.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/binding/binding.dart';
import 'package:zuraffa_tui/src/command/flash_host.dart';
import 'package:zuraffa_tui/src/module/tui_module.dart';
import 'package:zuraffa_tui/src/runtime/ticker.dart';

/// A [TuiStreamPort] over a caller-supplied stream function.
class _FakeStreamPort<T, P> implements TuiStreamPort<T, P> {
  _FakeStreamPort(this._open);

  final Stream<T> Function(P params, ZfaContext context) _open;

  @override
  Stream<T> call(P params, ZfaContext context) => _open(params, context);
}

void main() {
  group('BindingState carries one AsyncSlice (ZFA007)', () {
    test('every factory maps onto the slice variants', () {
      final initial = BindingState<int>.initial();
      expect(initial.slice, isA<AsyncSliceIdle<int>>());
      expect(initial.isInitial, isTrue);
      expect(initial.isInFlight, isFalse);
      expect(initial.hasValue, isFalse);

      final ready = BindingState<int>.value(7);
      expect(ready.slice, isA<AsyncSliceReady<int>>());
      expect(ready.value, 7);
      expect(ready.isInitial, isFalse);
      expect(ready.isInFlight, isFalse);

      final refreshing = BindingState<int>.inFlight(7);
      expect(refreshing.slice, isA<AsyncSliceReady<int>>());
      expect((refreshing.slice as AsyncSliceReady<int>).isRefreshing, isTrue);
      expect(refreshing.value, 7);
      expect(refreshing.isInFlight, isTrue);

      final loading = BindingState<int>.inFlight(null);
      expect(loading.slice, isA<AsyncSliceLoading<int>>());
      expect(loading.value, isNull);
      expect(loading.isInFlight, isTrue);

      final failed = BindingState<int>.failure(
        AppFailure.unexpected(message: 'boom'),
        previousValue: 7,
      );
      expect(failed.slice, isA<AsyncSliceFailed<int>>());
      expect(failed.hasFailure, isTrue);
      expect(failed.value, 7, reason: 'staleData keeps the last good value');
      expect(failed.isInFlight, isFalse);
    });

    test('the binding state is a ZfaSignal that an effect observes', () async {
      final controller = StreamController<String>.broadcast();
      final binding = StreamPortBinding<String, String>(
        port: _FakeStreamPort<String, String>(
          (params, context) => controller.stream,
        ),
        params: 'p',
      );
      final seen = <BindingState<String>>[];
      final effect = ZfaEffect(
        binding,
        () => seen.add(binding.stateSignal.value),
      );

      binding.start();
      controller.add('first');
      await Future<void>.delayed(Duration.zero);

      expect(seen.first.isInitial, isTrue);
      expect(seen.last.slice, isA<AsyncSliceReady<String>>());
      expect(seen.last.value, 'first');

      effect.dispose();
      binding.dispose();
      await controller.close();
    });
  });

  group('Ticker lifecycle', () {
    test('is a phase enum and the tick count is a signal', () {
      var now = DateTime(2026);
      final scheduled = <void Function()>[];
      final ticker = Ticker(
        const Duration(seconds: 1),
        () {},
        clock: () => now,
        schedule: (delay, callback) {
          scheduled.add(callback);
          return () {};
        },
      );
      addTearDown(ticker.dispose);

      expect(ticker.phase, TickerPhase.running);
      expect(ticker.enabled, isTrue);

      final seen = <int>[];
      final effect = ZfaEffect(ticker, () => seen.add(ticker.ticks.value));
      addTearDown(effect.dispose);

      now = now.add(const Duration(seconds: 1));
      scheduled.removeAt(0)();

      expect(ticker.tickCount, 1);
      expect(seen, [0, 1]);

      ticker.enabled = false;
      expect(ticker.phase, TickerPhase.paused);
      expect(ticker.enabled, isFalse);

      // A full period elapses while paused; resuming fires one catch-up tick.
      now = now.add(const Duration(seconds: 1));
      ticker.enabled = true;
      expect(ticker.phase, TickerPhase.running);
      // The catch-up tick fires because a full period elapsed while paused.
      expect(ticker.tickCount, 2);

      ticker.dispose();
      expect(ticker.phase, TickerPhase.disposed);
      expect(ticker.isDisposed, isTrue);
      expect(ticker.enabled, isFalse);
    });
  });

  group('TuiModule lifecycle', () {
    test('is an AsyncSlice through start and stop', () async {
      final module = TuiModule(requireTty: false);
      expect(module.lifecycle, isA<AsyncSliceIdle<void>>());
      expect(module.isStarted, isFalse);

      final result = await module.start(ZfaContext.root());
      expect(result.isOk, isTrue);
      expect(module.lifecycle, isA<AsyncSliceReady<void>>());
      expect(module.isStarted, isTrue);

      await module.stop();
      expect(module.lifecycle, isA<AsyncSliceIdle<void>>());
      expect(module.isStarted, isFalse);
    });

    test('a cancelled start records the typed failure', () async {
      final context = ZfaContext.root();
      context.cancellation.cancel('operator quit');
      final module = TuiModule(requireTty: false);

      final result = await module.start(context);

      expect(result.isErr, isTrue);
      expect(module.lifecycle, isA<AsyncSliceFailed<void>>());
      final slice = module.lifecycle as AsyncSliceFailed<void>;
      expect(slice.failure, same(result.errorOrNull));
      expect(module.isStarted, isFalse);
    });
  });

  group('FlashNotifier', () {
    test('the current message is a signal an effect observes', () {
      final flash = FlashNotifier();
      final seen = <FlashNotice?>[];
      final effect = ZfaEffect(flash, () => seen.add(flash.notice.value));

      flash.show(const FlashNotice('saved'));
      expect(flash.current?.text, 'saved');
      expect(seen.last?.text, 'saved');

      flash.clear();
      expect(flash.current, isNull);
      expect(seen.last, isNull);

      effect.dispose();
      flash.dispose();
    });
  });
}
