import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/command/command_registry.dart';
import 'package:zuraffa_tui/src/command/tui_command.dart';
import 'package:zuraffa_tui/src/config/tui_config.dart';
import 'package:zuraffa_tui/src/core/component.dart';
import 'package:zuraffa_tui/src/routing/tui_app.dart';

import '../../helpers/tui_harness.dart';

class _LabelScreen extends Screen {
  const _LabelScreen(this.label);

  final String label;

  @override
  nocterm.Component build(nocterm.BuildContext context) => nocterm.Text(label);
}

void main() {
  group('TuiApp quit guard (issue #15)', () {
    test('quits at the root when no write is pending', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final registry = TuiCommandRegistry();
      var exits = 0;
      var blocked = 0;

      await harness.mount(
        TuiApp(
          commands: registry,
          onExitAtRoot: () => exits++,
          onExitBlocked: () => blocked++,
        ),
      );
      await harness.type('q');

      expect(exits, 1);
      expect(blocked, 0);
    });

    test('refuses to quit while a write is in flight', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final registry = TuiCommandRegistry();
      final completer = Completer<int>();
      final command = TuiCommand<int>(
        registry: registry,
        action: (_) => completer.future,
      );
      var exits = 0;
      var blocked = 0;

      await harness.mount(
        TuiApp(
          commands: registry,
          onExitAtRoot: () => exits++,
          onExitBlocked: () => blocked++,
        ),
      );
      final running = command.run();
      expect(registry.hasPending, isTrue);

      await harness.type('q');
      expect(exits, 0);
      expect(blocked, 1);

      completer.complete(1);
      await running;

      await harness.press('escape');
      expect(exits, 1);
      expect(blocked, 1);
    });

    test('fromConfig forwards commands and onExitBlocked', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final registry = TuiCommandRegistry();
      final completer = Completer<int>();
      final command = TuiCommand<int>(
        registry: registry,
        action: (_) => completer.future,
      );
      var exits = 0;
      var blocked = 0;
      final config = TuiConfigAccess.load(
        args: const [],
        environment: const {},
      );

      await harness.mount(
        TuiApp.fromConfig(
          config,
          commands: registry,
          onExitAtRoot: () => exits++,
          onExitBlocked: () => blocked++,
        ),
      );
      final running = command.run();

      await harness.type('q');
      expect(exits, 0);
      expect(blocked, 1);

      completer.complete(1);
      await running;
    });

    test('a pending write does not block popping back to the root', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final registry = TuiCommandRegistry();
      final completer = Completer<int>();
      final command = TuiCommand<int>(
        registry: registry,
        action: (_) => completer.future,
      );
      final key = nocterm.GlobalKey<TuiAppState>();
      var exits = 0;

      await harness.mount(
        TuiApp(
          key: key,
          routes: {'tasks': (_) => const _LabelScreen('tasks-screen')},
          commands: registry,
          onExitAtRoot: () => exits++,
        ),
      );
      key.currentState!.push('tasks');
      await harness.pumpAndSettle();
      final running = command.run();

      await harness.type('q');
      expect(key.currentState!.canPop, isFalse);
      expect(exits, 0);

      await harness.type('q');
      expect(exits, 0);

      completer.complete(1);
      await running;
    });
  });
}
