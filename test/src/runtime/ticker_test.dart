import 'package:nocterm/nocterm.dart' as nocterm;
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
  });
}
