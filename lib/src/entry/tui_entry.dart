/// Process-level entry scaffold for a Zuraffa TUI application (FR-001).
///
/// Every Zuraffa TUI app repeats the same `main` boilerplate: parse the
/// command line, refuse a non-interactive stdout, install signal handlers,
/// boot the engine, restore the terminal on every exit path. [TuiEntry] owns
/// that lifecycle so an app's entry point is one line:
///
/// ```dart
/// Future<void> main(List<String> args) async {
///   exitCode = await TuiEntry().run(const AppScreen(), args: args);
/// }
/// ```
///
/// The scaffold is built from four injectable process seams so its lifecycle
/// is unit-testable without a real terminal:
///
/// * [TuiTerminal] — TTY detection, final flush and terminal restore;
/// * [TuiOutput] — stdout / stderr;
/// * [TuiSignals] — SIGINT / SIGTERM;
/// * [TuiScreenRunner] — the session itself (defaults to [ZuraffaTui.run]).
///
/// Behavior:
/// * `-h` / `--help` and `--version` print to stdout and exit `0` even on a
///   piped stdout (they never touch the terminal).
/// * A non-TTY stdout is refused with an actionable message and a non-zero
///   exit code, immediately — it never hangs.
/// * SIGINT / SIGTERM request a cooperative shutdown: the engine is asked to
///   stop, the session is awaited (bounded by [TuiEntryConfig.shutdownTimeout]),
///   tracked writes are settled or reported, the final frame is flushed and
///   the terminal is restored. The exit code is `0`.
/// * An uncaught session error still restores the terminal, and exits
///   non-zero.
library;

import 'dart:async';
import 'dart:io';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_core/runtime.dart';

import '../edge/tty_guard.dart';
import '../input/key_bindings.dart';
import '../routing/tui_app.dart';
import '../runtime/zuraffa_tui.dart';
import '../theme/theme.dart';

/// The exit codes [TuiEntry.run] returns.
///
/// * [ok] — the session ran, or shut down cooperatively on a signal.
/// * [notTty] — stdout is piped/redirected: the TUI cannot start.
/// * [usage] — an unrecognized command-line argument.
/// * [failure] — an uncaught error escaped the session.
abstract final class TuiExitCode {
  /// The session completed, or a signal shut it down cleanly.
  static const int ok = 0;

  /// stdout is not an interactive terminal; the TUI was not started.
  static const int notTty = 1;

  /// The command line could not be parsed.
  static const int usage = 64;

  /// An uncaught error escaped the session.
  static const int failure = 70;
}

/// Bring-your-own configuration for [TuiEntry].
///
/// Everything the scaffold wires into the session lives here: the identity
/// printed by `--version` / `--help`, the v8 kernel [context] (the DI surface),
/// the shared [theme] and [keys], and the shutdown budgets.
class TuiEntryConfig {
  const TuiEntryConfig({
    this.appName = 'zuraffa_tui',
    this.version = 'dev',
    this.description = 'Zuraffa terminal UI runtime',
    this.context,
    this.theme,
    this.keys,
    this.shutdownTimeout = const Duration(seconds: 10),
    this.writeTimeout = const Duration(seconds: 5),
    this.log,
  });

  /// The application name printed in help, version and error output.
  final String appName;

  /// The application version printed by `--version` and the help header.
  final String version;

  /// One-line description printed in the help header.
  final String description;

  /// The ambient v8 kernel context the session runs under.
  ///
  /// This is the scaffold's DI surface: v8 has no global container, so
  /// dependencies reach a screen through its constructor or this context.
  final ZfaContext? context;

  /// The shared theme applied to every screen.
  final ZuraffaTuiTheme? theme;

  /// The canonical key bindings with plugin / app override precedence.
  final KeyBindings? keys;

  /// How long a signalled session may take to settle before the scaffold
  /// stops waiting and restores the terminal anyway.
  final Duration shutdownTimeout;

  /// How long tracked writes may take to settle before they are reported as
  /// abandoned instead of awaited.
  final Duration writeTimeout;

  /// Diagnostics sink. When `null`, reports go to stderr through
  /// [TuiOutput.writeError]; an app with a logger routes them there instead.
  final void Function(String message)? log;
}

/// The process-level terminal the entry scaffold drives.
///
/// Implemented for real by [ProcessTuiTerminal]; tests inject a fake.
abstract interface class TuiTerminal {
  /// Whether stdout is attached to an interactive terminal.
  bool get isTty;

  /// Flushes buffered output (the final frame) to the terminal.
  Future<void> flush();

  /// Best-effort restore of the terminal to a usable state: cursor shown,
  /// colors reset, mouse tracking off, alternate screen left.
  Future<void> restore();

  /// Asks the running engine to stop cooperatively.
  void requestShutdown();
}

/// The process-level output seam.
abstract interface class TuiOutput {
  /// Writes a line to stdout.
  void writeOut(String message);

  /// Writes a line to stderr.
  void writeError(String message);
}

/// The process-level signal seam.
abstract interface class TuiSignals {
  /// Interrupt (Ctrl+C).
  Stream<ProcessSignal> get sigint;

  /// Termination (`kill`).
  Stream<ProcessSignal> get sigterm;
}

/// Boots and runs one TUI session to completion.
///
/// The default is [ZuraffaTui.run]'s signature: a root [Component] plus the
/// optional context / theme / keys. Tests inject a fake to drive the
/// lifecycle.
typedef TuiScreenRunner = Future<void> Function(
  nocterm.Component screen, {
  ZfaContext? context,
  ZuraffaTuiTheme? theme,
  KeyBindings? keys,
});

/// The reusable `main` of a Zuraffa TUI app.
///
/// See the library docs for the full lifecycle contract. One instance owns one
/// process entry: call [run] once.
class TuiEntry {
  TuiEntry({
    this.config = const TuiEntryConfig(),
    TuiTerminal? terminal,
    TuiOutput? output,
    TuiSignals? signals,
    TuiScreenRunner? runner,
  }) : _terminal = terminal ?? const ProcessTuiTerminal(),
       _output = output ?? const StdioTuiOutput(),
       _signals = signals ?? const ProcessTuiSignals(),
       _runner = runner ?? ZuraffaTui.run;

  /// Identity, kernel context, theme, keys and shutdown budgets.
  final TuiEntryConfig config;

  final TuiTerminal _terminal;
  final TuiOutput _output;
  final TuiSignals _signals;
  final TuiScreenRunner _runner;

  final Completer<void> _shutdownRequested = Completer<void>();
  final List<Future<void>> _pendingWrites = <Future<void>>[];
  StreamSubscription<ProcessSignal>? _sigintSubscription;
  StreamSubscription<ProcessSignal>? _sigtermSubscription;
  bool _finalized = false;

  /// Runs [screen] as the process's TUI, returning the process exit code.
  ///
  /// [args] is the raw command line (without the executable name); the
  /// scaffold owns `-h` / `--help` / `--version` / `--route` and rejects
  /// anything else. `--route tasks/123` deep-links a [TuiApp] root to that
  /// route; roots that are not a [TuiApp] ignore it.
  Future<int> run(
    nocterm.Component screen, {
    List<String> args = const [],
  }) async {
    final cli = _CliArgs.parse(args);
    switch (cli.action) {
      case _CliAction.help:
        _output.writeOut(_helpText);
        return TuiExitCode.ok;
      case _CliAction.version:
        _output.writeOut('${config.appName} ${config.version}');
        return TuiExitCode.ok;
      case _CliAction.run:
        break;
    }

    if (cli.unknown.isNotEmpty) {
      _output.writeError(
        '${config.appName}: unrecognized argument "${cli.unknown.first}"',
      );
      _output.writeError('');
      _output.writeError(_helpText);
      return TuiExitCode.usage;
    }

    if (!_terminal.isTty) {
      _output.writeError(
        '${config.appName}: cannot start the TUI: stdout is not an '
        'interactive terminal (piped or redirected).',
      );
      _output.writeError(
        'Run from a real terminal, or use --help / --version for '
        'non-interactive output.',
      );
      return TuiExitCode.notTty;
    }

    _installSignalHandlers();
    try {
      // A signal may have arrived between the TTY check and the session
      // start; honoring it here avoids booting an engine nobody wants.
      if (_shutdownRequested.isCompleted) return TuiExitCode.ok;
      return await _runSession(_withRoute(screen, cli.route));
    } finally {
      await _cancelSignalHandlers();
      await _finalize();
    }
  }

  /// Applies a `--route` deep link to a [TuiApp] root; other roots are
  /// returned unchanged.
  static nocterm.Component _withRoute(nocterm.Component screen, String? route) {
    if (route == null || route.isEmpty || screen is! TuiApp) return screen;
    return screen.withInitialRoute(route);
  }

  /// Registers an asynchronous write that must settle before the terminal is
  /// restored.
  ///
  /// Apps track their own in-flight output (a log write, a network-backed
  /// list refresh) so a shutdown settles or reports it instead of dropping
  /// it. Writes tracked after the scaffold finalized are reported instead of
  /// awaited.
  void trackWrite(Future<void> write) {
    if (_finalized) {
      write.catchError((Object error) {
        _report('${config.appName}: a write failed after shutdown: $error');
      });
      return;
    }
    // Listen immediately: a write that fails before finalize would otherwise
    // be an unhandled async error with no listener attached until shutdown.
    _pendingWrites.add(
      write.catchError((Object error) {
        _report('${config.appName}: a pending write failed: $error');
      }),
    );
  }

  Future<int> _runSession(nocterm.Component screen) async {
    // Future.sync turns a synchronous runner throw into a failed future, so
    // it takes the same catch path as an async error (exit code 70).
    final session = Future.sync(
      () => _runner(
        screen,
        context: config.context,
        theme: config.theme,
        keys: config.keys,
      ),
    );

    // The deadline only exists once a shutdown is requested: a long-running
    // session with no signal must never be cut short.
    final deadline = Completer<bool>();
    Timer? deadlineTimer;
    unawaited(
      _shutdownRequested.future.then((_) {
        if (deadline.isCompleted) return;
        deadlineTimer = Timer(config.shutdownTimeout, () {
          if (!deadline.isCompleted) deadline.complete(true);
        });
      }),
    );

    try {
      final timedOut = await Future.any<bool>([
        session.then((_) => false),
        deadline.future,
      ]);
      if (timedOut) {
        // The race is over but the session is still running: keep a listener
        // so a later error is reported instead of becoming unhandled.
        unawaited(
          session.then(
            (_) {},
            onError: (Object error, StackTrace _) {
              _report(
                '${config.appName}: the TUI ended with an error after the '
                'shutdown timeout: $error',
              );
            },
          ),
        );
        _report(
          '${config.appName}: the TUI did not settle within '
          '${_describe(config.shutdownTimeout)} of the shutdown request; '
          'restoring the terminal.',
        );
      }
      return TuiExitCode.ok;
    } on Object catch (error, stackTrace) {
      if (_shutdownRequested.isCompleted) {
        // The session was already being torn down: report the error, but the
        // signal's exit code (0) stands.
        _report(
          '${config.appName}: the TUI ended with an error during '
          'shutdown: $error',
        );
        return TuiExitCode.ok;
      }
      _report('${config.appName}: uncaught error: $error');
      _report(stackTrace.toString());
      return TuiExitCode.failure;
    } finally {
      // A pending deadline Timer would keep the isolate alive after `run`
      // returns; cancel it once the race is decided.
      deadlineTimer?.cancel();
    }
  }

  void _installSignalHandlers() {
    _sigintSubscription = _signals.sigint.listen(_onSignal);
    _sigtermSubscription = _signals.sigterm.listen(_onSignal);
  }

  Future<void> _cancelSignalHandlers() async {
    await _sigintSubscription?.cancel();
    await _sigtermSubscription?.cancel();
    _sigintSubscription = null;
    _sigtermSubscription = null;
  }

  void _onSignal(ProcessSignal signal) {
    if (_shutdownRequested.isCompleted) return;
    _shutdownRequested.complete();
    _report('${config.appName}: received $signal, shutting down');
    try {
      _terminal.requestShutdown();
    } on Object catch (error) {
      _report(
        '${config.appName}: could not request the engine shutdown: '
        '$error',
      );
    }
  }

  /// Settles tracked writes, flushes the final frame and restores the
  /// terminal. Restore runs even when settling or flushing fails.
  Future<void> _finalize() async {
    if (_finalized) return;
    _finalized = true;
    try {
      await _settlePendingWrites();
    } finally {
      try {
        await _terminal.flush().timeout(config.writeTimeout);
      } on Object catch (error) {
        _report('${config.appName}: the final frame flush failed: $error');
      }
      try {
        await _terminal.restore().timeout(config.writeTimeout);
      } on Object catch (error) {
        _report('${config.appName}: the terminal restore failed: $error');
      }
    }
  }

  Future<void> _settlePendingWrites() async {
    while (_pendingWrites.isNotEmpty) {
      final pending = List<Future<void>>.of(_pendingWrites);
      _pendingWrites.clear();
      try {
        await Future.wait(pending).timeout(config.writeTimeout);
      } on TimeoutException {
        _report(
          '${config.appName}: ${pending.length} pending write(s) did not '
          'settle within ${_describe(config.writeTimeout)}; continuing '
          'shutdown.',
        );
        return;
      } on Object catch (error) {
        _report('${config.appName}: a pending write failed: $error');
      }
    }
  }

  void _report(String message) {
    final log = config.log;
    if (log != null) {
      log(message);
      return;
    }
    _output.writeError(message);
  }

  String get _helpText => <String>[
    '${config.appName} ${config.version}',
    config.description,
    '',
    'Usage: ${config.appName} [options]',
    '',
    'Runs the terminal UI on an interactive terminal (TTY).',
    '',
    'Options:',
    '  -h, --help         Print this help and exit.',
    '      --version      Print the version and exit.',
    '      --route <name> Open a deep-link route at startup (TuiApp roots).',
  ].join('\n');
}

enum _CliAction { run, help, version }

class _CliArgs {
  const _CliArgs(this.action, this.unknown, this.route);

  factory _CliArgs.parse(List<String> args) {
    var action = _CliAction.run;
    String? route;
    final unknown = <String>[];
    for (var index = 0; index < args.length; index++) {
      final arg = args[index];
      switch (arg) {
        case '-h' || '--help':
          action = _CliAction.help;
        case '--version':
          if (action != _CliAction.help) action = _CliAction.version;
        case '--route':
          if (index + 1 < args.length && !args[index + 1].startsWith('-')) {
            route = args[++index];
          } else {
            unknown.add(arg);
          }
        default:
          if (arg.startsWith('--route=')) {
            route = arg.substring('--route='.length);
          } else {
            unknown.add(arg);
          }
      }
    }
    return _CliArgs(action, unknown, route);
  }

  final _CliAction action;
  final List<String> unknown;
  final String? route;
}

/// The real terminal, backed by this process's stdout.
class ProcessTuiTerminal implements TuiTerminal {
  const ProcessTuiTerminal();

  @override
  bool get isTty => const TtyGuard().isTty();

  @override
  Future<void> flush() async {
    await stdout.flush();
    await stderr.flush();
  }

  @override
  Future<void> restore() async {
    try {
      // Show the cursor, reset SGR, disable mouse tracking, leave the
      // alternate screen. Idempotent and safe when nothing was enabled, so a
      // terminal is usable even when the engine died before its own cleanup.
      stdout.write(
        '\x1b[?25h'
        '\x1b[0m'
        '\x1b[?1000l\x1b[?1002l\x1b[?1003l\x1b[?1006l'
        '\x1b[?1049l',
      );
    } on Object catch (_) {
      // A closed stdout has nothing to restore.
    }
    await flush();
  }

  @override
  void requestShutdown() {
    try {
      nocterm.shutdownApp();
    } on Object catch (_) {
      // No engine is running: the entry's own finalize path owns the
      // restore, and the signal's exit code still returns 0.
    }
  }
}

/// The real output, backed by this process's stdout / stderr.
class StdioTuiOutput implements TuiOutput {
  const StdioTuiOutput();

  @override
  void writeOut(String message) => stdout.writeln(message);

  @override
  void writeError(String message) => stderr.writeln(message);
}

/// The real signals, backed by [ProcessSignal.watch].
class ProcessTuiSignals implements TuiSignals {
  const ProcessTuiSignals();

  @override
  Stream<ProcessSignal> get sigint => ProcessSignal.sigint.watch();

  @override
  Stream<ProcessSignal> get sigterm => ProcessSignal.sigterm.watch();
}

String _describe(Duration duration) {
  if (duration.inMilliseconds < 1000) return '${duration.inMilliseconds}ms';
  return '${(duration.inMilliseconds / 1000).toStringAsFixed(1)}s';
}
