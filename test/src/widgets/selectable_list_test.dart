import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/text/display_width.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// A minimal mutable [nocterm.ValueListenable] so a test can rebuild a child
/// component *in place* (the way a real parent does) rather than remounting it.
/// `pumpComponent` always mounts a fresh root, so it can never exercise
/// `didUpdateComponent` — the items-shrink regression needs this.
class _MutableListenable<T> extends nocterm.ValueListenable<T> {
  _MutableListenable(this._value);

  T _value;
  final List<void Function()> _listeners = [];

  @override
  T get value => _value;

  void set(T value) {
    _value = value;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  @override
  void addListener(void Function() listener) => _listeners.add(listener);

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);
}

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

    test('arrow down at the bottom clamps to the last item', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SelectableList(items: ['alpha', 'beta']),
      );
      await tester.pump();

      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendArrowDown();
      await tester.pump();

      expect(tester.terminalState.getText(), contains('> beta'));
    });

    test('shrinking items in place re-clamps the selection (no RangeError)', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      // Drive the items list from a listenable so the parent rebuilds the SAME
      // SelectableList element in place — `pumpComponent` would remount and
      // miss `didUpdateComponent` entirely.
      final items = _MutableListenable<List<String>>(const [
        'alpha',
        'beta',
        'gamma',
      ]);
      final activated = <String>[];
      await tester.pumpComponent(
        nocterm.ValueListenableBuilder<List<String>>(
          valueListenable: items,
          builder: (context, value, child) =>
              SelectableList(items: value, onSelect: activated.add),
        ),
      );
      await tester.pump();

      // Move the selection to the last item (index 2).
      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendArrowDown();
      await tester.pump();
      expect(tester.terminalState.getText(), contains('> gamma'));

      // Shrink 3 -> 1 in place: index 2 is now past the end.
      items.set(const ['alpha']);
      await tester.pump();

      // Enter must not throw a RangeError; it activates the clamped item.
      await tester.sendEnter();
      await tester.pump();

      expect(activated, ['alpha']);
    });

    test('renders an empty items list without crashing', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(const SelectableList(items: []));
      await tester.pump();

      // Arrow keys and Enter are no-ops on an empty list — no throw.
      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendEnter();
      await tester.pump();

      expect(tester.terminalState.getText(), isNot(contains('>')));
    });

    test('pads unselected rows to a custom pointer width', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SelectableList(items: ['alpha', 'beta'], pointer: '>> '),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      // Selected row carries the 3-wide pointer; the unselected row is padded
      // with 3 spaces so both labels start in the same column.
      expect(text, contains('>> alpha'));
      expect(text, contains('   beta'));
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

    test(
      'aligns unselected rows by display width for a wide pointer',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(30, 6),
        );
        addTearDown(tester.dispose);

        // 界 is one code unit but two terminal cells: the unselected row must
        // be indented by two spaces, not one (issue #22).
        await tester.pumpComponent(
          const SelectableList(items: ['alpha', 'beta'], pointer: '界'),
        );
        await tester.pump();

        final lines = tester.terminalState
            .getText()
            .split('\n')
            .where((line) => line.trim().isNotEmpty)
            .toList();
        // The row is centered by nocterm, so compare the *cell* column each
        // label starts at: the unselected row is indented by the pointer's
        // display width (two cells), not its code-unit length.
        final beforeAlpha = lines[0].substring(0, lines[0].indexOf('alpha'));
        final beforeBeta = lines[1].substring(0, lines[1].indexOf('beta'));
        expect(displayWidth(beforeBeta), displayWidth(beforeAlpha));
      },
    );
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

  group('SelectableList mouse support (issue #20)', () {
    test('clicking a row selects it', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const SelectableList(items: ['alpha', 'beta', 'gamma']),
      );
      await tester.pump();

      // Tap the gamma row where it is painted: the list centers its rows.
      final lines = tester.terminalState.getText().split('\n');
      final gammaRow = lines.indexWhere((line) => line.contains('gamma'));
      await tester.tap(lines[gammaRow].indexOf('gamma'), gammaRow);

      final text = tester.terminalState.getText();
      expect(text, contains('> gamma'));
      expect(text, isNot(contains('> alpha')));
    });

    test('double-clicking a row activates it via onSelect', () async {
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

      final lines = tester.terminalState.getText().split('\n');
      final betaRow = lines.indexWhere((line) => line.contains('beta'));
      final betaColumn = lines[betaRow].indexOf('beta');
      await tester.tap(betaColumn, betaRow);
      await tester.tap(betaColumn, betaRow);

      expect(activated, ['beta']);
    });

    test('a wide-character row still occupies exactly one cell row', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(const SelectableList(items: ['日本語', 'beta']));
      await tester.pump();

      // 日本語 paints six cells but one row: the click on the beta row selects
      // beta.
      final lines = tester.terminalState.getText().split('\n');
      final betaRow = lines.indexWhere((line) => line.contains('beta'));
      await tester.tap(lines[betaRow].indexOf('beta'), betaRow);

      expect(tester.terminalState.getText(), contains('> beta'));
    });
  });
}
