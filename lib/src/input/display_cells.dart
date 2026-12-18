/// Display-cell coordinates for terminal mouse hit testing (issue #20).
///
/// A terminal is a grid of cells: most characters paint one cell, wide
/// characters (CJK, emoji) paint two, and combining marks paint none. A
/// [CellPosition] is the zero-based column/row a mouse event reports, and it
/// resolves which character of a painted line sits under it through
/// [DisplayCells].
library;

import 'package:meta/meta.dart';
import 'package:nocterm_plus/nocterm.dart' as nocterm;

import 'package:zuraffa_tui/src/text/display_width.dart';

/// Width arithmetic over terminal display cells.
///
/// Delegates to [displayWidth]'s unit walker
/// (`lib/src/text/display_width.dart`), the repo's Unicode-aware width
/// authority: ANSI escapes, ZWJ clusters, regional indicators and skin tones
/// are measured exactly as layout measures them, so hit testing cannot drift
/// from what is painted.
abstract final class DisplayCells {
  DisplayCells._();

  /// The number of cells [text] paints.
  static int width(String text) => displayWidth(text);

  /// The number of cells [rune] paints on its own.
  static int runeWidth(int rune) => displayWidth(String.fromCharCode(rune));

  /// The code-unit index of the character of [text] painted at [cell].
  ///
  /// Both halves of a wide character resolve to that character, and a cell
  /// past the painted end resolves to `text.length`.
  static int charIndexAt(String text, int cell) {
    if (cell <= 0) return 0;
    var painted = 0;
    var index = 0;
    for (final unit in displayUnits(text)) {
      if (unit.width > 0 && cell < painted + unit.width) return index;
      painted += unit.width;
      index += unit.text.length;
    }
    return text.length;
  }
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
