import 'dart:math' as math;

import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../text/display_width.dart';
import 'mouse_target.dart';

/// The styled text a [DataTableColumn.cell] builder returns for one row.
///
/// The table owns the column width: it pads or clips [text] to the column's
/// display width (never splitting a wide character) and paints it with
/// [style].
class DataTableCell {
  const DataTableCell(this.text, {this.style});

  /// The cell text, measured in terminal cells.
  final String text;

  /// The style painted over the cell (color, bold, dim, reverse, …).
  final nocterm.TextStyle? style;
}

/// One column of a [DataTable].
///
/// A column is sized either by a fixed [width] in terminal cells or by
/// [flex], a share of the width the fixed columns leave over (exactly one of
/// the two; with neither, the column flexes with weight 1).
class DataTableColumn<T> {
  const DataTableColumn({
    required this.label,
    this.width,
    this.flex,
    required this.cell,
    this.comparator,
  }) : assert(width == null || flex == null, 'Set width or flex, not both'),
       assert(width == null || width >= 0, 'width must be >= 0'),
       assert(flex == null || flex > 0, 'flex must be > 0');

  /// The header label.
  final String label;

  /// Fixed column width in terminal cells.
  final int? width;

  /// Share of the remaining width when [width] is null.
  final int? flex;

  /// Builds the styled text for [row].
  final DataTableCell Function(T row) cell;

  /// Orders rows when this column is activated; a column without one is not
  /// sortable.
  final Comparator<T>? comparator;
}

/// An interactive, sortable table with a sticky header for Zuraffa TUIs.
///
/// [DataTable] is the operator-console counterpart of [Table]: typed rows,
/// per-cell styling, keyboard selection and lazy vertical rendering.
///
/// Layout:
/// * the header stays pinned while the body scrolls;
/// * the whole table scrolls horizontally when the columns are wider than
///   the viewport (arrow left/right, `h`/`l`, or the wheel);
/// * the body renders through a lazy [nocterm.ListView], so a 10k-row list
///   builds only the visible window.
///
/// Interaction (when [focused]):
/// * arrow up/down or `k`/`j` move the selection, clamped at both ends;
/// * Enter activates the selected row through [onActivate];
/// * clicking a row selects it;
/// * clicking a header (or pressing `s`) sorts by that column: the first
///   activation is ascending, the next descending, and the header shows the
///   direction with `↑` / `↓`.
///
/// Selection follows the row, not its position: sorting reorders the view
/// while the same row stays selected. Rows are matched by [rowKey] when given,
/// otherwise by their own equality.
///
/// [loading] and an empty [rows] replace the body with [loadingState] /
/// [emptyState] respectively; the header stays visible.
class DataTable<T> extends nocterm.StatefulComponent {
  const DataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.selectedIndex = 0,
    this.onSelect,
    this.onActivate,
    this.rowKey,
    this.focused = true,
    this.loading = false,
    this.emptyState,
    this.loadingState,
    this.viewportHeight,
  }) : assert(selectedIndex >= 0, 'selectedIndex must be >= 0');

  /// The columns, left to right.
  final List<DataTableColumn<T>> columns;

  /// The rows, in source order. Sorting reorders the view, never this list.
  final List<T> rows;

  /// The initially selected row index (source order). Changing it re-seeds
  /// the selection.
  final int selectedIndex;

  /// Called with the selected row's source index when the selection moves.
  final void Function(int index)? onSelect;

  /// Called with the selected row on Enter.
  final void Function(T row)? onActivate;

  /// Identity used to keep a row selected across re-sorts and row updates.
  /// Defaults to the row's own equality.
  final Object? Function(T row)? rowKey;

  /// Whether the table owns the keyboard.
  final bool focused;

  /// Whether rows are still loading. Replaces the body with
  /// [loadingState].
  final bool loading;

  /// Shown instead of the body when [rows] is empty.
  final nocterm.Component? emptyState;

  /// Shown instead of the body while [loading].
  final nocterm.Component? loadingState;

  /// Body height when the table is laid out with unbounded height. Under
  /// bounded constraints the body fills whatever the parent leaves below the
  /// header.
  final int? viewportHeight;

  @override
  nocterm.State<DataTable<T>> createState() => _DataTableState<T>();
}

class _DataTableState<T> extends nocterm.State<DataTable<T>> {
  static const double _horizontalStep = 4;

  /// The flex budget for the columns when the parent gives no width bound.
  static const int _unboundedFlexWidth = 80;

  late final nocterm.ScrollController _horizontal;
  late final nocterm.ScrollController _vertical;

  T? _selectedRow;
  int? _sortColumn;
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    _horizontal = nocterm.ScrollController();
    _vertical = nocterm.ScrollController();
    _selectedRow = _rowAt(component.selectedIndex);
  }

  @override
  void didUpdateComponent(DataTable<T> oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (component.selectedIndex != oldComponent.selectedIndex ||
        !_selectionStillPresent()) {
      _selectedRow = _rowAt(component.selectedIndex);
    }
    if (_sortColumn != null && _sortColumn! >= component.columns.length) {
      _sortColumn = null;
    }
    if (_sortColumn != null &&
        component.columns[_sortColumn!].comparator == null) {
      _sortColumn = null;
    }
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Selection
  // ---------------------------------------------------------------------------

  T? _rowAt(int index) {
    final rows = component.rows;
    if (rows.isEmpty) return null;
    return rows[index.clamp(0, rows.length - 1)];
  }

  Object? _keyOf(T row) => component.rowKey?.call(row) ?? row;

  bool _selectionStillPresent() {
    final selected = _selectedRow;
    if (selected == null) return component.rows.isEmpty;
    final key = _keyOf(selected);
    return component.rows.any((row) => _keyOf(row) == key);
  }

  /// The source index of [row], or -1 when it left the list.
  int _sourceIndex(T row) {
    final key = _keyOf(row);
    final rows = component.rows;
    for (var i = 0; i < rows.length; i++) {
      if (_keyOf(rows[i]) == key) return i;
    }
    return -1;
  }

  /// Source indexes in display order (sorted when a sort is active).
  ///
  /// The sort is stable: equal rows keep their source order.
  List<int> _sortedIndexes() {
    final indexes = List<int>.generate(component.rows.length, (i) => i);
    final column = _sortColumn;
    if (column == null || column >= component.columns.length) return indexes;
    final comparator = component.columns[column].comparator;
    if (comparator == null) return indexes;
    final rows = component.rows;
    indexes.sort((a, b) {
      final result = comparator(rows[a], rows[b]);
      final directed = _sortAscending ? result : -result;
      return directed != 0 ? directed : a.compareTo(b);
    });
    return indexes;
  }

  /// The view position of the selected row, or -1 when it is not in [order].
  int _viewIndex(List<int> order) {
    final selected = _selectedRow;
    if (selected == null) return 0;
    final view = order.indexOf(_sourceIndex(selected));
    return view < 0 ? -1 : view;
  }

  void _selectSource(int source) {
    if (source < 0 || source >= component.rows.length) return;
    final row = component.rows[source];
    setState(() => _selectedRow = row);
    component.onSelect?.call(source);
    _revealSelection();
  }

  void _moveSelection(int delta) {
    final order = _sortedIndexes();
    if (order.isEmpty) return;
    final current = _viewIndex(order);
    final next = (current + delta).clamp(0, order.length - 1);
    if (next == current) return;
    _selectSource(order[next]);
  }

  void _revealSelection() {
    final index = _viewIndex(_sortedIndexes());
    if (index < 0) return;
    _vertical.ensureVisible(itemOffset: index.toDouble(), itemExtent: 1);
  }

  void _activateSelection() {
    final selected = _selectedRow;
    if (selected == null) return;
    // Resolve by identity: the selected instance can be stale after the parent
    // rebuilds rows with equal-keyed instances.
    final source = _sourceIndex(selected);
    if (source >= 0) component.onActivate?.call(component.rows[source]);
  }

  // ---------------------------------------------------------------------------
  // Sorting
  // ---------------------------------------------------------------------------

  void _toggleSort(int column) {
    if (column < 0 || column >= component.columns.length) return;
    if (component.columns[column].comparator == null) return;
    setState(() {
      if (_sortColumn == column) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumn = column;
        _sortAscending = true;
      }
    });
    // A re-sort can move the selected row out of the viewport.
    _revealSelection();
  }

  int? _firstSortableColumn() {
    for (var i = 0; i < component.columns.length; i++) {
      if (component.columns[i].comparator != null) return i;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Keyboard
  // ---------------------------------------------------------------------------

  bool _isKey(
    nocterm.KeyboardEvent event,
    nocterm.LogicalKey logical,
    String? character,
  ) {
    if (event.logicalKey == logical) return true;
    final typed = event.character;
    return character != null && typed == character;
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    if (!component.focused) return false;

    if (_isKey(event, nocterm.LogicalKey.arrowDown, 'j')) {
      _moveSelection(1);
      return true;
    }
    if (_isKey(event, nocterm.LogicalKey.arrowUp, 'k')) {
      _moveSelection(-1);
      return true;
    }
    if (_isKey(event, nocterm.LogicalKey.enter, null)) {
      _activateSelection();
      return true;
    }
    if (_isKey(event, nocterm.LogicalKey.arrowLeft, 'h')) {
      _horizontal.scrollUp(_horizontalStep);
      return true;
    }
    if (_isKey(event, nocterm.LogicalKey.arrowRight, 'l')) {
      _horizontal.scrollDown(_horizontalStep);
      return true;
    }
    if (_isKey(event, nocterm.LogicalKey.home, null)) {
      _horizontal.scrollToStart();
      return true;
    }
    if (_isKey(event, nocterm.LogicalKey.end, null)) {
      _horizontal.scrollToEnd();
      return true;
    }
    if (_isKey(event, nocterm.LogicalKey.fromCharacter('s')!, 's')) {
      _toggleSort(_sortColumn ?? _firstSortableColumn() ?? -1);
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // Layout
  // ---------------------------------------------------------------------------

  /// Resolves every column to a width in cells.
  ///
  /// Fixed columns keep their [DataTableColumn.width]; flex columns split
  /// what is left in proportion to their weight (the remainder goes to the
  /// last flex column so the row fills the viewport exactly).
  List<int> _resolveWidths(nocterm.BoxConstraints constraints) {
    final columns = component.columns;

    var fixedTotal = 0;
    var flexTotal = 0;
    for (final column in columns) {
      if (column.width != null) {
        fixedTotal += column.width!;
      } else {
        flexTotal += column.flex ?? 1;
      }
    }

    // An unbounded parent (a Row, a horizontal scroll view) reports no width:
    // give the flex columns a budget instead of collapsing them to 0 cells.
    final available = constraints.hasBoundedWidth
        ? constraints.maxWidth.floor()
        : fixedTotal + _unboundedFlexWidth;

    final remaining = math.max(0, available - fixedTotal);
    final widths = <int>[];
    var flexUsed = 0;
    int? lastFlex;
    for (final column in columns) {
      if (column.width != null) {
        widths.add(column.width!);
      } else {
        final flex = column.flex ?? 1;
        final share = flexTotal == 0 ? 0 : remaining * flex ~/ flexTotal;
        widths.add(share);
        flexUsed += share;
        lastFlex = widths.length - 1;
      }
    }
    if (lastFlex != null && flexTotal > 0) {
      widths[lastFlex] += remaining - flexUsed;
    }
    return widths;
  }

  // ---------------------------------------------------------------------------
  // Rendering
  // ---------------------------------------------------------------------------

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Focusable(
      focused: component.focused,
      onKeyEvent: _onKey,
      child: nocterm.LayoutBuilder(
        builder: (context, constraints) {
          final widths = _resolveWidths(constraints);
          final contentWidth = widths.fold<int>(0, (sum, w) => sum + w);
          final viewportWidth = constraints.hasBoundedWidth
              ? constraints.maxWidth.floor()
              : contentWidth;
          final bodyHeight = constraints.hasBoundedHeight
              ? math.max(0, constraints.maxHeight.floor() - 1)
              : (component.viewportHeight ?? 10);

          return nocterm.SizedBox(
            width: viewportWidth.toDouble(),
            child: nocterm.Column(
              crossAxisAlignment: nocterm.CrossAxisAlignment.start,
              children: [
                _buildHeader(widths),
                nocterm.SizedBox(
                  height: bodyHeight.toDouble(),
                  child: _buildBody(widths),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// One horizontally scrollable strip.
  ///
  /// Every strip (header and each visible row) shares [_horizontal], so they
  /// move together. A horizontal strip per row is what makes the scroll
  /// actually paint: nocterm's ListView paints its children relative to its
  /// own clip origin and drops a parent's horizontal translation.
  nocterm.Component _horizontalScroll(nocterm.Component child) {
    return nocterm.SingleChildScrollView(
      scrollDirection: nocterm.Axis.horizontal,
      controller: _horizontal,
      child: child,
    );
  }

  nocterm.Component _buildHeader(List<int> widths) {
    final cells = <nocterm.Component>[];
    for (var i = 0; i < component.columns.length; i++) {
      final column = component.columns[i];
      final sorted = _sortColumn == i;
      final indicator = sorted ? (_sortAscending ? ' ↑' : ' ↓') : '';
      // Reserve the indicator's cells so a narrow column never clips it.
      final label =
          fit(column.label, math.max(0, widths[i] - indicator.length)) +
          indicator;
      cells.add(
        MouseTarget(
          onClick: column.comparator == null ? null : (_) => _toggleSort(i),
          child: nocterm.Text(
            label,
            style: const nocterm.TextStyle(fontWeight: nocterm.FontWeight.bold),
          ),
        ),
      );
    }
    return _horizontalScroll(nocterm.Row(children: cells));
  }

  nocterm.Component _buildBody(List<int> widths) {
    if (component.loading) {
      return _stateLine(
        component.loadingState ?? const nocterm.Text('Loading…'),
      );
    }
    if (component.rows.isEmpty) {
      return _stateLine(component.emptyState ?? const nocterm.Text('No rows'));
    }
    final order = _sortedIndexes();
    return nocterm.ListView.builder(
      lazy: true,
      itemExtent: 1,
      controller: _vertical,
      itemCount: order.length,
      itemBuilder: (context, index) => _buildRow(order[index], widths),
    );
  }

  nocterm.Component _stateLine(nocterm.Component child) {
    return nocterm.Padding(
      padding: const nocterm.EdgeInsets.all(1),
      child: nocterm.Align(
        alignment: nocterm.Alignment.centerLeft,
        child: child,
      ),
    );
  }

  nocterm.Component _buildRow(int source, List<int> widths) {
    final row = component.rows[source];
    final selected = _isSelected(row);
    final cells = <nocterm.Component>[];
    for (var i = 0; i < component.columns.length; i++) {
      final value = component.columns[i].cell(row);
      var style = value.style;
      if (selected) {
        style = (style ?? const nocterm.TextStyle()).merge(
          const nocterm.TextStyle(reverse: true),
        );
      }
      cells.add(nocterm.Text(fit(value.text, widths[i]), style: style));
    }
    return MouseTarget(
      onClick: (_) => _selectSource(source),
      child: _horizontalScroll(nocterm.Row(children: cells)),
    );
  }

  bool _isSelected(T row) {
    final selected = _selectedRow;
    if (selected == null) return false;
    return _keyOf(selected) == _keyOf(row);
  }
}
