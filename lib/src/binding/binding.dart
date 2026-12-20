/// Domain `Binding` for Zuraffa TUI screens (FR-007, SC-004).
///
/// A [Binding] observes one existing domain source through a capability port
/// ([TuiStreamPort] or [TuiRequestPort]) and propagates each successful
/// domain value into the screen without a developer-written listener,
/// controller, or duplicate data store.
///
/// On failure, a [Binding] MUST expose a renderable failure state while
/// retaining the last successful value; a non-terminal source remains
/// subscribed. On screen disposal it MUST unsubscribe / remove its listener
/// and cancel any in-flight refresh (FR-007).
///
/// The v8 kernel vocabulary is used throughout: [ZfaContext] carries the
/// session's cancellation tree, [CancellationToken] replaces the v7 token
/// type, and [Result]/[AppFailure] replace the v7 result and failure union.
///
/// Subclasses:
/// * [StreamPortBinding] — observes a [TuiStreamPort].
/// * [RepositoryBinding] — observes a repository stream / notifier.
/// * [RequestPortBinding] — refreshes a [TuiRequestPort] result after a
///   dispatched action or explicit refresh.
library;

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:zuraffa_core/runtime.dart';

import 'ports.dart';

export 'http_stream_source.dart';
export 'ports.dart';

/// The renderable state a [Binding] exposes to its owning screen.
///
/// The state IS one [AsyncSlice] (the v8 kernel vocabulary, ZFA007): idle
/// before anything is requested, loading while a refresh is in flight, ready
/// with the last successful value, failed with the typed failure plus the last
/// successful value as `staleData`. The boolean getters are views over the
/// slice, never stored lifecycle flags.
@immutable
class BindingState<T> {
  const BindingState._(this.slice);

  /// Initial state — nothing requested yet ([AsyncSlice.idle]).
  BindingState.initial() : this._(AsyncSlice<T>.idle());

  /// Loaded state — last successful domain value.
  BindingState.value(T value)
    : this._(AsyncSlice<T>.ready(data: value, isRefreshing: false));

  /// In-flight state — a refresh is running; the last successful value (when
  /// there is one) stays visible as a refreshing ready slice.
  BindingState.inFlight(T? previousValue)
    : this._(
        previousValue == null
            ? AsyncSlice<T>.loading()
            : AsyncSlice<T>.ready(data: previousValue, isRefreshing: true),
      );

  /// Failure state — typed failure, with the last successful value retained
  /// as the slice's `staleData` (FR-007).
  BindingState.failure(AppFailure failure, {T? previousValue})
    : this._(AsyncSlice<T>.failed(failure: failure, staleData: previousValue));

  /// The v8 async slice this state carries.
  final AsyncSlice<T> slice;

  /// The last successful domain value, or `null` if none has been received.
  T? get value => switch (slice) {
    AsyncSliceReady<T>(:final data) => data,
    AsyncSliceFailed<T>(:final staleData) => staleData,
    AsyncSliceIdle<T>() || AsyncSliceLoading<T>() => null,
  };

  /// The last failure, or `null` if there is no renderable failure.
  AppFailure? get failure => switch (slice) {
    AsyncSliceFailed<T>(:final failure) => failure,
    _ => null,
  };

  /// Whether this is the initial state (nothing requested yet).
  bool get isInitial => slice is AsyncSliceIdle<T>;

  /// Whether a refresh is currently in-flight.
  bool get isInFlight => switch (slice) {
    AsyncSliceLoading<T>() => true,
    AsyncSliceReady<T>(:final isRefreshing) => isRefreshing,
    _ => false,
  };

  /// Whether a value has been received (success or retained-on-failure).
  bool get hasValue => value != null;

  /// Whether there is a renderable failure.
  bool get hasFailure => failure != null;

  @override
  String toString() => 'BindingState<T>($slice)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BindingState<T> && slice == other.slice;

  @override
  int get hashCode => slice.hashCode;
}

/// The base class for all Zuraffa TUI [Binding]s.
///
/// Subclasses implement [mount] to subscribe / attach to the domain source
/// and [dispose] to unsubscribe / cancel any in-flight refresh. Successful
/// domain values flow into [onValue]; failures flow into [onFailure].
///
/// The binding holds NO data store of its own — the screen reads
/// [state].value, and that value is the domain source's value (SC-004).
abstract class Binding<T> {
  /// Creates a binding scoped to [context].
  ///
  /// When [context] is omitted a fresh root context is minted. The binding
  /// derives a child context, so cancelling the parent cancels this binding
  /// (FR-009 edge case "in-flight input with cancellation").
  Binding({ZfaContext? context})
    : _context = context?.child() ?? ZfaContext.root();

  final ZfaContext _context;

  /// The context this binding runs under.
  ZfaContext get context => _context;

  /// The cancellation token owned by this binding.
  ///
  /// Derived from [context]'s cancellation tree, so a parent cancellation
  /// propagates here and triggers [dispose] (FR-009 / FR-007 edge case).
  CancellationToken get cancelToken => _context.cancellation;

  /// The current renderable state exposed to the screen, as a v8 [ZfaSignal].
  ///
  /// Initialized to [BindingState.initial], written by [emitValue],
  /// [emitFailure] and [markInFlight]. A screen may subscribe to it with a
  /// `ZfaEffect` (or a `SignalBuilder`) instead of passing callbacks.
  late final ZfaSignal<BindingState<T>> _stateSignal =
      ZfaSignal<BindingState<T>>(this, BindingState<T>.initial());

  /// The current renderable state.
  BindingState<T> get state => _stateSignal.value;

  /// The reactive state signal: reading it inside a [ZfaEffect] or
  /// [ZfaComputed] subscribes that node to every state change.
  ZfaSignal<BindingState<T>> get stateSignal => _stateSignal;

  /// The last successful value, or `null`.
  T? get value => state.value;

  /// Hook invoked when the binding receives a successful domain value.
  ///
  /// Subclasses override this (or pass a callback to the constructor) to
  /// schedule a re-render of the owning screen.
  void onValue(T value) {}

  /// Hook invoked when the binding receives a failure.
  ///
  /// Default implementation is a no-op; subclasses may override to log or
  /// schedule a re-render with the failure state.
  void onFailure(AppFailure failure) {}

  /// Mounts the binding: subscribes / attaches to the domain source and
  /// begins propagating values.
  ///
  /// Called once when the owning screen is mounted. Returns a [Future] that
  /// completes when the subscription is fully established.
  Future<void> mount();

  /// Disposes the binding: unsubscribes / removes listeners and cancels any
  /// in-flight refresh.
  ///
  /// Called once when the owning screen is unmounted. Safe to call multiple
  /// times.
  @mustCallSuper
  void dispose() {
    cancelToken.cancel('Binding.dispose');
  }

  /// Propagates a successful value into the binding's state and calls
  /// [onValue]. Used by subclasses when their source emits a value.
  @protected
  void emitValue(T value) {
    _stateSignal.value = BindingState<T>.value(value);
    onValue(value);
  }

  /// Propagates a failure into the binding's state (retaining the previous
  /// value) and calls [onFailure]. Used by subclasses when their source
  /// emits a failure.
  @protected
  void emitFailure(AppFailure failure) {
    _stateSignal.value = BindingState<T>.failure(
      failure,
      previousValue: _stateSignal.value.value,
    );
    onFailure(failure);
  }

  /// Marks the binding as in-flight (refresh in progress, last value
  /// retained). Used by subclasses when a refresh starts.
  @protected
  void markInFlight() {
    _stateSignal.value = BindingState<T>.inFlight(_stateSignal.value.value);
  }
}

/// A [Binding] that observes a [TuiStreamPort].
///
/// Subscribes to the stream and propagates each value into the owning screen.
/// On an unwrapped [AppFailure] the binding exposes a renderable failure
/// state while retaining the last successful value; the stream remains
/// subscribed (FR-007).
class StreamPortBinding<T, P> extends Binding<T> {
  StreamPortBinding({
    required this.port,
    required this.params,
    void Function(T value)? onValue,
    void Function(AppFailure failure)? onFailure,
    super.context,
  }) : _onValue = onValue,
       _onFailure = onFailure;

  /// The stream capability being observed.
  final TuiStreamPort<T, P> port;

  /// The parameters passed to [TuiStreamPort.call].
  final P params;

  final void Function(T value)? _onValue;
  final void Function(AppFailure failure)? _onFailure;

  StreamSubscription<T>? _subscription;

  @override
  void onValue(T value) => _onValue?.call(value);

  @override
  void onFailure(AppFailure failure) => _onFailure?.call(failure);

  @override
  Future<void> mount() async {
    _subscription = _listen();
  }

  /// Starts the subscription. Mount-equivalent for stream bindings whose
  /// callers invoke a synchronous `start()` in `initState`; the subscription
  /// stays alive until [dispose].
  void start() {
    _subscription = _listen();
  }

  StreamSubscription<T> _listen() => port
      .call(params, context)
      .listen(
        (value) {
          if (cancelToken.isCancelled) return;
          emitValue(value);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (cancelToken.isCancelled) return;
          // The port contract emits an unwrapped AppFailure; a raw error
          // from a misbehaving source is normalized at this boundary so a
          // raw exception never reaches the screen. The subscription stays
          // alive (FR-007: a non-terminal source remains subscribed) and the
          // last successful value is retained in the failure state.
          emitFailure(
            error is AppFailure ? error : AppFailure.from(error, stackTrace),
          );
        },
        cancelOnError: false,
      );

  @override
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}

/// A [Binding] that observes a repository stream / notifier (FR-007).
///
/// Wraps any `Stream<T>` exposing domain values. Used when the domain source
/// is a repository's `watch()` method or a notifier, rather than a
/// [TuiStreamPort].
class RepositoryBinding<T> extends Binding<T> {
  RepositoryBinding({
    required Stream<T> Function(ZfaContext context) source,
    void Function(T value)? onValue,
    void Function(AppFailure failure)? onFailure,
    super.context,
  }) : _source = source,
       _onValue = onValue,
       _onFailure = onFailure;

  final Stream<T> Function(ZfaContext context) _source;
  final void Function(T value)? _onValue;
  final void Function(AppFailure failure)? _onFailure;

  StreamSubscription<T>? _subscription;

  @override
  void onValue(T value) => _onValue?.call(value);

  @override
  void onFailure(AppFailure failure) => _onFailure?.call(failure);

  @override
  Future<void> mount() async {
    _subscription = _source(context).listen(
      (value) {
        if (cancelToken.isCancelled) return;
        emitValue(value);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (cancelToken.isCancelled) return;
        emitFailure(
          error is AppFailure ? error : AppFailure.from(error, stackTrace),
        );
      },
      cancelOnError: false,
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}

/// A [Binding] that refreshes a [TuiRequestPort] result after a dispatched
/// action or explicit refresh (FR-007).
///
/// The binding does not observe a stream; it invokes the port on demand and
/// exposes the latest [Result]. Used for one-shot reads where the screen
/// re-fetches after each dispatched action.
class RequestPortBinding<T, P> extends Binding<T> {
  RequestPortBinding({
    required this.port,
    required this.params,
    void Function(T value)? onValue,
    void Function(AppFailure failure)? onFailure,
    super.context,
  }) : _onValue = onValue,
       _onFailure = onFailure;

  /// The request capability being refreshed.
  final TuiRequestPort<T, P> port;

  /// The parameters passed to [TuiRequestPort.call].
  final P params;

  final void Function(T value)? _onValue;
  final void Function(AppFailure failure)? _onFailure;

  bool _started = false;

  @override
  void onValue(T value) => _onValue?.call(value);

  @override
  void onFailure(AppFailure failure) => _onFailure?.call(failure);

  @override
  Future<void> mount() async {
    await refresh();
  }

  /// Starts the one-shot refresh. Mount-equivalent for result bindings whose
  /// callers (e.g. generated screens) invoke a synchronous `start()` in
  /// `initState` — mirrors [StreamPortBinding.start].
  ///
  /// Idempotent: a second call is a no-op so concurrent refreshes cannot be
  /// triggered by repeated `initState`/rebuild invocations. The initial
  /// [refresh] is fired via [unawaited] so a throwing `onValue`/`onFailure`
  /// callback surfaces as a normal async error rather than an unhandled
  /// future (the discarded `Future<void>` case).
  void start() {
    if (_started) return;
    _started = true;
    unawaited(refresh());
  }

  /// Re-invokes the port and propagates the result.
  ///
  /// Marked in-flight first (last value retained). On success emits the
  /// value; on failure emits the failure (last value still retained).
  Future<void> refresh() async {
    if (cancelToken.isCancelled) return;
    markInFlight();
    final result = await port.call(params, context);
    if (cancelToken.isCancelled) return;
    result.fold(emitValue, emitFailure);
  }
}
