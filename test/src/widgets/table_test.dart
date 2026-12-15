import 'package:nocterm/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

void main() {
  group('Table (FR-004)', () {
    test('renders the header and every row', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        const Table(
          headers: ['name', 'age'],
          rows: [
            ['ada', '36'],
            ['bob', '41'],
          ],
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('name'));
      expect(text, contains('ada'));
      expect(text, contains('bob'));
    });

    test('clicking a data row reports its index', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      final clicked = <int>[];
      await tester.pumpComponent(
        Table(
          headers: const ['name', 'age'],
          rows: const [
            ['ada', '36'],
            ['bob', '41'],
          ],
          onRowClick: clicked.add,
        ),
      );
      await tester.pump();

      // Header is row 0; data rows are rows 1 and 2.
      await tester.tap(0, 2);

      expect(clicked, [1]);
    });

    test('double-clicking a data row reports it as an activation', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      final clicked = <int>[];
      final activated = <int>[];
      await tester.pumpComponent(
        Table(
          headers: const ['name', 'age'],
          rows: const [
            ['ada', '36'],
            ['bob', '41'],
          ],
          onRowClick: clicked.add,
          onRowDoubleClick: activated.add,
        ),
      );
      await tester.pump();

      await tester.tap(0, 1);
      await tester.tap(0, 1);

      expect(clicked, [0]);
      expect(activated, [0]);
    });

    test('a wide-character row still occupies exactly one cell row', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      final clicked = <int>[];
      await tester.pumpComponent(
        Table(
          headers: const ['name'],
          rows: const [
            ['日本語'],
            ['bob'],
          ],
          onRowClick: clicked.add,
        ),
      );
      await tester.pump();

      await tester.tap(0, 2);

      expect(clicked, [1]);
    });

    test('clicking the header row reports nothing', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      final clicked = <int>[];
      await tester.pumpComponent(
        Table(
          headers: const ['name'],
          rows: const [
            ['ada'],
          ],
          onRowClick: clicked.add,
        ),
      );
      await tester.pump();

      await tester.tap(0, 0);

      expect(clicked, isEmpty);
    });
  });
}
