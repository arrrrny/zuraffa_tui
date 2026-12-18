import 'package:nocterm_plus/nocterm.dart' as nocterm;

/// A master-detail (sidebar + detail) split layout for Zuraffa TUIs (issue #2).
///
/// This is the layout a vibe-style "sessions" browser uses: a fixed-width
/// [sidebar] on the left (typically a [SelectableList] of sessions) and the
/// [detail] pane filling the remaining width on the right. It is a thin,
/// reusable composition of [nocterm.Row] + [nocterm.SizedBox] +
/// [nocterm.Expanded] so apps do not rebuild the split by hand in every
/// screen.
class SidebarDetail extends nocterm.StatelessComponent {
  const SidebarDetail({
    super.key,
    required this.sidebar,
    required this.detail,
    this.sidebarWidth = 30,
  });

  /// The left-hand sidebar component.
  final nocterm.Component sidebar;

  /// The right-hand detail component, expanded to fill the rest of the row.
  final nocterm.Component detail;

  /// The sidebar's fixed width in terminal columns.
  final double sidebarWidth;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Row(
      crossAxisAlignment: nocterm.CrossAxisAlignment.stretch,
      children: [
        nocterm.SizedBox(width: sidebarWidth, child: sidebar),
        nocterm.Expanded(child: detail),
      ],
    );
  }
}
