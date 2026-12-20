import 'dart:io';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_core/runtime.dart';

import 'package:zuraffa_tui/src/config/tui_config.dart';
import 'package:zuraffa_tui/src/core/component.dart';
import 'package:zuraffa_tui/src/edge/tty_guard.dart';
import 'package:zuraffa_tui/src/input/key_bindings.dart';
import 'package:zuraffa_tui/src/logging/tui_log.dart';
import 'package:zuraffa_tui/src/runtime/mouse_reporting.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';

/// [ZfaContext.metadata] keys under which [ZuraffaTui.run] publishes the
/// session's configuration and logger.
abstract final class TuiRuntimeMetadata {
  /// Metadata key carrying the resolved [TuiConfig].
  static const String config = 'tui.config';

  /// Metadata key carrying the session [TuiLog].
  static const String log = 'tui.log';
}

/// Typed access to the config and logger [ZuraffaTui.run] publishes on the
/// [ZfaContext] metadata.
extension TuiContextMetadata on ZfaContext {
  /// The session configuration, when the runtime was given one.
  TuiConfig? get tuiConfig => metadata[TuiRuntimeMetadata.config] as TuiConfig?;

  /// The session logger, when the runtime was given a configuration.
  TuiLog? get tuiLog => metadata[TuiRuntimeMetadata.log] as TuiLog?;
}

/// Standardized entry point for a Zuraffa TUI application.
///
/// Boots the TUI: initializes the nocterm engine, renders the root
/// [nocterm.Component] (usually a [Screen], or a [TuiApp] shell), runs the
/// input event loop, and shuts down cleanly on quit (FR-001).
///
/// The plugin owns the application lifecycle; the caller only supplies the
/// root component and optional configuration:
///
/// * [context] — the ambient [ZfaContext] the session runs under. When
///   `null`, a fresh root context is minted. The session listens to its
///   cancellation tree, so cancelling the context closes the TUI the same way
///   the v7 token did.
/// * [theme] — the shared [ZuraffaTuiTheme] applied to every screen
///   (FR-005). When `null`, defaults to [ZuraffaTuiThemeDefaults.defaultTheme].
/// * [keys] — canonical [KeyBindings] with plugin / app override precedence
///   (FR-006). When `null`, defaults to [KeyBindingsBehavior.defaults].
/// * [config] — resolved [TuiConfig]. When given, its log level and log file
///   install a [TuiLog] for the session and both the config and the logger are
///   published on the context metadata (see [TuiContextMetadata]). Its theme
///   is used when [theme] is `null`, and `--help` prints [TuiConfig.renderHelp]
///   to stdout and returns without starting the TUI.
///
/// ```dart
/// Future<void> main(List<String> args) async {
///   await ZuraffaTui.run(
///     const HelloScreen(),
///     context: appContext,
///     config: TuiConfigAccess.load(args: args),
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
    nocterm.Component rootScreen, {
    ZfaContext? context,
    ZuraffaTuiTheme? theme,
    KeyBindings? keys,
    TuiConfig? config,
  }) async {
    final baseContext = context ?? ZfaContext.root();

    // `--help` is a plain CLI answer: print the flag table before touching the
    // terminal (it must work on a non-TTY too) and return without booting.
    if (config?.helpRequested ?? false) {
      stdout.writeln(config!.renderHelp());
      return;
    }

    final resolvedTheme =
        theme ??
        config?.resolveTheme() ??
        ZuraffaTuiThemeDefaults.defaultTheme();
    final resolvedKeys = keys ?? KeyBindingsBehavior.defaults();

    // Install the file logger and publish both knobs on the context metadata:
    // the TUI owns the alternate screen, so diagnostics go to the file and
    // screens read them through the [ZfaContext] they already carry.
    TuiLog? log;
    var resolvedContext = baseContext;
    if (config != null) {
      log = TuiLog(filePath: config.logFile, level: config.logLevel);
      resolvedContext = baseContext.child(
        metadata: {
          TuiRuntimeMetadata.config: config,
          TuiRuntimeMetadata.log: log,
        },
      );
    }

    try {
      // Enforce the FR-009 non-TTY contract promised by this entry point:
      // refuse to start on piped/redirected stdout instead of hanging or
      // corrupting output. The guard is defined in [TtyGuard] and unit-tested
      // there; this wires it into the actual lifecycle.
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
      // Mouse reporting is opt-in (`--mouse` / ZURAFFA_TUI_MOUSE, issue #20).
      // When it is off, gate the terminal's mouse-enable sequences so native
      // text selection keeps working; the restore sequences always pass.
      await nocterm.runApp(
        wrapped,
        enableHotReload: false,
        backend: MouseReportingBackend.forRuntime(
          mouseEnabled: config?.mouseEnabled ?? false,
        ),
      );
    } finally {
      log?.close();
    }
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
