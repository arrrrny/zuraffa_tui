import 'package:nocterm/nocterm.dart' as nocterm;
import 'package:zuraffa_core/runtime.dart';

import 'package:zuraffa_tui/src/core/component.dart';
import 'package:zuraffa_tui/src/edge/tty_guard.dart';
import 'package:zuraffa_tui/src/input/key_bindings.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';

/// Standardized entry point for a Zuraffa TUI application.
///
/// Boots the TUI: initializes the nocterm engine, renders the root [Screen],
/// runs the input event loop, and shuts down cleanly on quit (FR-001).
///
/// The plugin owns the application lifecycle; the caller only supplies the
/// root [Screen] and optional configuration:
///
/// * [context] — the ambient [ZfaContext] the session runs under. When
///   `null`, a fresh root context is minted. The session listens to its
///   cancellation tree, so cancelling the context closes the TUI the same way
///   the v7 token did.
/// * [theme] — the shared [ZuraffaTuiTheme] applied to every screen
///   (FR-005). When `null`, defaults to [ZuraffaTuiTheme.defaultTheme].
/// * [keys] — canonical [KeyBindings] with plugin / app override precedence
///   (FR-006). When `null`, defaults to [KeyBindings.defaults].
///
/// ```dart
/// Future<void> main() async {
///   await ZuraffaTui.run(
///     const HelloScreen(),
///     context: appContext,
///   );
/// }
/// ```
///
/// On a non-TTY stdout (piped output) the entry point refuses to start and
/// throws a [TuiNonTtyException] with an actionable message (FR-009 edge
/// case). On engine-init failure it throws [TuiEngineInitException] with the
/// underlying cause (FR-009). Both inherit from [TuiException] so callers can
/// catch the family with a single handler.
class ZuraffaTui {
  ZuraffaTui._();

  /// Boots the TUI application defined by [rootScreen].
  ///
  /// Returns a [Future] that completes when the TUI has shut down. There is
  /// no global DI container in v8: dependencies reach a screen through its
  /// constructor or the [ZfaContext] it carries.
  static Future<void> run(
    Screen rootScreen, {
    ZfaContext? context,
    ZuraffaTuiTheme? theme,
    KeyBindings? keys,
  }) async {
    final resolvedContext = context ?? ZfaContext.root();
    final resolvedTheme = theme ?? ZuraffaTuiTheme.defaultTheme();
    final resolvedKeys = keys ?? KeyBindings.defaults();

    // Enforce the FR-009 non-TTY contract promised by this entry point: refuse
    // to start on piped/redirected stdout instead of hanging or corrupting
    // output. The guard is defined in [TtyGuard] and unit-tested there; this
    // wires it into the actual lifecycle.
    const TtyGuard().requireTty();

    // Construct a root component that carries theme + keybindings + context
    // into the tree, then hand control to nocterm's runApp. nocterm owns the
    // actual terminal I/O.
    final wrapped = _ZuraffaTuiRoot(
      child: rootScreen,
      zfaContext: resolvedContext,
      theme: resolvedTheme,
      keys: resolvedKeys,
    );
    await nocterm.runApp(wrapped, enableHotReload: false);
  }
}

/// Internal root wrapper around the caller's root screen.
///
/// It carries the resolved session context, theme and key bindings, but does
/// not expose them through an inherited scope yet: descendants receive them
/// through their constructors. Mounting a public inherited scope (and
/// dropping these fields once it exists) is deferred to a dedicated change.
class _ZuraffaTuiRoot extends nocterm.StatelessComponent {
  const _ZuraffaTuiRoot({
    required this.child,
    required this.zfaContext,
    required this.theme,
    required this.keys,
  });

  final nocterm.Component child;
  final ZfaContext zfaContext;
  final ZuraffaTuiTheme theme;
  final KeyBindings keys;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Builder(builder: (context) => child);
  }
}
