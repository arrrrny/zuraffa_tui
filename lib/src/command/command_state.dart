/// The renderable state of a [TuiCommand] (issue #15).
///
/// A sealed family, so a `switch` over a [CommandState] is exhaustive without
/// an `else` fallback:
///
/// ```dart
/// switch (command.state) {
///   CommandIdle() => const Text('ready'),
///   CommandRunning() => const ProgressBar(indeterminate: true),
///   CommandSuccess(:final value) => Text('saved $value'),
///   CommandFailure(:final error) => Text('failed: $error'),
/// }
/// ```
library;

import 'package:meta/meta.dart';

/// The state of a [TuiCommand]: idle, running, succeeded, or failed.
@immutable
sealed class CommandState<T> {
  const CommandState();

  /// The successful value, or `null` in every other state.
  T? get valueOrNull => null;

  /// The failure, or `null` in every other state.
  Object? get errorOrNull => null;

  /// Whether a run is in flight.
  bool get isRunning => false;
}

/// No run has started, or the last run was cancelled.
final class CommandIdle<T> extends CommandState<T> {
  const CommandIdle();

  @override
  bool operator ==(Object other) => other is CommandIdle;

  @override
  int get hashCode => (CommandIdle).hashCode;

  @override
  String toString() => 'CommandIdle<$T>()';
}

/// A run is in flight.
final class CommandRunning<T> extends CommandState<T> {
  const CommandRunning();

  @override
  bool get isRunning => true;

  @override
  bool operator ==(Object other) => other is CommandRunning;

  @override
  int get hashCode => (CommandRunning).hashCode;

  @override
  String toString() => 'CommandRunning<$T>()';
}

/// The last run completed successfully with [value].
final class CommandSuccess<T> extends CommandState<T> {
  const CommandSuccess(this.value);

  /// The value the action produced.
  final T value;

  @override
  T? get valueOrNull => value;

  /// Compares by value, across type arguments: equality is symmetric, so
  /// `CommandSuccess<int>(1) == CommandSuccess<num>(1)` in both directions.
  @override
  bool operator ==(Object other) =>
      other is CommandSuccess && other.value == value;

  @override
  int get hashCode => Object.hash(CommandSuccess, value);

  @override
  String toString() => 'CommandSuccess<$T>($value)';
}

/// The last run failed with [error].
final class CommandFailure<T> extends CommandState<T> {
  const CommandFailure(this.error, [this.stackTrace]);

  /// The thrown error.
  final Object error;

  /// The stack trace captured with [error], when available.
  final StackTrace? stackTrace;

  @override
  Object? get errorOrNull => error;

  /// Compares by error and stack trace, across type arguments: two failures
  /// with the same error but different traces are distinct states, so
  /// `_setState` still notifies.
  @override
  bool operator ==(Object other) =>
      other is CommandFailure &&
      other.error == error &&
      other.stackTrace == stackTrace;

  @override
  int get hashCode => Object.hash(CommandFailure, error, stackTrace);

  @override
  String toString() => 'CommandFailure<$T>($error)';
}
