import 'package:nocterm/nocterm.dart' as nocterm;

import 'package:zuraffa_tui/src/widgets/mouse_target.dart';

/// A keyboard- and mouse-navigable single-selection list for Zuraffa TUIs
/// (issue #2, mouse support in issue #20).
///
/// This is the sessions-list building block a vibe-style TUI is built from:
/// it renders one row per item, marks the current selection with a [pointer]
/// prefix, and moves the selection with the arrow keys. When the list is
/// [focused], [LogicalKey.arrowUp] / [LogicalKey.arrowDown] move the
/// selection (clamped to the ends) and [LogicalKey.enter] activates the
/// selected item through [onSelect].
///
/// Clicking a row selects it; double-clicking a row activates it through
/// [onSelect], the same callback Enter uses. Hit testing is row-based, so a
/// wide (CJK / emoji) label still occupies exactly one row.
///
/// The selection is internal state seeded by [initialIndex]; a parent that
/// needs to drive the selection from outside can key the widget on a value
/// it owns, or read activations through [onSelect].
class SelectableList extends nocterm.StatefulComponent {
  const SelectableList({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.focused = true,
    this.pointer = '> ',
    this.onSelect,
  }) : assert(initialIndex >= 0, 'initialIndex must be >= 0');

  /// The item labels, one per row.
  final List<String> items;

  /// The initially selected index (clamped into range at build time).
  final int initialIndex;

  /// Whether the list currently owns the arrow / enter keys.
  final bool focused;

  /// The prefix rendered in front of the selected item's label.
  final String pointer;

  /// Called with the selected item's label when [LogicalKey.enter] is
  /// pressed, or when a row is double-clicked.
  final void Function(String item)? onSelect;

  @override
  nocterm.State<SelectableList> createState() => _SelectableListState();
}

class _SelectableListState extends nocterm.State<SelectableList> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = _clamp(component.initialIndex);
  }

  @override
  void didUpdateComponent(SelectableList old) {
    super.didUpdateComponent(old);
    // A parent can rebuild this same element with a shorter [items] list
    // (e.g. sessions closed/removed) while [_index] points past the new end.
    // Re-clamp so build() marks a valid row and Enter never indexes out of
    // range.
    _index = _clamp(_index);
  }

  int _clamp(int value) {
    if (component.items.isEmpty) return 0;
    return value.clamp(0, component.items.length - 1);
  }

  String? _itemAt(int index) {
    if (component.items.isEmpty) return null;
    return component.items[_clamp(index)];
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    if (!component.focused || component.items.isEmpty) return false;
    final key = event.logicalKey;
    if (key == nocterm.LogicalKey.arrowDown) {
      setState(() => _index = _clamp(_index + 1));
      return true;
    }
    if (key == nocterm.LogicalKey.arrowUp) {
      setState(() => _index = _clamp(_index - 1));
      return true;
    }
    if (key == nocterm.LogicalKey.enter) {
      final i = _clamp(_index);
      component.onSelect?.call(component.items[i]);
      return true;
    }
    return false;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final rows = <nocterm.Component>[];
    for (var i = 0; i < component.items.length; i++) {
      final index = i;
      final selected = index == _index;
      final prefix = selected
          ? component.pointer
          : ' ' * component.pointer.length;
      rows.add(
        // Full-width so a click anywhere on the row (not only on the painted
        // label) selects it; the row is one display-cell row even for a wide
        // label.
        nocterm.SizedBox(
          width: double.infinity,
          child: MouseTarget(
            onClick: (_) => setState(() => _index = _clamp(index)),
            onDoubleClick: (_) {
              final item = _itemAt(index);
              if (item != null) component.onSelect?.call(item);
            },
            child: nocterm.Text('$prefix${component.items[index]}'),
          ),
        ),
      );
    }
    return nocterm.Focusable(
      focused: component.focused,
      onKeyEvent: _onKey,
      child: nocterm.Column(children: rows),
    );
  }
}
