/// REQ-15: pub.dev compliance and the packaged operator console example.
library;

import 'dart:io';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_tui/zuraffa_tui.dart';

import 'package:zuraffa_tui_example/headless_harness.dart';
import 'package:zuraffa_tui_example/req_runner.dart';

import '../main.dart' as console;

/// Verifies the pub.dev packaging contract of `example/pubspec.yaml`.
void verifyExamplePubspec() {
  final pubspec = File('pubspec.yaml');
  check(pubspec.existsSync(), 'example/pubspec.yaml exists');
  final content = pubspec.readAsStringSync();
  check(content.contains('publish_to: none'), 'example is publish_to: none');
  check(
    content.contains('path: ../'),
    'example resolves zuraffa_tui from the local checkout',
  );
  check(
    !content.contains('dependency_overrides'),
    'example declares no dependency_overrides',
  );
  check(
    !content.contains('equatable:'),
    'example carries no direct equatable pin (inherits equatable ^3)',
  );
}

/// Verifies the operator console deterministically with zero TTY and no
/// network or timers.
Future<void> verifyOperatorConsole() async {
  verifyExamplePubspec();

  final appKey = nocterm.GlobalKey<console.OperatorConsoleState>();
  await withHarness((harness) async {
    await harness.mount(
      TuiApp(
        home: console.OperatorConsoleScreen(
          key: appKey,
          autoTick: false,
          commandDelay: Duration.zero,
          tickInterval: const Duration(milliseconds: 5),
        ),
      ),
    );
    await harness.pumpAndSettle();

    final state = appKey.currentState!;
    final frame = harness.lastFrameText;
    check(frame.contains('TASKS'), 'task table rendered');
    check(frame.contains('TASK DETAIL'), 'detail pane rendered');
    check(frame.contains('STREAMING LOG'), 'log pane rendered');
    check(frame.contains('t-1042'), 'selected task rendered');
    check(frame.contains('ready'), 'status bar rendered');
    check(frame.contains('j'), 'key hint bar rendered');
    check(frame.contains('actions'), 'action hint rendered');

    checkEquals(state.selectedTask.id, 't-1042', 'initial selection');
    await harness.type('j');
    checkEquals(state.selectedTask.id, 't-1043', 'j moves selection');
    check(
      harness.lastFrameText.contains('Drain webhook queue'),
      'detail pane follows selection',
    );
    await harness.type('k');
    checkEquals(state.selectedTask.id, 't-1042', 'k moves selection back');

    // Action menu -> confirm dialog -> fake async command.
    await harness.type('a');
    checkEquals(state.overlay, console.ConsoleOverlay.actions, 'menu opens');
    check(harness.lastFrameText.contains('ACTIONS'), 'action overlay rendered');
    await harness.type('j');
    await harness.type('k');
    await harness.press('enter');
    checkEquals(state.overlay, console.ConsoleOverlay.confirm, 'confirm opens');
    check(
      harness.lastFrameText.contains('CONFIRM'),
      'confirm overlay rendered',
    );
    await harness.type('y');
    checkEquals(state.overlay, console.ConsoleOverlay.none, 'confirm closes');
    await harness.pumpAndSettle();

    final task = state.selectedTask;
    checkEquals(task.attempts, 2, 'fake command increments attempts');
    check(
      task.state == 'done' || task.state == 'failed',
      'fake command resolves task state',
    );
    check(
      state.logLines.any((String line) => line.startsWith('sync t-1042 → ')),
      'fake command appends a log line',
    );

    // Fake ticker streams into the log viewer.
    final before = state.logLines.length;
    state.tickLog();
    await harness.pumpAndSettle();
    checkEquals(state.logLines.length, before + 1, 'tickLog appends one line');
    check(
      harness.lastFrameText.contains('queue depth'),
      'ticked line rendered in log viewer',
    );
  });
}
