/// The session scope every screen of a [TuiApp] is mounted under (issue #16).
library;

import 'package:nocterm/nocterm.dart' as nocterm;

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
    required super.child,
  });

  /// The router state of the enclosing [TuiApp].
  final TuiAppState app;

  /// The shared app state object the caller handed to [TuiApp].
  ///
  /// It is the same instance on every screen; mutating it mutates the app's
  /// state. Screens rebuild when the router navigates, so a mutation followed
  /// by a navigation is visible everywhere.
  final Object? state;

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
      !identical(oldComponent.state, state);
}

/// Convenience access to the session scope from a build context.
extension TuiSessionContext on nocterm.BuildContext {
  /// The nearest [TuiSessionScope], or `null` outside a [TuiApp].
  TuiSessionScope? get tuiSession => TuiSessionScope.maybeOf(this);
}
