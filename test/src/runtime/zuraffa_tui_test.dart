import 'dart:io';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/config/tui_config.dart';
import 'package:zuraffa_tui/src/edge/tty_guard.dart';
import 'package:zuraffa_tui/src/logging/tui_log.dart';
import 'package:zuraffa_tui/src/runtime/zuraffa_tui.dart';
import 'package:zuraffa_tui/src/core/component.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';
import 'package:zuraffa_tui/src/input/key_bindings.dart';

void main() {
  group('ZuraffaTui entry point (FR-001, SC-001, SC-006)', () {
    test('A1: ZuraffaTui.run is a public static entry point accepting a root Screen', () {
      // Proves the public API surface exists with the right signature.
      // The actual boot/render happens through nocterm's runApp; we only
      // assert the type contract here so a downstream TUI developer can call
      //   await ZuraffaTui.run(MyRootScreen());
      // from a pure-Dart main().
      final run = ZuraffaTui.run;
      expect(
        run,
        isA<
          Future<void> Function(
            Screen, {
            ZfaContext? context,
            ZuraffaTuiTheme? theme,
            KeyBindings? keys,
            TuiConfig? config,
          })
        >(),
        reason: 'ZuraffaTui.run must accept a Screen + named context/theme/keys/config',
      );
    });

    test('A2: config and logger are exposed through the ZfaContext', () {
      final dir = Directory.systemTemp.createTempSync('tui-runtime-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final config = TuiConfigAccess.load(
        args: ['--log-level', 'debug'],
        environment: const {},
      );
      final log = TuiLog(filePath: '${dir.path}/app.log');

      final context = ZfaContext.root().child(
        metadata: {
          TuiRuntimeMetadata.config: config,
          TuiRuntimeMetadata.log: log,
        },
      );

      expect(context.tuiConfig, same(config));
      expect(context.tuiLog, same(log));
      expect(ZfaContext.root().tuiConfig, isNull);
      expect(ZfaContext.root().tuiLog, isNull);
    });

    test('A2b: --help returns before the TTY guard', () async {
      // The test host's stdout is not a terminal: reaching
      // TtyGuard.requireTty() would throw, so completing proves the help
      // path returns first.
      await expectLater(
        ZuraffaTui.run(
          const _DemoScreen(),
          config: TuiConfigAccess.load(args: ['--help'], environment: const {}),
        ),
        completes,
      );
    });

    test('A2c: run publishes config + logger and closes the logger', () async {
      final dir = Directory.systemTemp.createTempSync('tui-runtime-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final context = _CapturingContext(ZfaContext.root());
      final config = TuiConfigAccess.load(
        args: ['--log-file', '${dir.path}/app.log'],
        environment: const {},
      );

      // Non-TTY host: the guard throws after the logger is installed, and
      // the finally block must still close it.
      await expectLater(
        ZuraffaTui.run(const _DemoScreen(), context: context, config: config),
        throwsA(isA<TuiNonTtyException>()),
      );

      final metadata = context.captured.single;
      expect(metadata[TuiRuntimeMetadata.config], same(config));
      final log = metadata[TuiRuntimeMetadata.log] as TuiLog;
      expect(log.isClosed, isTrue);
    });
  });
}

class _DemoScreen extends Screen {
  const _DemoScreen();

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return const nocterm.Column(children: [nocterm.Text('demo')]);
  }
}

/// Captures the metadata [ZuraffaTui.run] publishes on the child context it
/// derives, so the session logger stays assertable after run exits.
class _CapturingContext extends ZfaContext {
  _CapturingContext(ZfaContext base)
    : super(
        traceId: base.traceId,
        spanId: base.spanId,
        deadline: base.deadline,
        cancellation: base.cancellation,
        budget: const CostBudget.unlimited(),
        metadata: base.metadata,
        clock: base.clock,
        ids: base.ids,
      );

  final List<Map<String, Object>> captured = [];

  @override
  ZfaContext child({Map<String, Object>? metadata, ZfaPrincipal? principal}) {
    captured.add(metadata ?? const {});
    return super.child(metadata: metadata, principal: principal);
  }
}
