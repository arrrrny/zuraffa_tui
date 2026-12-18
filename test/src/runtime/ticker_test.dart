import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/zuraffa_tui.dart';

import '../../helpers/tui_harness.dart';

/// A clock the test moves by hand.
class _FakeClock {
  _FakeClock([DateTime? start]) : _now = start ?? DateTime.utc(2026, 1, 1);

  DateTime _now;

  DateTime now() => _now;

  void advance(Duration duration) => _now = _now.add(duration);
}

/// A scheduler the test fires by hand: each call records the requested delay
/// and callback, the returned cancel removes it.
class _ManualScheduler {
  final List<_ScheduledTick> pending = <_ScheduledTick>[];

  TickerCancel schedule(Duration delay, void Function() callback) {
    final tick = _ScheduledTick(delay, callback);
    pending.add(tick);
    return () => pending.remove(tick);
  }

  void fireNext() {
    final tick = pending.removeAt(0);
    tick.callback();
  }
}

class _ScheduledTick {
  _ScheduledTick(this.delay, this.callback);

  final Duration delay;
  final void Function() callback;
}

/// A mutable [nocterm.ValueListenable] so a test can rebuild a child in place
/// (the way a real parent updates it) instead of remounting the tree:
/// `mount()` always attaches a fresh root, so it can never exercise
/// `didUpdateComponent`.
class _MutableValue<T> extends nocterm.ValueListenable<T> {
  _MutableValue(this._value);

  T _value;
  final List<void Function()> _listeners = [];

  @override
  T get value => _value;

  void set(T value) {
    _value = value;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  @override
  void addListener(void Function() listener) => _listeners.add(listener);

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);
}

/// A leaf that reads the enclosing [TickerScope] without one, to pin the
/// error `of` throws outside a scope (the framework reports build errors
/// instead of rethrowing them, so the probe captures it itself).
class _OrphanProbe extends nocterm.StatelessComponent {
  const _OrphanProbe({this.capture});

  final void Function(Object error)? capture;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    expect(TickerScope.maybeOf(context), isNull);
    try {
      TickerScope.of(context);
    } catch (error) {
      capture?.call(error);
    }
    return const nocterm.Text('done');
  }
}

/// A leaf that depends on the enclosing [TickerScope] and renders the shared
/// ticker's tick count.
class _TickProbe extends nocterm.StatelessComponent {
  const _TickProbe({this.record});

  final void Function(Ticker)? record;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final ticker = TickerScope.of(context);
    record?.call(ticker);
    return nocterm.Text('ticks=${ticker.tickCount}');
  }
}

void main() {
  group('Ticker construction', () {
    test('rejects a non-positive period', () {
      expect(() => Ticker(Duration.zero, () {}), throwsArgumentError);
      expect(
        () => Ticker(const Duration(seconds: -1), () {}),
        throwsArgumentError,
      );
    });
  });

  group('Ticker', () {
    late _FakeClock clock;
    late _ManualScheduler scheduler;
    late int ticks;
    late Ticker ticker;

    Ticker create({bool enabled = true}) => ticker = Ticker(
      const Duration(seconds: 1),
      () => ticks++,
      enabled: enabled,
      clock: clock.now,
      schedule: scheduler.schedule,
    );

    setUp(() {
      clock = _FakeClock();
      scheduler = _ManualScheduler();
      ticks = 0;
    });

    tearDown(() => ticker.dispose());

    test('ticks at the period with a fake clock', () {
      create();

      expect(ticks, 0);
      expect(scheduler.pending.single.delay, const Duration(seconds: 1));

      clock.advance(const Duration(seconds: 1));
      scheduler.fireNext();

      expect(ticks, 1);
      expect(scheduler.pending.single.delay, const Duration(seconds: 1));
    });

    test('stays on the wall-clock grid when a tick fires late', () {
      create();

      clock.advance(const Duration(milliseconds: 1300));
      scheduler.fireNext();

      expect(ticks, 1);
      // The next tick is the next whole second (t=2s), not one full period
      // after the late fire (t=2.3s): the cadence never accumulates drift.
      expect(scheduler.pending.single.delay, const Duration(milliseconds: 700));

      clock.advance(const Duration(milliseconds: 700));
      scheduler.fireNext();
      expect(ticks, 2);
      expect(scheduler.pending.single.delay, const Duration(seconds: 1));
    });

    test('coalesces several missed periods into one tick', () {
      create();

      clock.advance(const Duration(milliseconds: 3500));
      scheduler.fireNext();

      expect(ticks, 1);
      expect(scheduler.pending.single.delay, const Duration(milliseconds: 500));
    });

    test('pausing stops the calls; resuming fires one catch-up tick', () {
      create();

      clock.advance(const Duration(seconds: 1));
      scheduler.fireNext();
      expect(ticks, 1);

      ticker.enabled = false;
      expect(scheduler.pending, isEmpty);

      clock.advance(const Duration(seconds: 3));
      expect(ticks, 1);

      ticker.enabled = true;
      // Exactly one catch-up tick, not three.
      expect(ticks, 2);
      expect(scheduler.pending.single.delay, const Duration(seconds: 1));
    });

    test('resuming before a period elapsed schedules the remainder', () {
      create();

      clock.advance(const Duration(seconds: 1));
      scheduler.fireNext();

      ticker.enabled = false;
      clock.advance(const Duration(milliseconds: 400));
      ticker.enabled = true;

      expect(ticks, 1);
      expect(scheduler.pending.single.delay, const Duration(milliseconds: 600));
    });

    test('starts paused when constructed with enabled: false', () {
      create(enabled: false);

      expect(scheduler.pending, isEmpty);

      clock.advance(const Duration(seconds: 2));
      ticker.enabled = true;

      expect(ticks, 1);
      expect(scheduler.pending.single.delay, const Duration(seconds: 1));
    });

    test('disposal cancels the timer and makes the ticker inert', () {
      create();
      final pendingCallback = scheduler.pending.single.callback;

      ticker.dispose();

      expect(scheduler.pending, isEmpty);
      expect(ticker.isDisposed, isTrue);

      // A callback the scheduler still holds, and any later enable, are inert.
      pendingCallback();
      ticker.enabled = false;
      ticker.enabled = true;

      expect(ticks, 0);
      expect(scheduler.pending, isEmpty);
    });
  });

  group('TickerScope', () {
    late TuiHarness harness;
    late _ManualScheduler scheduler;

    setUp(() {
      harness = TuiHarness(size: const nocterm.Size(30, 5));
      scheduler = _ManualScheduler();
    });

    tearDown(() => harness.dispose());

    DateTime now() => DateTime.utc(2026).add(harness.clock.elapsed);

    TickerScope scope({bool enabled = true, nocterm.Component? child}) =>
        TickerScope(
          period: const Duration(seconds: 1),
          enabled: enabled,
          clock: now,
          schedule: scheduler.schedule,
          child:
              child ??
              const nocterm.Column(children: [_TickProbe(), _TickProbe()]),
        );

    test('shares one ticker across the subtree and rebuilds on tick', () async {
      final seen = <Ticker>[];
      await harness.mount(
        scope(
          child: nocterm.Column(
            children: [
              _TickProbe(record: seen.add),
              _TickProbe(record: seen.add),
            ],
          ),
        ),
      );

      expect(harness.lastFrameText, contains('ticks=0'));
      expect(seen, hasLength(2));
      expect(identical(seen[0], seen[1]), isTrue);

      await harness.pump(const Duration(seconds: 1));
      scheduler.fireNext();
      await harness.pump();

      expect(harness.lastFrameText, contains('ticks=1'));
      expect(seen.toSet(), hasLength(1));
    });

    test('enabled: false holds the shared ticker paused', () async {
      await harness.mount(scope(enabled: false));

      expect(scheduler.pending, isEmpty);

      await harness.pump(const Duration(seconds: 3));
      expect(harness.lastFrameText, contains('ticks=0'));
    });

    test('disposing the scope cancels the shared timer', () async {
      await harness.mount(scope());
      expect(scheduler.pending, hasLength(1));

      // Replacing the root with a different component type unmounts the
      // scope, which must dispose the shared ticker.
      await harness.mount(const nocterm.Text('gone'));

      expect(scheduler.pending, isEmpty);
    });

    test('didUpdateComponent forwards a changed enabled in place', () async {
      final enabled = _MutableValue<bool>(true);
      await harness.mount(
        nocterm.ValueListenableBuilder<bool>(
          valueListenable: enabled,
          builder: (context, value, child) => TickerScope(
            period: const Duration(seconds: 1),
            enabled: value,
            clock: now,
            schedule: scheduler.schedule,
            child: const _TickProbe(),
          ),
        ),
      );
      expect(scheduler.pending, hasLength(1));

      await harness.pump(const Duration(seconds: 3));
      expect(harness.lastFrameText, contains('ticks=0'));

      enabled.set(false);
      await harness.pump();
      expect(scheduler.pending, isEmpty);

      enabled.set(true);
      await harness.pump();
      await harness.pump();

      // Exactly one catch-up tick for the three missed periods, then re-armed.
      expect(harness.lastFrameText, contains('ticks=1'));
      expect(scheduler.pending, hasLength(1));
    });

    test(
      'didUpdateComponent recreates the ticker when period changes',
      () async {
        final period = _MutableValue<Duration>(const Duration(seconds: 1));
        final seen = <Ticker>[];
        await harness.mount(
          nocterm.ValueListenableBuilder<Duration>(
            valueListenable: period,
            builder: (context, value, child) => TickerScope(
              period: value,
              clock: now,
              schedule: scheduler.schedule,
              child: nocterm.Column(children: [_TickProbe(record: seen.add)]),
            ),
          ),
        );
        final before = seen.last;
        expect(scheduler.pending.single.delay, const Duration(seconds: 1));

        period.set(const Duration(seconds: 2));
        await harness.pump();
        await harness.pump();

        expect(before.isDisposed, isTrue);
        expect(seen.last, isNot(same(before)));
        // The new ticker anchors its grid at the update, so the pending tick is
        // a full new period away.
        expect(scheduler.pending.single.delay, const Duration(seconds: 2));
      },
    );

    test('of throws a descriptive StateError outside a scope', () async {
      Object? caught;
      await harness.mount(_OrphanProbe(capture: (error) => caught = error));

      expect(
        caught,
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('TickerScope.of'),
        ),
      );
    });
  });
}
