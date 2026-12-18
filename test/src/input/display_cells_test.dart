import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/input/display_cells.dart';
import 'package:zuraffa_tui/src/text/display_width.dart';

void main() {
  group('DisplayCells.width', () {
    test('counts one cell per ASCII character', () {
      expect(DisplayCells.width(''), 0);
      expect(DisplayCells.width('abc'), 3);
    });

    test('counts a wide CJK character as two cells', () {
      expect(DisplayCells.width('日本語'), 6);
      expect(DisplayCells.width('a日b'), 4);
    });

    test('counts an astral emoji as two cells', () {
      expect(DisplayCells.width('🙂'), 2);
    });

    test('counts a combining mark as zero cells', () {
      expect(DisplayCells.width('e\u0301'), 1);
    });
  });

  group('DisplayCells derives from displayWidth', () {
    test('coloured text measures and indexes like layout does', () {
      const text = '\x1B[31mhi\x1B[0m';

      expect(DisplayCells.width(text), displayWidth(text));
      expect(DisplayCells.width(text), 2);
      expect(DisplayCells.charIndexAt(text, 1), 6); // the 'i'
    });

    test('a ZWJ emoji family measures like layout does', () {
      const text = '👨\u200d👩\u200d👧';

      expect(DisplayCells.width(text), displayWidth(text));
      expect(DisplayCells.width(text), 2);
    });
  });

  group('DisplayCells.charIndexAt', () {
    // 日 0-1, 本 2-3, 語 4-5, a 6, b 7, c 8
    const text = '日本語abc';

    test('maps a cell to the character painted there', () {
      expect(DisplayCells.charIndexAt(text, 0), 0);
      expect(DisplayCells.charIndexAt(text, 2), 1);
      expect(DisplayCells.charIndexAt(text, 6), 3);
    });

    test('maps the trailing half of a wide character to that character', () {
      expect(DisplayCells.charIndexAt(text, 3), 1);
      expect(DisplayCells.charIndexAt(text, 5), 2);
    });

    test('maps a cell past the end to the text length', () {
      expect(DisplayCells.charIndexAt(text, 9), text.length);
      expect(DisplayCells.charIndexAt('', 4), 0);
    });
  });

  group('CellPosition', () {
    test('is the zero-based display cell of a mouse event', () {
      final event = nocterm.MouseEvent(
        button: nocterm.MouseButton.left,
        x: 3,
        y: 7,
        pressed: true,
      );

      expect(CellPosition.fromEvent(event), const CellPosition(3, 7));
    });

    test('translates a terminal position into widget-local cells', () {
      expect(
        const CellPosition(10, 5).translated(4, 2),
        const CellPosition(6, 3),
      );
    });

    test('resolves the character under the cell in a line', () {
      // 日 is two cells wide, so cell 3 still lands on 本.
      expect(const CellPosition(3, 0).charIndexIn('日本語'), 1);
    });

    test('has value equality', () {
      expect(const CellPosition(1, 2), const CellPosition(1, 2));
      expect(
        const CellPosition(1, 2).hashCode,
        const CellPosition(1, 2).hashCode,
      );
      expect(const CellPosition(1, 2), isNot(const CellPosition(2, 1)));
    });
  });
}
