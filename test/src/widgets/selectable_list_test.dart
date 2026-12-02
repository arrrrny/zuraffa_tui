import 'package:nocterm/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// Acceptance tests for the two layout primitives a vibe-style "sessions"
/// TUI is built from (issue #2 — "capability to build a vibe replica"):
///
///  * [SelectableList] — a keyboard-navigable list with a single highlighted
///    selection, the sessions-list building block.
///  * [SidebarDetail] — the master-detail split (sidebar + detail pane) the
///    sessions browser lays out.
///
/// Driven through nocterm's [nocterm.NoctermTester], the same harness the
/// rest of `test/src/widgets/` uses.
void main() {
  group('SelectableList (issue #2 — sessions list primitive)', () {
    test(
      'renders every item and marks the selected one with a pointer',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(30, 6),
        );
        addTearDown(tester.dispose);

        await tester.pumpComponent(
          const SelectableList(items: ['alpha', 'beta', 'gamma']),
        );
        await tester.pump();

        final text = tester.terminalState.getText();
        expect(text, contains('alpha'));
        expect(text, contains('beta'));
        expect(text, contains('gamma'));
        // The first item is selected by default, so it carries the pointer.
        expect(text, contains('> alpha'));
      },
    );

    test('arrow down moves the selection pointer to the next item', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SelectableList(items: ['alpha', 'beta', 'gamma']),
      );
      await tester.pump();

      await tester.sendArrowDown();
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('> beta'));
      // The pointer left alpha.
      expect(text, isNot(contains('> alpha')));
    });

    test('arrow up at the top clamps to the first item', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SelectableList(items: ['alpha', 'beta']),
      );
      await tester.pump();

      await tester.sendArrowUp();
      await tester.pump();

      expect(tester.terminalState.getText(), contains('> alpha'));
    });

    test('enter activates the selected item via onSelect', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      final activated = <String>[];
      await tester.pumpComponent(
        SelectableList(
          items: const ['alpha', 'beta', 'gamma'],
          onSelect: activated.add,
        ),
      );
      await tester.pump();

      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendEnter();
      await tester.pump();

      expect(activated, ['beta']);
    });

    test('honours an explicit initialIndex', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SelectableList(
          items: ['alpha', 'beta', 'gamma'],
          initialIndex: 2,
        ),
      );
      await tester.pump();

      expect(tester.terminalState.getText(), contains('> gamma'));
    });
  });

  group('SidebarDetail (issue #2 — master-detail layout)', () {
    test('renders the sidebar and the detail pane side by side', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(60, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SidebarDetail(
          sidebar: nocterm.Text('sessions-list'),
          detail: nocterm.Text('session-detail'),
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('sessions-list'));
      expect(text, contains('session-detail'));
    });

    test('composes a SelectableList sidebar with a detail pane', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(50, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SidebarDetail(
          sidebar: SelectableList(items: ['s-1', 's-2']),
          detail: nocterm.Text('detail-for-selection'),
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('> s-1'));
      expect(text, contains('s-2'));
      expect(text, contains('detail-for-selection'));
    });
  });
}
