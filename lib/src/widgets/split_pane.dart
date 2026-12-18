import 'dart:math' as math;

import 'package:nocterm_plus/nocterm.dart' as nocterm;

/// How a [SplitPane]'s size is expressed.
enum SplitPaneSizing {
  /// [SplitPane.initialSize] and the min/max constraints are terminal cells.
  fixed,

  /// [SplitPane.initialSize] and the min/max constraints are fractions of the
  /// available extent (`0.3` = 30%).
  percentage,
}

/// The part of a [SplitPane] that owns keyboard focus.
enum SplitPaneFocus {
  /// The first pane (the sidebar).
  first,

  /// The separator between the panes.
  separator,

  /// The second pane (the detail).
  second,
}

/// A resizable master-detail split with a focusable separator (issue #13).
///
/// Extends the fixed-width [SidebarDetail] idea into a console pane an
/// operator can drive:
///
/// * **Horizontal or vertical** via [axis] — side by side or stacked.
/// * **Resizable** with the arrow keys while the separator is focused
///   (`←`/`→` for a horizontal split, `↑`/`↓` for a vertical one), stepped by
///   [resizeStep] cells.
/// * **Clamped** by per-pane bounds: [minFirst]/[maxFirst] and
///   [minSecond]/[maxSecond]. A resize can never push either pane past them.
/// * **Fixed or percentage** sizing ([sizing]) for the first pane; the second
///   pane fills the remainder. Percentage sizes resolve against the space left
///   after the separator.
/// * **Focus model**: `Tab` / `Shift+Tab` cycle [SplitPaneFocus.first] →
///   [SplitPaneFocus.separator] → [SplitPaneFocus.second] and back. The
///   separator shows where focus is: `◀`/`▶` (or `▲`/`▼` vertically) point at
///   the focused pane, and the separator turns bold (`║`/`═`) when it itself
///   owns focus.
/// * **Collapsible**: `c` hides the first pane, shows a one-line
///   [collapsedSummary], and remembers the width so the next `c` restores it.
///
/// Size, focus and collapse state live in the widget's [nocterm.State], so
/// they are remembered for as long as the screen keeps it mounted. Every
/// change is also reported through [onSizeChanged], [onFocusChanged] and
/// [onCollapsedChanged] for a parent that wants to persist it elsewhere.
class SplitPane extends nocterm.StatefulComponent {
  const SplitPane({
    super.key,
    required this.first,
    required this.second,
    this.axis = nocterm.Axis.horizontal,
    this.initialSize = 30,
    this.sizing = SplitPaneSizing.fixed,
    this.minFirst = 0,
    this.maxFirst = double.infinity,
    this.minSecond = 0,
    this.maxSecond = double.infinity,
    this.separatorWidth = 1,
    this.resizeStep = 1,
    this.initiallyCollapsed = false,
    this.collapsedSummary = 'collapsed',
    this.initiallyFocused = SplitPaneFocus.first,
    this.focused = true,
    this.onSizeChanged,
    this.onFocusChanged,
    this.onCollapsedChanged,
  }) : assert(initialSize >= 0, 'initialSize must be >= 0'),
       assert(separatorWidth >= 0, 'separatorWidth must be >= 0'),
       assert(resizeStep > 0, 'resizeStep must be > 0'),
       assert(minFirst <= maxFirst, 'minFirst must be <= maxFirst'),
       assert(minSecond <= maxSecond, 'minSecond must be <= maxSecond');

  /// The first pane: the sidebar, on the left of a horizontal split or on top
  /// of a vertical one.
  final nocterm.Component first;

  /// The second pane: the detail, expanded into the remaining space.
  final nocterm.Component second;

  /// Split direction: [nocterm.Axis.horizontal] puts the panes side by side,
  /// [nocterm.Axis.vertical] stacks them.
  final nocterm.Axis axis;

  /// The first pane's initial size, in the unit [sizing] selects.
  final double initialSize;

  /// Whether [initialSize] and the bounds are cells or fractions.
  final SplitPaneSizing sizing;

  /// The first pane's smallest allowed size (in [sizing] units).
  final double minFirst;

  /// The first pane's largest allowed size (in [sizing] units).
  final double maxFirst;

  /// The second pane's smallest allowed size (in [sizing] units).
  final double minSecond;

  /// The second pane's largest allowed size (in [sizing] units).
  final double maxSecond;

  /// The thickness of the separator in terminal cells.
  final double separatorWidth;

  /// How many cells one arrow key moves the separator.
  final double resizeStep;

  /// Whether the first pane starts collapsed.
  final bool initiallyCollapsed;

  /// The one-line text shown in place of a collapsed first pane.
  final String collapsedSummary;

  /// Which part owns focus when the widget is first mounted.
  final SplitPaneFocus initiallyFocused;

  /// Whether this split currently receives keys from the runtime.
  final bool focused;

  /// Called with the new size (in [sizing] units) after every resize.
  final void Function(double size)? onSizeChanged;

  /// Called with the new focus owner after every `Tab` / `Shift+Tab`.
  final void Function(SplitPaneFocus focus)? onFocusChanged;

  /// Called with the new collapsed state after every toggle.
  final void Function(bool collapsed)? onCollapsedChanged;

  @override
  nocterm.State<SplitPane> createState() => _SplitPaneState();
}

class _SplitPaneState extends nocterm.State<SplitPane> {
  static const List<SplitPaneFocus> _focusOrder = [
    SplitPaneFocus.first,
    SplitPaneFocus.separator,
    SplitPaneFocus.second,
  ];

  late double _size;
  late bool _collapsed;
  late SplitPaneFocus _focus;
  double? _sizeBeforeCollapse;

  /// The last layout extent available to the panes, so a key event can clamp
  /// against the same numbers the frame was laid out with.
  double _lastAvailable = 0;

  @override
  void initState() {
    super.initState();
    _size = component.initialSize;
    _collapsed = component.initiallyCollapsed;
    _focus = component.initiallyFocused;
    if (_collapsed) _sizeBeforeCollapse = _size;
  }

  bool get _isHorizontal => component.axis == nocterm.Axis.horizontal;

  double _toExtent(double value, double available) =>
      component.sizing == SplitPaneSizing.percentage
      ? value * available
      : value;

  double _toUnit(double extent, double available) =>
      component.sizing == SplitPaneSizing.percentage
      ? (available <= 0 ? _size : extent / available)
      : extent;

  /// Clamps a first-pane extent against both panes' bounds.
  ///
  /// The allowed range is `[max(minFirst, available - maxSecond),
  /// min(maxFirst, available - minSecond)]`. When a caller configures
  /// contradictory bounds (the lower bound above the upper), the minimums win
  /// and the upper bound is raised to the lower one.
  double _clampFirstExtent(double extent, double available) {
    final minFirst = _toExtent(component.minFirst, available);
    final maxFirst = _toExtent(component.maxFirst, available);
    final minSecond = _toExtent(component.minSecond, available);
    final maxSecond = _toExtent(component.maxSecond, available);
    final lower = math.max(minFirst, available - maxSecond);
    var upper = math.min(maxFirst, available - minSecond);
    if (upper < lower) upper = lower;
    return extent.clamp(lower, upper).toDouble();
  }

  void _resize(double delta) {
    final available = _lastAvailable;
    if (!available.isFinite || available <= 0) return;
    final current = _clampFirstExtent(_toExtent(_size, available), available);
    final next = _clampFirstExtent(current + delta, available);
    final unit = _toUnit(next, available);
    if (unit == _size) return;
    setState(() => _size = unit);
    component.onSizeChanged?.call(unit);
  }

  void _cycleFocus(int direction) {
    final index = _focusOrder.indexOf(_focus);
    final next =
        _focusOrder[(index + direction + _focusOrder.length) %
            _focusOrder.length];
    if (next == _focus) return;
    setState(() => _focus = next);
    component.onFocusChanged?.call(next);
  }

  void _toggleCollapsed() {
    setState(() {
      if (_collapsed) {
        _collapsed = false;
        final restore = _sizeBeforeCollapse;
        if (restore != null) _size = restore;
      } else {
        _sizeBeforeCollapse = _size;
        _collapsed = true;
      }
    });
    component.onCollapsedChanged?.call(_collapsed);
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    if (!component.focused) return false;
    final key = event.logicalKey;
    if (key == nocterm.LogicalKey.tab) {
      _cycleFocus(event.isShiftPressed ? -1 : 1);
      return true;
    }
    if (event.character?.toLowerCase() == 'c') {
      _toggleCollapsed();
      return true;
    }
    if (_collapsed || _focus != SplitPaneFocus.separator) return false;
    final step = component.resizeStep;
    if (_isHorizontal) {
      if (key == nocterm.LogicalKey.arrowLeft) {
        _resize(-step);
        return true;
      }
      if (key == nocterm.LogicalKey.arrowRight) {
        _resize(step);
        return true;
      }
    } else {
      if (key == nocterm.LogicalKey.arrowUp) {
        _resize(-step);
        return true;
      }
      if (key == nocterm.LogicalKey.arrowDown) {
        _resize(step);
        return true;
      }
    }
    return false;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Focusable(
      focused: component.focused,
      onKeyEvent: _onKey,
      child: nocterm.LayoutBuilder(
        builder: (context, constraints) {
          final total = _isHorizontal
              ? constraints.maxWidth
              : constraints.maxHeight;
          final cross = _isHorizontal
              ? constraints.maxHeight
              : constraints.maxWidth;
          if (_collapsed) return _buildCollapsed();
          if (!total.isFinite) {
            // Percentage sizing needs a bounded extent; fall back to the size
            // as-is (0 for a fraction) and let the second pane expand.
            return _buildSplit(_toExtent(_size, 0), cross);
          }
          final available = math.max(0.0, total - component.separatorWidth);
          _lastAvailable = available;
          final firstExtent = _clampFirstExtent(
            _toExtent(_size, available),
            available,
          ).roundToDouble().clamp(0.0, available);
          return _buildSplit(firstExtent, cross);
        },
      ),
    );
  }

  nocterm.Component _buildCollapsed() {
    return nocterm.Column(
      crossAxisAlignment: nocterm.CrossAxisAlignment.stretch,
      children: [
        nocterm.SizedBox(
          height: 1,
          child: nocterm.Text(
            '▸ ${component.collapsedSummary}',
            style: const nocterm.TextStyle(color: nocterm.Colors.brightCyan),
            overflow: nocterm.TextOverflow.clip,
            maxLines: 1,
          ),
        ),
        nocterm.Expanded(child: component.second),
      ],
    );
  }

  nocterm.Component _buildSplit(double firstExtent, double crossExtent) {
    final firstBox = _isHorizontal
        ? nocterm.SizedBox(width: firstExtent, child: component.first)
        : nocterm.SizedBox(height: firstExtent, child: component.first);
    final children = <nocterm.Component>[
      firstBox,
      _buildSeparator(crossExtent),
      nocterm.Expanded(child: component.second),
    ];
    return _isHorizontal
        ? nocterm.Row(
            crossAxisAlignment: nocterm.CrossAxisAlignment.stretch,
            children: children,
          )
        : nocterm.Column(
            crossAxisAlignment: nocterm.CrossAxisAlignment.stretch,
            children: children,
          );
  }

  nocterm.Component _buildSeparator(double crossExtent) {
    final horizontal = _isHorizontal;
    final separatorFocused = _focus == SplitPaneFocus.separator;
    final String marker;
    if (separatorFocused) {
      marker = horizontal ? '║' : '═';
    } else if (_focus == SplitPaneFocus.first) {
      marker = horizontal ? '◀' : '▲';
    } else {
      marker = horizontal ? '▶' : '▼';
    }
    final rail = horizontal
        ? (separatorFocused ? '║' : '│')
        : (separatorFocused ? '═' : '─');
    final markerStyle = nocterm.TextStyle(
      color: separatorFocused
          ? nocterm.Colors.brightCyan
          : nocterm.Colors.brightYellow,
    );
    final railStyle = nocterm.TextStyle(
      color: separatorFocused ? nocterm.Colors.brightCyan : nocterm.Colors.grey,
    );
    final cells = crossExtent.isFinite ? math.max(0, crossExtent.floor()) : 1;
    if (cells == 0) {
      return horizontal
          ? nocterm.SizedBox(width: component.separatorWidth)
          : nocterm.SizedBox(height: component.separatorWidth);
    }
    final children = <nocterm.Component>[
      nocterm.Text(marker, style: markerStyle),
      for (var i = 1; i < cells; i++) nocterm.Text(rail, style: railStyle),
    ];
    return horizontal
        ? nocterm.SizedBox(
            width: component.separatorWidth,
            child: nocterm.Column(children: children),
          )
        : nocterm.SizedBox(
            height: component.separatorWidth,
            child: nocterm.Row(children: children),
          );
  }
}
