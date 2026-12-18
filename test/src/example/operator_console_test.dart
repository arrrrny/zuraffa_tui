import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/zuraffa_tui.dart';

import '../../../example/main.dart';
import '../../helpers/tui_harness.dart';

void main() {
  group('operator console example', () {
    late TuiHarness harness;
    late nocterm.GlobalKey<OperatorConsoleState> key;

    Future<void> mount() async {
      harness = TuiHarness(size: const nocterm.Size(110, 32));
      addTearDown(harness.dispose);
      key = nocterm.GlobalKey<OperatorConsoleState>();
      await harness.mount(
        TuiApp(
          home: OperatorConsoleScreen(
            key: key,
            autoTick: false,
            commandDelay: Duration.zero,
          ),
        ),
      );
      await harness.pumpAndSettle();
    }

    test('composes the table, detail pane, status bar and hint bar', () async {
      await mount();

      final frame = harness.lastFrameText;
      expect(frame, contains('TASKS'));
      expect(frame, contains('TASK DETAIL'));
      expect(frame, contains('STREAMING LOG'));
      expect(frame, contains('t-1042'));
      expect(frame, contains('ready'));
      expect(frame, contains('j'));
      expect(frame, contains('q quit'));
      expect(frame, contains('actions'));
    });

    test('j/k move the selection and the detail pane follows', () async {
      await mount();
      expect(harness.lastFrameText, contains('Review PR zuraffa#218'));

      await harness.type('j');
      expect(key.currentState!.selectedTask.id, 't-1043');
      expect(harness.lastFrameText, contains('Drain webhook queue'));

      await harness.type('k');
      expect(key.currentState!.selectedTask.id, 't-1042');
    });

    test('the action menu overlay drives a confirm dialog and a fake '
        'async command', () async {
      await mount();

      await harness.type('a');
      expect(key.currentState!.overlay, ConsoleOverlay.actions);
      expect(harness.lastFrameText, contains('ACTIONS'));

      await harness.type('j');
      await harness.type('k');
      await harness.press('enter');
      expect(key.currentState!.overlay, ConsoleOverlay.confirm);
      expect(harness.lastFrameText, contains('CONFIRM'));

      await harness.type('y');
      expect(key.currentState!.overlay, ConsoleOverlay.none);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await harness.pumpAndSettle();

      final task = key.currentState!.selectedTask;
      expect(task.attempts, 2);
      expect(task.state, isIn(const <String>['done', 'failed']));
      expect(
        key.currentState!.logLines,
        anyElement(startsWith('sync ${task.id} → ')),
      );
    });

    test('the fake ticker streams into the log viewer', () async {
      await mount();
      final before = key.currentState!.logLines.length;

      key.currentState!.tickLog();
      await harness.pumpAndSettle();

      expect(key.currentState!.logLines.length, before + 1);
      expect(harness.lastFrameText, contains('queue depth'));
    });
  });
}
