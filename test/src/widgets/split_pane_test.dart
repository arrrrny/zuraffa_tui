import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// Acceptance tests for [SplitPane] (issue #13): a resizable master-detail
/// split with a focusable separator, per-pane min/max constraints, focus
/// transfer and a collapsible first pane.
///
/// The panes are single characters so the frame text doubles as a ruler:
/// in a horizontal split line 0 is `S<separator>D…`, so `indexOf('D')` is
/// the first pane's width plus the separator.
void main() {
  nocterm.KeyboardEvent keyEvent(
    nocterm.LogicalKey key, {
    String? character,
    bool shift = false,
  }) => nocterm.KeyboardEvent(
    logicalKey: key,
    character: character,
    modifiers: nocterm.ModifierKeys(shift: shift),
  );

  Future<nocterm.NoctermTester> pumpSplit(
    nocterm.Component split, {
    nocterm.Size size = const nocterm.Size(60, 6),
  }) async {
    final tester = await nocterm.NoctermTester.create(size: size);
    addTearDown(tester.dispose);
    await tester.pumpComponent(split);
    await tester.pump();
    return tester;
  }

  String firstLine(nocterm.NoctermTester tester) =>
      tester.terminalState.getText().split('\n').first;

  /// The first pane's rendered width, from the horizontal split ruler.
  int firstWidth(nocterm.NoctermTester tester) =>
      firstLine(tester).indexOf('D');

  group('SplitPane layout (issue #13)', () {
    test('horizontal split lays the panes side by side', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      expect(firstLine(tester), startsWith('S'));
      expect(firstWidth(tester), 11); // 10 columns + 1 separator
    });

    test('vertical split stacks the panes', () async {
      final tester = await pumpSplit(
        size: const nocterm.Size(10, 12),
        const SplitPane(
          axis: nocterm.Axis.vertical,
          initialSize: 4,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      final lines = tester.terminalState.getText().split('\n');
      expect(lines.first, startsWith('S'));
      // 4 rows of first pane, then the separator row, then the detail.
      expect(lines[4], startsWith('▲'));
      expect(lines[5], startsWith('D'));
    });

    test('percentage sizing resolves against the available extent', () async {
      final tester = await pumpSplit(
        size: const nocterm.Size(41, 5),
        const SplitPane(
          sizing: SplitPaneSizing.percentage,
          initialSize: 0.5,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      // available = 41 - 1 = 40; 0.5 * 40 = 20.
      expect(firstWidth(tester), 21);
    });
  });

  group('SplitPane resizing clamps (issue #13)', () {
    test('clamps at the first pane minimum', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          minFirst: 5,
          maxFirst: 15,
          minSecond: 4,
          maxSecond: 100,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendTab(); // focus the separator
      for (var i = 0; i < 10; i++) {
        await tester.sendArrowLeft();
      }

      expect(firstWidth(tester), 6); // 5 columns + separate
    });

    test('clamps at the first pane maximum', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          minFirst: 5,
          maxFirst: 15,
          minSecond: 4,
          maxSecond: 100,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendTab();
      for (var i = 0; i < 20; i++) {
        await tester.sendArrowRight();
      }

      expect(firstWidth(tester), 16); // 15 columns + separator
    });

    test('clamps at the second pane minimum', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          maxFirst: 100,
          minSecond: 50,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendTab();
      for (var i = 0; i < 20; i++) {
        await tester.sendArrowRight();
      }

      // available = 59; first is capped at 59 - 50 = 9.
      expect(firstWidth(tester), 10);
    });

    test('clamps at the second pane maximum', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          minFirst: 0,
          maxSecond: 40,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendTab();
      for (var i = 0; i < 20; i++) {
        await tester.sendArrowLeft();
      }

      // available = 59; first is floored at 59 - 40 = 19.
      expect(firstWidth(tester), 20);
    });

    test('vertical resize moves the separator down and up', () async {
      final tester = await pumpSplit(
        size: const nocterm.Size(10, 12),
        const SplitPane(
          axis: nocterm.Axis.vertical,
          initialSize: 4,
          minFirst: 2,
          maxFirst: 8,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendTab();
      for (var i = 0; i < 10; i++) {
        await tester.sendArrowDown();
      }
      var lines = tester.terminalState.getText().split('\n');
      expect(lines.indexWhere((line) => line.startsWith('═')), 8);

      for (var i = 0; i < 10; i++) {
        await tester.sendArrowUp();
      }
      lines = tester.terminalState.getText().split('\n');
      expect(lines.indexWhere((line) => line.startsWith('═')), 2);
    });
  });

  group('SplitPane focus (issue #13)', () {
    test('Tab cycles first -> separator -> second -> first', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      expect(firstLine(tester), contains('◀')); // first focused

      await tester.sendTab();
      expect(firstLine(tester), contains('║')); // separator focused

      await tester.sendTab();
      expect(firstLine(tester), contains('▶')); // second focused

      await tester.sendTab();
      expect(firstLine(tester), contains('◀')); // wraps to first
    });

    test('Shift+Tab transfers focus backwards', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendKeyEvent(keyEvent(nocterm.LogicalKey.tab, shift: true));
      expect(firstLine(tester), contains('▶')); // second, wrapping back

      await tester.sendKeyEvent(keyEvent(nocterm.LogicalKey.tab, shift: true));
      expect(firstLine(tester), contains('║')); // separator

      await tester.sendKeyEvent(keyEvent(nocterm.LogicalKey.tab, shift: true));
      expect(firstLine(tester), contains('◀')); // first
    });

    test('arrow keys do not resize while a pane is focused', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendArrowRight();
      expect(firstWidth(tester), 11);
    });

    test('an unfocused SplitPane ignores keys', () async {
      final tester = await pumpSplit(
        const SplitPane(
          focused: false,
          initialSize: 10,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendTab();
      expect(firstLine(tester), contains('◀'));
    });
  });

  group('SplitPane collapse (issue #13)', () {
    test('collapse hides the first pane and shows the summary', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          collapsedSummary: 'sessions (3)',
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      await tester.sendKeyEvent(
        keyEvent(nocterm.LogicalKey.fromCharacter('c')!, character: 'c'),
      );

      final text = tester.terminalState.getText();
      expect(text, contains('▸ sessions (3)'));
      expect(text, isNot(contains('S')));
      expect(text, contains('D'));
    });

    test('expand restores the previous width', () async {
      final tester = await pumpSplit(
        const SplitPane(
          initialSize: 10,
          first: nocterm.Text('S'),
          second: nocterm.Text('D'),
        ),
      );

      expect(firstWidth(tester), 11);

      final collapse = keyEvent(
        nocterm.LogicalKey.fromCharacter('c')!,
        character: 'c',
      );
      await tester.sendKeyEvent(collapse);
      expect(firstLine(tester), startsWith('▸'));

      await tester.sendKeyEvent(collapse);
      expect(firstWidth(tester), 11);
      expect(firstLine(tester), contains('◀'));
    });
  });
}
