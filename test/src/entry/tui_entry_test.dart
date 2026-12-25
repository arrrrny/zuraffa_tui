import 'dart:async';
import 'dart:io';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/core/component.dart';
import 'package:zuraffa_tui/src/edge/tty_guard.dart';
import 'package:zuraffa_tui/src/entry/tui_entry.dart';
import 'package:zuraffa_tui/src/input/key_bindings.dart';
import 'package:zuraffa_tui/src/routing/tui_app.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';

/// A screen that is never rendered: the entry tests exercise the process
/// lifecycle, not the nocterm tree.
class _TestScreen extends Screen {
  const _TestScreen();

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
      const nocterm.Text('entry test');
}

class _FakeTerminal implements TuiTerminal {
  _FakeTerminal({
    this.isTty = true,
    this.journal,
    this.flushError,
    this.restoreError,
  });

  @override
  bool isTty;

  final List<String>? journal;
  int flushCalls = 0;
  int restoreCalls = 0;
  int shutdownRequests = 0;

  /// When set, [flush]/[restore] throw it after recording the call, so the
  /// finalize error paths (issue #59) run against a fake tty.
  final Object? flushError;
  final Object? restoreError;

  @override
  Future<void> flush() async {
    flushCalls++;
    journal?.add('flush');
    if (flushError != null) throw flushError!;
  }

  @override
  Future<void> restore() async {
    restoreCalls++;
    journal?.add('restore');
    if (restoreError != null) throw restoreError!;
  }

  @override
  void requestShutdown() {
    shutdownRequests++;
    journal?.add('requestShutdown');
  }
}

class _FakeOutput implements TuiOutput {
  final StringBuffer out = StringBuffer();
  final StringBuffer err = StringBuffer();

  @override
  void writeOut(String message) => out.writeln(message);

  @override
  void writeError(String message) => err.writeln(message);
}

class _FakeSignals implements TuiSignals {
  final StreamController<ProcessSignal> intController =
      StreamController<ProcessSignal>.broadcast();
  final StreamController<ProcessSignal> termController =
      StreamController<ProcessSignal>.broadcast();

  @override
  Stream<ProcessSignal> get sigint => intController.stream;

  @override
  Stream<ProcessSignal> get sigterm => termController.stream;

  Future<void> close() async {
    await intController.close();
    await termController.close();
  }
}

void main() {
  late _FakeTerminal terminal;
  late _FakeOutput output;
  late _FakeSignals signals;
  late int runs;

  setUp(() {
    terminal = _FakeTerminal();
    output = _FakeOutput();
    signals = _FakeSignals();
    runs = 0;
  });

  tearDown(() async {
    await signals.close();
  });

  TuiEntry entry({
    TuiEntryConfig config = const TuiEntryConfig(),
    TuiScreenRunner? runner,
  }) {
    return TuiEntry(
      config: config,
      terminal: terminal,
      output: output,
      signals: signals,
      runner:
          runner ??
          (screen, {context, theme, keys}) async {
            runs++;
          },
    );
  }

  group('TuiEntry off a TTY (help / version / usage)', () {
    setUp(() {
      terminal = _FakeTerminal(isTty: false);
    });

    test('--help prints usage and exits 0 without booting the TUI', () async {
      final code = await entry().run(const _TestScreen(), args: ['--help']);
      expect(code, TuiExitCode.ok);
      expect(output.out.toString(), contains('Usage:'));
      expect(output.out.toString(), contains('--help'));
      expect(output.out.toString(), contains('--version'));
      expect(runs, 0);
      expect(
        terminal.flushCalls,
        0,
        reason: 'help must not touch the terminal',
      );
      expect(terminal.restoreCalls, 0);
    });

    test('-h is an alias for --help', () async {
      final code = await entry().run(const _TestScreen(), args: ['-h']);
      expect(code, TuiExitCode.ok);
      expect(output.out.toString(), contains('Usage:'));
      expect(runs, 0);
    });

    test('--version prints the configured app name and version', () async {
      final code = await entry(
        config: const TuiEntryConfig(appName: 'demo_app', version: '9.9.9'),
      ).run(const _TestScreen(), args: ['--version']);
      expect(code, TuiExitCode.ok);
      expect(output.out.toString(), contains('demo_app 9.9.9'));
      expect(runs, 0);
    });

    test('an unknown argument is a usage error and never boots', () async {
      final code = await entry().run(const _TestScreen(), args: ['--bogus']);
      expect(code, TuiExitCode.usage);
      expect(output.err.toString(), contains('--bogus'));
      expect(runs, 0);
    });

    test(
      'piped stdout refuses to start: non-zero exit and an actionable message',
      () async {
        final code = await entry().run(const _TestScreen());
        expect(code, TuiExitCode.notTty);
        expect(output.err.toString(), contains('interactive terminal'));
        expect(output.err.toString(), contains('--help'));
        expect(runs, 0, reason: 'the TUI must never boot on a piped stdout');
        expect(
          terminal.flushCalls,
          0,
          reason: 'nothing was rendered, so nothing needs restoring',
        );
      },
    );
  });

  group('TuiEntry session lifecycle', () {
    test('a clean session exits 0 and restores the terminal once', () async {
      final code = await entry().run(const _TestScreen());
      expect(code, TuiExitCode.ok);
      expect(runs, 1);
      expect(terminal.flushCalls, 1);
      expect(terminal.restoreCalls, 1);
    });

    test(
      'an uncaught error restores the terminal and exits non-zero',
      () async {
        final code = await entry(
          runner: (screen, {context, theme, keys}) async {
            throw StateError('boom');
          },
        ).run(const _TestScreen());
        expect(code, TuiExitCode.failure);
        expect(terminal.restoreCalls, 1);
        expect(output.err.toString(), contains('boom'));
      },
    );

    test('a runner that throws synchronously restores the terminal and exits '
        'non-zero', () async {
      final code = await entry(
        runner: (screen, {context, theme, keys}) {
          throw StateError('sync boom');
        },
      ).run(const _TestScreen());
      expect(code, TuiExitCode.failure);
      expect(terminal.restoreCalls, 1);
      expect(output.err.toString(), contains('sync boom'));
    });

    test(
      'a failing final flush still restores the terminal and exits ok',
      () async {
        terminal = _FakeTerminal(flushError: StateError('flush boom'));
        final code = await entry().run(const _TestScreen());
        expect(code, TuiExitCode.ok);
        expect(terminal.flushCalls, 1);
        expect(
          terminal.restoreCalls,
          1,
          reason: 'restore must still run after a flush failure',
        );
        expect(output.err.toString(), contains('final frame flush failed'));
      },
    );

    test('a failing final restore still exits ok', () async {
      terminal = _FakeTerminal(restoreError: StateError('restore boom'));
      final code = await entry().run(const _TestScreen());
      expect(code, TuiExitCode.ok);
      expect(terminal.flushCalls, 1);
      expect(terminal.restoreCalls, 1);
      expect(output.err.toString(), contains('terminal restore failed'));
    });

    test('config wires context, theme and keys into the runner', () async {
      final context = ZfaContext.root();
      final theme = ZuraffaTuiThemeDefaults.defaultTheme();
      final keys = KeyBindingsBehavior.defaults();
      ZfaContext? seenContext;
      ZuraffaTuiTheme? seenTheme;
      KeyBindings? seenKeys;
      final code = await entry(
        config: TuiEntryConfig(context: context, theme: theme, keys: keys),
        runner: (screen, {context, theme, keys}) async {
          seenContext = context;
          seenTheme = theme;
          seenKeys = keys;
        },
      ).run(const _TestScreen());
      expect(code, TuiExitCode.ok);
      expect(seenContext, same(context));
      expect(seenTheme, same(theme));
      expect(seenKeys, same(keys));
    });

    test('--route deep-links a TuiApp root', () async {
      nocterm.Component? seen;
      final code = await entry(
        runner: (screen, {context, theme, keys}) async {
          seen = screen;
        },
      ).run(const TuiApp(routes: {}), args: ['--route', 'tasks/123']);
      expect(code, TuiExitCode.ok);
      expect(seen, isA<TuiApp>());
      expect((seen! as TuiApp).initialRoute, 'tasks/123');
    });

    test('--route=value form also deep-links', () async {
      nocterm.Component? seen;
      final code = await entry(
        runner: (screen, {context, theme, keys}) async {
          seen = screen;
        },
      ).run(const TuiApp(routes: {}), args: ['--route=tasks/9']);
      expect(code, TuiExitCode.ok);
      expect((seen! as TuiApp).initialRoute, 'tasks/9');
    });

    test('--route on a non-TuiApp screen is ignored', () async {
      nocterm.Component? seen;
      final code = await entry(
        runner: (screen, {context, theme, keys}) async {
          seen = screen;
        },
      ).run(const _TestScreen(), args: ['--route', 'tasks/123']);
      expect(code, TuiExitCode.ok);
      expect(seen, isA<_TestScreen>());
    });

    test('--route without a value is a usage error', () async {
      final code = await entry().run(const _TestScreen(), args: ['--route']);
      expect(code, TuiExitCode.usage);
      expect(runs, 0);
    });

    test('--route does not swallow --help', () async {
      final code = await entry().run(
        const _TestScreen(),
        args: ['--route', '--help'],
      );
      expect(code, TuiExitCode.ok);
      expect(output.out.toString(), contains('--route <name>'));
      expect(runs, 0);
    });
  });

  group('TuiEntry cooperative shutdown', () {
    test(
      'SIGINT requests shutdown, restores the terminal and exits 0',
      () async {
        final session = Completer<void>();
        final result = entry(
          runner: (screen, {context, theme, keys}) => session.future,
        ).run(const _TestScreen());
        await pumpEventQueue();
        signals.intController.add(ProcessSignal.sigint);
        await pumpEventQueue();
        expect(terminal.shutdownRequests, 1);
        session.complete();
        expect(await result, TuiExitCode.ok);
        expect(terminal.flushCalls, 1);
        expect(terminal.restoreCalls, 1);
      },
    );

    test('SIGTERM requests shutdown and exits 0', () async {
      final session = Completer<void>();
      final result = entry(
        runner: (screen, {context, theme, keys}) => session.future,
      ).run(const _TestScreen());
      await pumpEventQueue();
      signals.termController.add(ProcessSignal.sigterm);
      await pumpEventQueue();
      expect(terminal.shutdownRequests, 1);
      session.complete();
      expect(await result, TuiExitCode.ok);
      expect(terminal.restoreCalls, 1);
    });

    test('a session that does not settle after SIGINT is reported and the '
        'terminal is still restored', () async {
      final never = Completer<void>();
      final result = entry(
        config: const TuiEntryConfig(
          shutdownTimeout: Duration(milliseconds: 20),
        ),
        runner: (screen, {context, theme, keys}) => never.future,
      ).run(const _TestScreen());
      await pumpEventQueue();
      signals.intController.add(ProcessSignal.sigint);
      expect(await result, TuiExitCode.ok);
      expect(terminal.restoreCalls, 1);
      expect(output.err.toString(), contains('did not settle'));
    });

    test('a session that errors after the shutdown timeout is reported, not '
        'unhandled', () async {
      final never = Completer<void>();
      final result = entry(
        config: const TuiEntryConfig(
          shutdownTimeout: Duration(milliseconds: 20),
        ),
        runner: (screen, {context, theme, keys}) => never.future,
      ).run(const _TestScreen());
      await pumpEventQueue();
      signals.intController.add(ProcessSignal.sigint);
      expect(await result, TuiExitCode.ok);
      never.completeError(StateError('late boom'));
      await pumpEventQueue();
      expect(
        output.err.toString(),
        contains('late boom'),
        reason: 'the abandoned session error must be reported',
      );
    });

    test(
      'a tracked write that fails before finalize is reported, not unhandled',
      () async {
        final entryWithWrite = entry();
        entryWithWrite.trackWrite(Future<void>.error(StateError('write boom')));
        await pumpEventQueue();
        final code = await entryWithWrite.run(const _TestScreen());
        expect(code, TuiExitCode.ok);
        expect(output.err.toString(), contains('write boom'));
      },
    );

    test(
      'a tracked pending write settles before the terminal is restored',
      () async {
        final journal = <String>[];
        terminal = _FakeTerminal(journal: journal);
        final write = Completer<void>();
        unawaited(write.future.then((_) => journal.add('write-settled')));
        final entryWithWrite = entry();
        entryWithWrite.trackWrite(write.future);
        Timer(const Duration(milliseconds: 5), write.complete);
        final code = await entryWithWrite.run(const _TestScreen());
        expect(code, TuiExitCode.ok);
        expect(journal, contains('write-settled'));
        expect(journal, contains('restore'));
        expect(
          journal.indexOf('write-settled'),
          lessThan(journal.indexOf('restore')),
          reason: 'the final restore must run after pending writes settle',
        );
      },
    );

    test(
      'a pending write that never settles is reported, not hung on',
      () async {
        final never = Completer<void>();
        final entryWithWrite = entry(
          config: const TuiEntryConfig(
            writeTimeout: Duration(milliseconds: 20),
          ),
        );
        entryWithWrite.trackWrite(never.future);
        final code = await entryWithWrite.run(const _TestScreen());
        expect(code, TuiExitCode.ok);
        expect(terminal.restoreCalls, 1);
        expect(output.err.toString(), contains('pending write'));
      },
    );
  });

  group('ProcessTuiTerminal', () {
    test('isTty agrees with the shared TtyGuard', () {
      expect(
        const ProcessTuiTerminal().isTty,
        equals(const TtyGuard().isTty()),
      );
    });
  });
}
