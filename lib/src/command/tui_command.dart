/// The async action primitive for Zuraffa TUIs (issue #15).
library;

import 'dart:async';

import 'package:zuraffa_core/runtime.dart';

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
class TuiCommand<T> {
  TuiCommand({
    required Future<T> Function(CancellationToken token) action,
    this.policy = CommandRunPolicy.ignore,
    TuiCommandRegistry? registry,
    FlashNotifier? flash,
    String Function(T value)? successMessage,
    String Function(Object error)? failureMessage,
  }) : _action = action,
       _registry = registry,
       _flash = flash,
       _successMessage = successMessage,
       _failureMessage = failureMessage;

  final Future<T> Function(CancellationToken token) _action;
  final TuiCommandRegistry? _registry;
  final FlashNotifier? _flash;
  final String Function(T value)? _successMessage;
  final String Function(Object error)? _failureMessage;

  /// What a re-run does while a run is in flight.
  final CommandRunPolicy policy;

  CommandState<T> _state = CommandIdle<T>();
  CancellationToken? _token;
  int _generation = 0;
  bool _disposed = false;
  final List<_QueuedRun<T>> _queue = <_QueuedRun<T>>[];
  final List<void Function()> _listeners = <void Function()>[];

  /// The current state of the command.
  CommandState<T> get state => _state;

  /// Whether a run is in flight.
  bool get isRunning => _state is CommandRunning<T>;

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
    final token = CancellationToken();
    _token = token;
    _registry?.register(this);
    _setState(CommandRunning<T>());
    return _execute(generation, token);
  }

  Future<T?> _execute(int generation, CancellationToken token) async {
    T? value;
    Object? error;
    StackTrace? stackTrace;
    var succeeded = false;
    try {
      value = await _action(token);
      if (_isStale(generation, token)) return null;
      succeeded = true;
    } catch (caught, caughtTrace) {
      if (_isStale(generation, token)) return null;
      error = caught;
      stackTrace = caughtTrace;
    }

    _registry?.unregister(this);
    _token = null;
    try {
      if (succeeded) {
        final result = value as T;
        _setState(CommandSuccess<T>(result));
        _flashFor(() => _successMessage?.call(result), FlashKind.success);
      } else {
        _setState(CommandFailure<T>(error!, stackTrace));
        _flashFor(() => _failureMessage?.call(error!), FlashKind.failure);
      }
    } finally {
      _drainQueue();
    }
    return succeeded ? value : null;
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
    } catch (_) {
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
    if (_state == next) return;
    _state = next;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}

class _QueuedRun<T> {
  final Completer<T?> completer = Completer<T?>();
}
