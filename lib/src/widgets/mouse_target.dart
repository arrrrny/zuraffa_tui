import 'package:nocterm_plus/nocterm.dart' as nocterm;

import 'package:zuraffa_tui/src/input/display_cells.dart';

/// The direction a wheel event scrolls.
enum WheelDirection { up, down }

/// A hit-test wrapper that turns mouse events over [child] into
/// [onClick] / [onDoubleClick] / [onScroll] callbacks (issue #20).
///
/// It is the Zuraffa counterpart of nocterm's `MouseRegion`: the hit region is
/// the child's painted bounds, positions are terminal display cells
/// ([CellPosition]), and wheel events are reported as a [WheelDirection].
///
/// A click is a left-button press and release on the same cell (within
/// [clickSlop]). Two clicks within [doubleClickTimeout] report exactly one
/// [onDoubleClick] instead of a second [onClick] — the first click still
/// reports [onClick], so "click selects, double-click activates" works.
class MouseTarget extends nocterm.StatefulComponent {
  const MouseTarget({
    super.key,
    required this.child,
    this.onClick,
    this.onDoubleClick,
    this.onScroll,
    this.doubleClickTimeout = const Duration(milliseconds: 300),
    this.clickSlop = 1,
    this.clock = DateTime.now,
  });

  /// The hit region: the wrapper is exactly as large as this child.
  final nocterm.Component child;

  /// Called with the cell position of a single left click.
  final void Function(CellPosition position)? onClick;

  /// Called with the cell position when a second click lands on the same
  /// cell within [doubleClickTimeout].
  final void Function(CellPosition position)? onDoubleClick;

  /// Called with the wheel direction of a scroll event.
  final void Function(WheelDirection direction)? onScroll;

  /// How close in time two clicks must be to form a double click.
  final Duration doubleClickTimeout;

  /// How many cells a press and release may drift apart and still be a click.
  final int clickSlop;

  /// The time source double-click detection reads. Tests inject a controlled
  /// clock instead of depending on real elapsed time between taps.
  final DateTime Function() clock;

  @override
  nocterm.State<MouseTarget> createState() => _MouseTargetState();
}

class _MouseTargetState extends nocterm.State<MouseTarget> {
  CellPosition? _pressedAt;
  DateTime? _lastClickTime;
  CellPosition? _lastClickPosition;

  bool _withinSlop(CellPosition a, CellPosition b) =>
      (a.column - b.column).abs() <= component.clickSlop &&
      (a.row - b.row).abs() <= component.clickSlop;

  void _forgetClick() {
    _lastClickTime = null;
    _lastClickPosition = null;
  }

  void _handleHover(nocterm.MouseEvent event) {
    if (event.button == nocterm.MouseButton.wheelUp) {
      component.onScroll?.call(WheelDirection.up);
      return;
    }
    if (event.button == nocterm.MouseButton.wheelDown) {
      component.onScroll?.call(WheelDirection.down);
      return;
    }
    if (event.button != nocterm.MouseButton.left) return;

    final at = CellPosition.fromEvent(event);
    if (event.pressed) {
      _pressedAt = at;
      return;
    }

    final start = _pressedAt;
    _pressedAt = null;
    if (start == null || !_withinSlop(start, at)) {
      _forgetClick();
      return;
    }

    final now = component.clock();
    final lastTime = _lastClickTime;
    final lastPosition = _lastClickPosition;
    final isDouble =
        component.onDoubleClick != null &&
        lastTime != null &&
        lastPosition != null &&
        now.difference(lastTime) <= component.doubleClickTimeout &&
        _withinSlop(lastPosition, at);
    if (isDouble) {
      _forgetClick();
      component.onDoubleClick!(at);
    } else {
      _lastClickTime = now;
      _lastClickPosition = at;
      component.onClick?.call(at);
    }
  }

  void _handleExit(nocterm.MouseEvent event) {
    // A press that left the region is not a click when it is released.
    _pressedAt = null;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final handlesMouse =
        component.onClick != null ||
        component.onDoubleClick != null ||
        component.onScroll != null;
    if (!handlesMouse) return component.child;
    return nocterm.MouseRegion(
      onHover: _handleHover,
      onExit: _handleExit,
      child: component.child,
    );
  }
}
