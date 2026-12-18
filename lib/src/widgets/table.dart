import 'package:nocterm_plus/nocterm.dart' as nocterm;

import 'package:zuraffa_tui/src/widgets/mouse_target.dart';

import '../text/display_width.dart';

/// A fixed-header table widget for Zuraffa TUIs (FR-004, mouse support in
/// issue #20).
///
/// Built from Row + Column + Text (nocterm does not ship a Table widget).
/// Headers are always rendered first, then rows; columns are aligned by
/// padding each cell to the column's max-content width.
///
/// Widths are measured in terminal cells ([displayWidth]), not UTF-16 code
/// units, so a CJK or emoji title keeps every column aligned, and cells are
/// clipped with [fit] so a wide character is never split (issue #22).
///
/// When [onRowClick] or [onRowDoubleClick] is given, each data row is a hit
/// region reporting its zero-based index; the header row is not clickable.
/// Selection state stays with the caller (the widget is stateless): keep a
/// selected index and set it from [onRowClick], activate it from
/// [onRowDoubleClick].
class Table extends nocterm.StatelessComponent {
  const Table({
    super.key,
    required this.headers,
    required this.rows,
    this.columnWidths,
    this.onRowClick,
    this.onRowDoubleClick,
  });

  /// The header labels for each column.
  final List<String> headers;

  /// The rows, where each inner list has one cell per column.
  final List<List<String>> rows;

  /// Optional explicit column widths. When `null`, columns auto-size to the
  /// max-content width across headers + cells in that column.
  final List<int>? columnWidths;

  /// Called with the zero-based data row index when a row is clicked.
  final void Function(int row)? onRowClick;

  /// Called with the zero-based data row index when a row is double-clicked
  /// within the double-click window.
  final void Function(int row)? onRowDoubleClick;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final widths =
        columnWidths ??
        List<int>.generate(headers.length, (i) {
          var max = displayWidth(headers[i]);
          for (final row in rows) {
            if (i < row.length) {
              final width = displayWidth(row[i]);
              if (width > max) max = width;
            }
          }
          return max;
        });

    final headerCells = <nocterm.Component>[];
    for (var i = 0; i < headers.length; i++) {
      headerCells.add(_paddedCell(headers[i], widths[i], bold: true));
    }

    final rowComponents = <nocterm.Component>[];
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      final cells = <nocterm.Component>[];
      for (var i = 0; i < headers.length; i++) {
        final cell = i < row.length ? row[i] : '';
        cells.add(_paddedCell(cell, widths[i]));
      }
      nocterm.Component rowComponent = nocterm.Row(children: cells);
      if (onRowClick != null || onRowDoubleClick != null) {
        final index = r;
        rowComponent = MouseTarget(
          onClick: onRowClick == null ? null : (_) => onRowClick!(index),
          onDoubleClick: onRowDoubleClick == null
              ? null
              : (_) => onRowDoubleClick!(index),
          child: rowComponent,
        );
      }
      rowComponents.add(rowComponent);
    }

    return nocterm.Column(
      children: [
        nocterm.Row(children: headerCells),
        ...rowComponents,
      ],
    );
  }

  nocterm.Component _paddedCell(String text, int width, {bool bold = false}) {
    // fit() pads to the cell width and clips without splitting a wide char.
    final padded = fit(text, width);
    return nocterm.Text(padded);
  }
}
