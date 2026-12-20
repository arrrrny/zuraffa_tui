/// Periodic refresh for Zuraffa TUIs (issue #17).
///
/// A pool board must re-read on a cadence even when no SSE frame arrives
/// (counts, durations, lease ages), and it must stop ticking while an overlay
/// or a search input owns the terminal. [Ticker] is that cadence and
/// [TickerScope] shares one instance across a subtree.
library;

import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_core/runtime.dart';

/// Cancels one scheduled [Ticker] callback.
typedef TickerCancel = void Function();

/// Schedules [callback] after [delay], returning its [TickerCancel].
///
/// The default is a [Timer]; tests inject a manual scheduler so they can drive
/// a [Ticker] with a fake clock.
typedef TickerSchedule = TickerCancel Function(
  Duration delay,
  void Function() callback,
);

TickerCancel _scheduleWithTimer(Duration delay, void Function() callback) {
  final timer = Timer(delay, callback);
  return timer.cancel;
}

/// The lifecycle phase of a [Ticker].
///
/// One enum field replaces the `_enabled` / `_disposed` boolean pair, so a
/// state cannot be both paused and disposed.
enum TickerPhase {
  /// The ticker is scheduling callbacks.
  running,

  /// The ticker is paused: no callback is pending, and resuming catches up.
  paused,

  /// [Ticker.dispose] ran: the ticker is inert for good.
  disposed,
}

/// A drift-free periodic ticker on an injectable clock (issue #17).
///
/// Ticks are scheduled on an absolute grid anchored at construction time
/// (`origin + n * period`), never as "period from now": a late timer fires
/// once and the next tick still lands on the next grid point, so a 1s clock
/// keeps showing whole seconds instead of accumulating the lateness. Several
/// missed periods coalesce into a single tick.
///
/// [enabled] is the pause switch (an overlay open, a search input focused):
/// setting it to `false` cancels the pending callback, and setting it back to
/// `true` fires exactly one catch-up tick when at least a period elapsed while
/// paused, then resumes on the grid. [dispose] cancels the callback for good;
/// afterwards the ticker is inert.
///
/// ```dart
/// final ticker = Ticker(const Duration(seconds: 1), () => setState(() {}));
/// // ...
/// ticker.enabled = false; // overlay opened
/// ticker.enabled = true;  // overlay closed: one catch-up, then 1s cadence
/// // ...
/// ticker.dispose();
/// ```
class Ticker {
  /// Creates a ticker firing every [period] and starts it when [enabled].
  ///
  /// [clock] reads the wall time (defaults to [DateTime.now]) and [schedule]
  /// arms the next callback (defaults to a [Timer]). Both are injectable so
  /// tests run on a fake clock.
  Ticker(
    this.period,
    this.onTick, {
    bool enabled = true,
    DateTime Function()? clock,
    TickerSchedule? schedule,
  }) : _clock = clock ?? DateTime.now,
       _schedule = schedule ?? _scheduleWithTimer,
       _phase = enabled ? TickerPhase.running : TickerPhase.paused,
       _origin = (clock ?? DateTime.now)() {
    if (period <= Duration.zero) {
      throw ArgumentError.value(period, 'period', 'must be positive');
    }
    _lastTickAt = _origin;
    _deadline = _origin.add(period);
    if (this.enabled) _scheduleNext();
  }

  /// The cadence between ticks.
  final Duration period;

  /// Called on every tick.
  final void Function() onTick;

  final DateTime Function() _clock;
  final TickerSchedule _schedule;

  /// The grid anchor: every deadline is `_origin + n * period`.
  final DateTime _origin;
  late DateTime _lastTickAt;
  late DateTime _deadline;
  TickerCancel? _cancel;
  TickerPhase _phase;

  /// The tick counter as a v8 [ZfaSignal]: a [ZfaEffect] or [ZfaComputed] that
  /// reads it re-runs on every tick.
  late final ZfaSignal<int> _ticks = ZfaSignal<int>(this, 0);

  /// Whether the ticker is running (or, right after a pause, waiting for
  /// [enabled] to become true again).
  bool get enabled => _phase == TickerPhase.running;

  /// The lifecycle phase: running, paused or disposed.
  TickerPhase get phase => _phase;

  /// The tick counter signal.
  ZfaSignal<int> get ticks => _ticks;

  /// Pauses (`false`) or resumes (`true`) the ticker.
  ///
  /// Pausing cancels the pending callback. Resuming fires one catch-up tick
  /// when at least a [period] elapsed while paused, then schedules the next
  /// tick on the grid. Ignored after [dispose].
  set enabled(bool value) {
    if (_phase == TickerPhase.disposed ||
        value == (_phase == TickerPhase.running)) {
      return;
    }
    _phase = value ? TickerPhase.running : TickerPhase.paused;
    if (enabled) {
      _resume();
    } else {
      _cancel?.call();
      _cancel = null;
    }
  }

  /// How many ticks fired since construction (a catch-up tick counts).
  int get tickCount => _ticks.value;

  /// When the last tick fired.
  DateTime get lastTickAt => _lastTickAt;

  /// Whether [dispose] has been called.
  bool get isDisposed => _phase == TickerPhase.disposed;

  void _resume() {
    final now = _clock();
    final caughtUp = now.difference(_lastTickAt) >= period;
    if (caughtUp) {
      _ticks.value++;
      _lastTickAt = now;
    }
    _skipElapsedGridPoints(now);
    _scheduleNext();
    // Call back last, like [_fire], so a throwing [onTick] cannot leave the
    // cadence unarmed.
    if (caughtUp) onTick();
  }

  void _fire() {
    _cancel = null;
    if (_phase != TickerPhase.running) return;

    final now = _clock();
    _ticks.value++;
    _lastTickAt = now;

    // Reschedule before calling back so a throwing [onTick] cannot kill the
    // cadence; a pause or dispose inside [onTick] cancels what was just armed.
    _skipElapsedGridPoints(now);
    _scheduleNext();
    onTick();
  }

  void _skipElapsedGridPoints(DateTime now) {
    while (!_deadline.isAfter(now)) {
      _deadline = _deadline.add(period);
    }
  }

  void _scheduleNext() {
    if (_phase != TickerPhase.running) return;
    _cancel?.call();
    final delay = _deadline.difference(_clock());
    _cancel = _schedule(delay.isNegative ? Duration.zero : delay, _fire);
  }

  /// Cancels the pending callback; the ticker never fires again.
  void dispose() {
    if (_phase == TickerPhase.disposed) return;
    _phase = TickerPhase.disposed;
    _cancel?.call();
    _cancel = null;
  }
}

/// Shares one [Ticker] across a subtree (issue #17).
///
/// Owns a single [Ticker], rebuilds on every tick and publishes it through an
/// inherited component: descendants that call [of] rebuild with the subtree
/// and read the same instance, so nested widgets share one timer.
///
/// ```dart
/// TickerScope(
///   period: const Duration(seconds: 1),
///   enabled: overlay == null && !searchFocused,
///   child: Board(),
/// )
///
/// // inside Board's descendants:
/// final ticker = TickerScope.of(context);
/// Text('leases: ${ticker.tickCount}');
/// ```
class TickerScope extends nocterm.StatefulComponent {
  /// Creates a scope ticking every [period].
  ///
  /// [enabled] forwards to the shared [Ticker.enabled] on rebuild; [clock] and
  /// [schedule] are the ticker's test seams.
  const TickerScope({
    super.key,
    required this.period,
    this.enabled = true,
    this.clock,
    this.schedule,
    required this.child,
  });

  /// The cadence of the shared ticker.
  final Duration period;

  /// Whether the shared ticker runs.
  final bool enabled;

  /// Injectable wall clock (see [Ticker]).
  final DateTime Function()? clock;

  /// Injectable scheduler (see [Ticker]).
  final TickerSchedule? schedule;

  /// The subtree sharing the ticker.
  final nocterm.Component child;

  /// The shared ticker, registering [context]'s component as a dependent so
  /// it rebuilds on every tick.
  static Ticker of(nocterm.BuildContext context) {
    final data = context
        .dependOnInheritedComponentOfExactType<_TickerScopeData>();
    if (data == null) {
      throw StateError(
        'TickerScope.of: no TickerScope above this context. '
        'Wrap the subtree that reads the ticker in a TickerScope.',
      );
    }
    return data.ticker;
  }

  /// The shared ticker without registering a dependency, or `null` when no
  /// [TickerScope] encloses [context].
  static Ticker? maybeOf(nocterm.BuildContext context) {
    final element = context
        .getElementForInheritedComponentOfExactType<_TickerScopeData>();
    return (element?.component as _TickerScopeData?)?.ticker;
  }

  @override
  nocterm.State<TickerScope> createState() => _TickerScopeState();
}

class _TickerScopeState extends nocterm.State<TickerScope> {
  late Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = _createTicker();
  }

  Ticker _createTicker() => Ticker(
    component.period,
    () {
      if (mounted) setState(() {});
    },
    enabled: component.enabled,
    clock: component.clock,
    schedule: component.schedule,
  );

  @override
  void didUpdateComponent(TickerScope oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (component.period != oldComponent.period) {
      _ticker.dispose();
      _ticker = _createTicker();
    } else {
      _ticker.enabled = component.enabled;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) => _TickerScopeData(
    ticker: _ticker,
    tickCount: _ticker.tickCount,
    child: component.child,
  );
}

/// The inherited payload of a [TickerScope].
///
/// [tickCount] is snapshotted (not read through [ticker], whose count already
/// moved by the time the old and new payloads are compared) so
/// [updateShouldNotify] can tell consecutive ticks apart.
class _TickerScopeData extends nocterm.InheritedComponent {
  const _TickerScopeData({
    required this.ticker,
    required this.tickCount,
    required super.child,
  });

  final Ticker ticker;
  final int tickCount;

  @override
  bool updateShouldNotify(_TickerScopeData oldComponent) =>
      ticker != oldComponent.ticker || tickCount != oldComponent.tickCount;
}
