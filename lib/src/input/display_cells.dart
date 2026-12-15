/// Display-cell coordinates for terminal mouse hit testing (issue #20).
///
/// A terminal is a grid of cells: most characters paint one cell, wide
/// characters (CJK, emoji) paint two, and combining marks paint none. A
/// [CellPosition] is the zero-based column/row a mouse event reports, and it
/// resolves which character of a painted line sits under it through
/// [DisplayCells].
library;

import 'package:meta/meta.dart';
import 'package:nocterm/nocterm.dart' as nocterm;

/// Width arithmetic over terminal display cells.
abstract final class DisplayCells {
  DisplayCells._();

  /// The number of cells [text] paints.
  static int width(String text) {
    var total = 0;
    for (final rune in text.runes) {
      total += runeWidth(rune);
    }
    return total;
  }

  /// The number of cells [rune] paints.
  ///
  /// * `2` for wide characters (CJK, emoji),
  /// * `0` for combining marks, zero-width joiners and variation selectors,
  /// * `1` for everything else.
  ///
  /// This is a compact approximation of East Asian Width: grapheme clusters
  /// built from several runes (a ZWJ emoji family) count each wide rune, so a
  /// joined sequence can over-report. It never splits a surrogate pair.
  static int runeWidth(int rune) {
    if (rune < 0x20 || (rune >= 0x7F && rune < 0xA0)) return 0;
    if (_isZeroWidth(rune)) return 0;
    if (_isWide(rune)) return 2;
    return 1;
  }

  /// The code-unit index of the character of [text] painted at [cell].
  ///
  /// Both halves of a wide character resolve to that character, and a cell
  /// past the painted end resolves to `text.length`.
  static int charIndexAt(String text, int cell) {
    if (cell <= 0) return 0;
    var painted = 0;
    var index = 0;
    for (final rune in text.runes) {
      final width = runeWidth(rune);
      if (width > 0 && cell < painted + width) return index;
      painted += width;
      index += rune > 0xFFFF ? 2 : 1;
    }
    return text.length;
  }

  static bool _isZeroWidth(int rune) =>
      (rune >= 0x0300 && rune <= 0x036F) ||
      (rune >= 0x0483 && rune <= 0x0489) ||
      (rune >= 0x1AB0 && rune <= 0x1AFF) ||
      (rune >= 0x1DC0 && rune <= 0x1DFF) ||
      (rune >= 0x200B && rune <= 0x200F) ||
      (rune >= 0x2060 && rune <= 0x2064) ||
      (rune >= 0x20D0 && rune <= 0x20FF) ||
      (rune >= 0xFE00 && rune <= 0xFE0F) ||
      (rune >= 0xFE20 && rune <= 0xFE2F) ||
      rune == 0xFEFF;

  static bool _isWide(int rune) =>
      (rune >= 0x1100 && rune <= 0x115F) ||
      rune == 0x2329 ||
      rune == 0x232A ||
      (rune >= 0x2E80 && rune <= 0x303E) ||
      (rune >= 0x3041 && rune <= 0x33FF) ||
      (rune >= 0x3400 && rune <= 0x4DBF) ||
      (rune >= 0x4E00 && rune <= 0x9FFF) ||
      (rune >= 0xA000 && rune <= 0xA4CF) ||
      (rune >= 0xA960 && rune <= 0xA97F) ||
      (rune >= 0xAC00 && rune <= 0xD7A3) ||
      (rune >= 0xF900 && rune <= 0xFAFF) ||
      (rune >= 0xFE10 && rune <= 0xFE19) ||
      (rune >= 0xFE30 && rune <= 0xFE6F) ||
      (rune >= 0xFF00 && rune <= 0xFF60) ||
      (rune >= 0xFFE0 && rune <= 0xFFE6) ||
      (rune >= 0x1F300 && rune <= 0x1F64F) ||
      (rune >= 0x1F900 && rune <= 0x1F9FF) ||
      (rune >= 0x1FA70 && rune <= 0x1FAFF) ||
      (rune >= 0x20000 && rune <= 0x3FFFD);
}

/// A zero-based display-cell position reported by a terminal mouse event.
@immutable
class CellPosition {
  const CellPosition(this.column, this.row);

  /// The position a nocterm [nocterm.MouseEvent] reports.
  factory CellPosition.fromEvent(nocterm.MouseEvent event) =>
      CellPosition(event.x, event.y);

  /// The cell column (0-based, counted in display cells).
  final int column;

  /// The cell row (0-based).
  final int row;

  /// This position shifted by a widget origin, giving widget-local cells.
  CellPosition translated(int columns, int rows) =>
      CellPosition(column - columns, row - rows);

  /// The code-unit index of the character in [line] painted at [column].
  int charIndexIn(String line) => DisplayCells.charIndexAt(line, column);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CellPosition && other.column == column && other.row == row;

  @override
  int get hashCode => Object.hash(column, row);

  @override
  String toString() => 'CellPosition($column, $row)';
}
