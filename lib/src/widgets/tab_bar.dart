import 'package:nocterm_plus/nocterm.dart' as nocterm;

/// The horizontal tab strip of a [TabView] (issue #10).
///
/// Renders one segment per tab, in order, and marks the active tab. The
/// active tab is announced with brackets around its label and painted with
/// [activeStyle] (reverse video + bold by default), so it is distinguishable
/// both without color and on a monochrome terminal:
///
/// ```text
/// Lanes  [Schedule]  Machines
/// ```
///
/// With [showDigits] each segment carries its 1-based digit slot
/// (`1:Lanes  2:[Schedule]`), matching the digit keys a [TabView] accepts.
///
/// The strip is stateless: the active index is owned by the caller.
class TabBar extends nocterm.StatelessComponent {
  const TabBar({
    super.key,
    required this.labels,
    required this.activeIndex,
    this.showDigits = false,
    this.separator = '  ',
    this.activeStyle = const nocterm.TextStyle(
      reverse: true,
      fontWeight: nocterm.FontWeight.bold,
    ),
    this.inactiveStyle,
  });

  /// The tab labels, in strip order.
  final List<String> labels;

  /// The index of the active tab. Out of range marks no tab active.
  final int activeIndex;

  /// Whether each segment shows its 1-based digit slot.
  final bool showDigits;

  /// The text drawn between two segments.
  final String separator;

  /// The style of the active segment (default: reverse + bold).
  final nocterm.TextStyle? activeStyle;

  /// The style of every inactive segment (default: the terminal's own).
  final nocterm.TextStyle? inactiveStyle;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final children = <nocterm.Component>[];
    for (var i = 0; i < labels.length; i++) {
      final active = i == activeIndex;
      final slot = showDigits ? '${i + 1}:' : '';
      final label = '$slot${labels[i]}';
      children.add(
        nocterm.Text(
          active ? '[$label]' : label,
          style: active ? activeStyle : inactiveStyle,
        ),
      );
      if (i < labels.length - 1) {
        children.add(nocterm.Text(separator));
      }
    }
    return nocterm.Row(children: children);
  }
}
