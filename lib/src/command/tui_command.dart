/// The async action primitive for Zuraffa TUIs (issue #15).
library;

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:zuraffa_core/runtime.dart';

import '../runtime/zuraffa_tui.dart';
import 'command_registry.dart';
import 'command_state.dart';
import 'flash_host.dart';

/// What [TuiCommand.run] does when a run is already in flight.
enum CommandRunPolicy {
  /// Drop the re-run; the in-flight run keeps going.
  ignore,

  /// Start the re-run after the in-flight run settles.
  queue,
}

/// The error a run's action threw, captured for that run only.
///
/// Cancellation is cooperative, so an older action can still throw after a
/// newer run started. Keeping the capture on the pass (one holder per run)
/// means that late throw can never overwrite the newer run's failure.
class _ErrorCapture {
  Object? error;
  StackTrace? stackTrace;
}

/// One pass of a command run through the middleware onion.
@immutable
class _CommandPass<T> {
  const _CommandPass({
    required this.generation,
    required this.token,
    required this.capture,
  });

  /// The run generation this pass belongs to.
  final int generation;

  /// The cancellation token of the run's child context.
  final CancellationToken token;

  /// Where this run's action records its throw.
  final _ErrorCapture capture;
}

/// The cooperative-cancellation checkpoint as a middleware layer.
///
/// Runs [ZfaContext.throwIfCancelled] before the inner layers, so a
/// cancelled (or past-deadline / out-of-budget) context unwinds with its
/// typed failure instead of invoking the action.
final class _CancellationMiddleware<T>
    implements ZfaMiddleware<_CommandPass<T>, T> {
  const _CancellationMiddleware();

  @override
  Future<Result<T, AppFailure>> intercept(
    _CommandPass<T> input,
    ZfaContext context,
    ZfaNext<_CommandPass<T>, T> next,
  ) {
    context.throwIfCancelled();
    return next(input, context);
  }
}

/// An async action with observable state, cancellation and re-run policy.
///
/// Every operator key press is really an async command: start a session, edit
/// a lane, answer a task. [TuiCommand] turns one such action into a state
/// machine a widget can render:
///
/// ```dart
/// final save = TuiCommand<void>(
///   policy: CommandRunPolicy.ignore,
///   registry: writes,
///   flash: flashes,
///   failureMessage: (error) => 'Save failed: $error',
///   action: (token) => repository.save(token: token),
/// );
///
/// save.run();          // idle -> running -> success/failure
/// save.cancel();       // running -> idle; the future's completion is ignored
/// ```
///
/// Cancellation is cooperative: [run] hands the action a [CancellationToken],
/// and after [cancel] the action's eventual completion (value or error) is
/// discarded without touching [state].
///
/// Each run executes through a [ZfaPipeline] over its own child
/// [ZfaContext]: cancellation is a middleware checkpoint
/// (`ZfaContext.throwIfCancelled`), and telemetry is the kernel's
/// [TelemetryMiddleware] logging to the session [TuiLog] when one is on the
/// context.
class TuiCommand<T> {
  TuiCommand({
    required Future<T> Function(CancellationToken token) action,
    this.policy = CommandRunPolicy.ignore,
    TuiCommandRegistry? registry,
    FlashNotifier? flash,
    String Function(T value)? successMessage,
    String Function(Object error)? failureMessage,
    ZfaContext? context,
  }) : _action = action,
       _registry = registry,
       _flash = flash,
       _successMessage = successMessage,
       _failureMessage = failureMessage,
       _baseContext = context?.child() ?? ZfaContext.root() {
    _stateSignal = ZfaSignal<CommandState<T>>(this, CommandIdle<T>());
    _pipeline = ZfaPipeline<_CommandPass<T>, T>(
      middlewares: [
        _CancellationMiddleware<T>(),
        TelemetryMiddleware<_CommandPass<T>, T>(
          name: 'tui.command',
          onEvent: _logTelemetry,
        ),
      ],
    );
  }

  final Future<T> Function(CancellationToken token) _action;
  final TuiCommandRegistry? _registry;
  final FlashNotifier? _flash;
  final String Function(T value)? _successMessage;
  final String Function(Object error)? _failureMessage;
  final ZfaContext _baseContext;

  late final ZfaSignal<CommandState<T>> _stateSignal;
  late final ZfaPipeline<_CommandPass<T>, T> _pipeline;

  /// The context this command's runs are child scopes of.
  ZfaContext get context => _baseContext;

  /// What a re-run does while a run is in flight.
  final CommandRunPolicy policy;

  CancellationToken? _token;
  int _generation = 0;
  bool _disposed = false;
  final List<_QueuedRun<T>> _queue = <_QueuedRun<T>>[];
  final List<void Function()> _listeners = <void Function()>[];

  /// The current state of the command.
  CommandState<T> get state => _stateSignal.value;

  /// The current state as a v8 [ZfaSignal]: reading it inside a
  /// [ZfaEffect] or [ZfaComputed] subscribes that node to state changes.
  ZfaSignal<CommandState<T>> get stateSignal => _stateSignal;

  /// Whether a run is in flight.
  bool get isRunning => state is CommandRunning<T>;

  /// The cancellation token of the in-flight run, or `null`.
  CancellationToken? get token => _token;

  /// Registers [listener] to run on every state change.
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Removes a listener registered with [addListener].
  void removeListener(void Function() listener) => _listeners.remove(listener);

  /// Runs the action, or applies [policy] when a run is already in flight.
  ///
  /// Completes with the action's value on success, or `null` when the run was
  /// ignored, queued-and-then-cancelled, failed, or cancelled.
  Future<T?> run() {
    if (_disposed) return Future<T?>.value(null);
    if (isRunning) {
      switch (policy) {
        case CommandRunPolicy.ignore:
          return Future<T?>.value(null);
        case CommandRunPolicy.queue:
          final queued = _QueuedRun<T>();
          _queue.add(queued);
          return queued.completer.future;
      }
    }
    return _start();
  }

  /// Cancels the in-flight run and any queued re-runs.
  ///
  /// The UI state returns to idle immediately; the action keeps running
  /// cooperatively but its eventual completion is ignored. A no-op when the
  /// command is not running.
  void cancel([Object? reason]) {
    if (!isRunning) return;
    _generation++;
    final token = _token;
    _token = null;
    token?.cancel(reason ?? 'TuiCommand.cancel');
    for (final queued in _queue) {
      if (!queued.completer.isCompleted) queued.completer.complete(null);
    }
    _queue.clear();
    _registry?.unregister(this);
    _setState(CommandIdle<T>());
  }

  /// Returns a settled command to idle (e.g. to dismiss a failure).
  ///
  /// A no-op while running: use [cancel] for that.
  void reset() {
    if (isRunning) return;
    _setState(CommandIdle<T>());
  }

  /// Releases the command: cancels the in-flight run and drops listeners.
  ///
  /// The state signal stays readable after dispose (the command owns it, so
  /// it is collected with the command).
  ///
  /// A queued re-run whose future has not settled yet completes with `null`,
  /// so disposing from a settle listener never leaves a caller awaiting a
  /// future that can no longer be driven.
  void dispose() {
    if (_disposed) return;
    cancel();
    _discardQueue();
    _disposed = true;
    _listeners.clear();
  }

  Future<T?> _start() {
    if (_disposed) return Future<T?>.value(null);
    final generation = ++_generation;
    final runContext = _baseContext.child();
    final token = runContext.cancellation;
    _token = token;
    _registry?.register(this);
    _setState(CommandRunning<T>());
    return _execute(generation, token, runContext, _ErrorCapture());
  }

  Future<T?> _execute(
    int generation,
    CancellationToken token,
    ZfaContext context,
    _ErrorCapture capture,
  ) async {
    final result = await _pipeline.run(
      _CommandPass<T>(generation: generation, token: token, capture: capture),
      context,
      handler: _runAction,
    );
    try {
      if (_isStale(generation, token)) return null;

      _registry?.unregister(this);
      _token = null;
      try {
        switch (result) {
          case Ok<T, AppFailure>(:final value):
            _setState(CommandSuccess<T>(value));
            _flashFor(() => _successMessage?.call(value), FlashKind.success);
            return value;
          case Err<T, AppFailure>(:final failure):
            final error = capture.error ?? failure;
            _setState(CommandFailure<T>(error, capture.stackTrace));
            _flashFor(() => _failureMessage?.call(error), FlashKind.failure);
            return null;
        }
      } finally {
        _drainQueue();
      }
    } finally {
      // The run's token is a child of the base context, and only
      // cancellation detaches it: a settled run cancels its own token so
      // runs do not accumulate children on the long-lived base context.
      token.cancel('TuiCommand run settled');
    }
  }

  /// The innermost handler: invokes the action and maps a throw onto the v8
  /// typed failure, keeping the original error for [CommandFailure].
  Future<Result<T, AppFailure>> _runAction(
    _CommandPass<T> pass,
    ZfaContext context,
  ) async {
    try {
      return Ok<T, AppFailure>(await _action(pass.token));
    } on Object catch (error, stackTrace) {
      pass.capture.error = error;
      pass.capture.stackTrace = stackTrace;
      return Err<T, AppFailure>(AppFailure.from(error, stackTrace));
    }
  }

  void _logTelemetry(String event, ZfaContext context) {
    final log = context.tuiLog;
    switch (event) {
      case 'start':
        log?.debug('tui.command: run started');
      case 'ok':
        log?.debug('tui.command: run succeeded');
      case 'error':
        log?.warn('tui.command: run failed');
    }
  }

  bool _isStale(int generation, CancellationToken token) =>
      _disposed || generation != _generation || token.isCancelled;

  /// Feeds the flash host through a caller-supplied mapper.
  ///
  /// The mapper is caller code: an error thrown there must not escape
  /// [run] (whose contract is the action's value) nor stall the queue, so the
  /// flash is simply dropped.
  void _flashFor(String? Function() text, FlashKind kind) {
    final flash = _flash;
    if (flash == null) return;
    try {
      final message = text();
      if (message != null) flash.show(FlashNotice(message, kind: kind));
    } on Object catch (_) {
      // A throwing mapper only loses its flash.
    }
  }

  void _drainQueue() {
    if (_disposed) {
      _discardQueue();
      return;
    }
    if (_queue.isEmpty) return;
    final next = _queue.removeAt(0);
    next.completer.complete(_start());
  }

  /// Completes every queued re-run with `null` and empties the queue.
  void _discardQueue() {
    for (final queued in _queue) {
      if (!queued.completer.isCompleted) queued.completer.complete(null);
    }
    _queue.clear();
  }

  void _setState(CommandState<T> next) {
    if (state == next) return;
    _stateSignal.value = next;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}

class _QueuedRun<T> {
  final Completer<T?> completer = Completer<T?>();
}
