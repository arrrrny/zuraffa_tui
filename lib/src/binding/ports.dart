/// Capability ports a TUI screen binds to (FR-007).
///
/// A port is the screen's typed view of one domain capability. Every port
/// method takes the ambient [ZfaContext] as its trailing parameter and speaks
/// the v8 kernel vocabulary:
///
/// * request ports return `Future<Result<T, AppFailure>>`;
/// * stream ports return `Stream<T>` and emit an unwrapped [AppFailure] on
///   `onError`.
///
/// Implementations adapt a repository, use case or notifier; the screen never
/// sees a v7 use case, token or result type.
library;

import 'package:zuraffa_core/runtime.dart';

/// A one-shot capability: call it, await a typed result.
abstract interface class TuiRequestPort<T, P> {
  /// Runs the capability for [params] under [context].
  Future<Result<T, AppFailure>> call(P params, ZfaContext context);
}

/// A streaming capability: subscribe, receive values or a typed failure.
abstract interface class TuiStreamPort<T, P> {
  /// Opens the stream for [params] under [context].
  ///
  /// The returned stream emits domain values and, on failure, an unwrapped
  /// [AppFailure] through its `onError` channel.
  Stream<T> call(P params, ZfaContext context);
}
