import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/text/display_width.dart';
import 'package:zuraffa_tui/src/widgets/table.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

Future<List<String>> _render(nocterm.NoctermTester tester, Table table) async {
  await tester.pumpComponent(nocterm.Center(child: table));
  await tester.pump();
  return tester.terminalState
      .getText()
      .split('\n')
      .where((line) => line.trim().isNotEmpty)
      .toList();
}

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

  group('Table display-width layout (issue #22)', () {
    test('a CJK title aligns its column by display width', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 6),
      );
      addTearDown(tester.dispose);

      final lines = await _render(
        tester,
        const Table(
          headers: ['id', 'title'],
          rows: [
            ['1', '界界'],
            ['2', 'ab'],
          ],
        ),
      );

      // Every row's second column starts at the same cell.
      expect(lines[0].indexOf('title'), 2);
      expect(lines[1].indexOf('界界'), 2);
      expect(lines[2].indexOf('ab'), 2);
    });

    test('an emoji title aligns its column by display width', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 6),
      );
      addTearDown(tester.dispose);

      final lines = await _render(
        tester,
        const Table(
          headers: ['id', 'mood'],
          rows: [
            ['1', '👍👍'],
            ['2', 'ok'],
          ],
        ),
      );

      expect(lines[0].indexOf('mood'), 2);
      expect(lines[1].indexOf('👍👍'), 2);
      expect(lines[2].indexOf('ok'), 2);
    });

    test(
      'a wide glyph as the widest cell keeps a non-final column aligned',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(20, 4),
        );
        addTearDown(tester.dispose);

        final lines = await _render(
          tester,
          const Table(
            headers: ['t', 'x'],
            rows: [
              ['界', 'y'],
            ],
          ),
        );

        // Column 0 is two cells wide (界), so column 1 starts at cell 2 on
        // every row. Measuring code units would start 'y' at cell 3.
        int columnOf(String line, String marker) =>
            displayWidth(line.substring(0, line.indexOf(marker)));
        expect(columnOf(lines[0], 'x'), 2);
        expect(columnOf(lines[1], 'y'), 2);
      },
    );

    test(
      'explicit column widths clip without emitting half a wide char',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(20, 4),
        );
        addTearDown(tester.dispose);

        final lines = await _render(
          tester,
          const Table(
            headers: ['x'],
            rows: [
              ['界'],
            ],
            columnWidths: [1],
          ),
        );

        // 界 cannot fit in one cell: the cell renders a blank, never a
        // broken surrogate half.
        expect(lines.every((line) => !line.contains('界')), isTrue);
        expect(lines.first.startsWith('x'), isTrue);
      },
    );
  });
}
