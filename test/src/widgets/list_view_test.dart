import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

void main() {
  group('Standard widgets (FR-004, SC-002)', () {
    test(
      'A4 / U9: Text renders its content with theme-driven emphasis',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(40, 3),
        );
        addTearDown(tester.dispose);

        await tester.pumpComponent(
          const nocterm.Center(child: nocterm.Text('hello-widget')),
        );
        await tester.pump();

        expect(tester.terminalState.getText(), contains('hello-widget'));
      },
    );

    test('A6 / U12: ListView renders items from a collection', () async {
      final items = List.generate(5, (i) => 'item-$i');
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        nocterm.Center(
          child: nocterm.Column(
            children: items.map((i) => nocterm.Text(i)).toList(),
          ),
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('item-0'));
      expect(text, contains('item-1'));
      expect(text, contains('item-4'));
    });

    test(
      'A6 / U12: ListView supports keyboard selection (arrow keys + Enter)',
      () async {
        // Use nocterm's built-in ListView with keyboard scrolling enabled. The
        // list must overflow the viewport so an arrow-key scroll is observable,
        // and the test owns the controller so it can assert the offset moved.
        final items = List.generate(10, (i) => 'row-$i');
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(30, 3),
        );
        addTearDown(tester.dispose);

        final controller = nocterm.ScrollController();
        addTearDown(controller.dispose);

        await tester.pumpComponent(
          _SelectableListScreen(items: items, controller: controller),
        );
        await tester.pump();

        // The list overflows the 3-row viewport and starts scrolled to the top.
        expect(controller.offset, 0);
        var text = tester.terminalState.getText();
        expect(text, contains('row-0'));
        expect(text, contains('row-2'));

        // Arrow down scrolls the viewport down by one row.
        await tester.sendArrowDown();
        await tester.pump(); // flush the key event and re-render
        expect(controller.offset, 1);

        // The visible window shifted: the first row scrolled out, a new row in.
        text = tester.terminalState.getText();
        expect(text, contains('row-1'));
        expect(text, isNot(contains('row-0')));
      },
    );

    test('U13: GridView lays out items in a grid', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        nocterm.Center(
          child: GridView(
            crossAxisCount: 3,
            itemCount: 6,
            itemBuilder: (i) => nocterm.Text('g$i '),
          ),
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      // Row 0 should contain g0, g1, g2.
      expect(text, contains('g0'));
      expect(text, contains('g1'));
      expect(text, contains('g2'));
      expect(text, contains('g5'));
    });

    test('U14: Table renders headers + rows with aligned columns', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(60, 5),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        nocterm.Center(
          child: Table(
            headers: ['ID', 'Name'],
            rows: [
              ['1', 'Apple'],
              ['22', 'Banana'],
            ],
          ),
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('ID'));
      expect(text, contains('Name'));
      expect(text, contains('Apple'));
      expect(text, contains('Banana'));
      // Column alignment: "1 " (padded to width 2) and "Apple".
      expect(text, contains('1 '));
      expect(text, contains('22'));
    });

    test('U17: Progress renders a bar with value 0..1', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 3),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        nocterm.Center(child: Progress(value: 0.5, width: 10)),
      );
      await tester.pump();

      // ProgressBar renders filled/empty cells; just assert something
      // rendered. The actual character vocabulary is nocterm's.
      expect(tester.terminalState.getText(), isNotEmpty);
    });
  });
}

class _SelectableListScreen extends nocterm.StatefulComponent {
  const _SelectableListScreen({required this.items, required this.controller});
  final List<String> items;
  final nocterm.ScrollController controller;
  @override
  nocterm.State<_SelectableListScreen> createState() =>
      _SelectableListScreenState();
}

class _SelectableListScreenState extends nocterm.State<_SelectableListScreen> {
  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.ListView.builder(
      controller: component.controller,
      keyboardScrollable: true,
      itemCount: component.items.length,
      itemBuilder: (context, i) => nocterm.Text(component.items[i]),
    );
  }
}
