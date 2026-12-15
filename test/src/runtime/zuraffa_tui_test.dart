import 'dart:io';

import 'package:test/test.dart';
import 'package:zuraffa_tui/src/config/tui_config.dart';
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
      final config = TuiConfig.load(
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
  });
}
