/// The session scope every screen of a [TuiApp] is mounted under (issue #16).
library;

import 'package:nocterm_plus/nocterm.dart' as nocterm;

import 'tui_app.dart';

/// Carries the caller-owned shared app state and the router to every screen.
///
/// [TuiApp] mounts one of these above the current screen, so a screen reads
/// them from its own build context:
///
/// ```dart
/// final session = TuiSessionScope.of(context);
/// final state = session.state as AppState;
/// session.app.push('tasks/123');
/// ```
class TuiSessionScope extends nocterm.InheritedComponent {
  const TuiSessionScope({
    super.key,
    required this.app,
    required this.state,
    this.revision = 0,
    required super.child,
  });

  /// The router state of the enclosing [TuiApp].
  final TuiAppState app;

  /// The shared app state object the caller handed to [TuiApp].
  ///
  /// It is the same instance on every screen; mutating it mutates the app's
  /// state. Screens rebuild when the router navigates or when
  /// [TuiAppState.updateSession] publishes the state, so a mutation followed
  /// by either is visible everywhere.
  final Object? state;

  /// Monotonic counter bumped by [TuiAppState.updateSession].
  ///
  /// [updateShouldNotify] compares it so a mutation of the same [state]
  /// instance still notifies every dependent screen.
  final int revision;

  /// The nearest session scope, or `null` outside a [TuiApp].
  static TuiSessionScope? maybeOf(nocterm.BuildContext context) =>
      context.dependOnInheritedComponentOfExactType<TuiSessionScope>();

  /// The nearest session scope; throws when the screen is not under a
  /// [TuiApp].
  static TuiSessionScope of(nocterm.BuildContext context) {
    final scope = maybeOf(context);
    if (scope == null) {
      throw StateError(
        'TuiSessionScope.of: no TuiSessionScope above this context. '
        'Screens must be built by a TuiApp.',
      );
    }
    return scope;
  }

  @override
  bool updateShouldNotify(covariant TuiSessionScope oldComponent) =>
      !identical(oldComponent.app, app) ||
      !identical(oldComponent.state, state) ||
      oldComponent.revision != revision;
}

/// Convenience access to the session scope from a build context.
extension TuiSessionContext on nocterm.BuildContext {
  /// The nearest [TuiSessionScope], or `null` outside a [TuiApp].
  TuiSessionScope? get tuiSession => TuiSessionScope.maybeOf(this);
}
