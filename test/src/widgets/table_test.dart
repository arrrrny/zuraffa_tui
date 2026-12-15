import 'package:nocterm/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/text/display_width.dart';
import 'package:zuraffa_tui/src/widgets/table.dart';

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
