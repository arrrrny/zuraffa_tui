import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../text/display_width.dart';
import 'form.dart';

/// A keyboard-driven multi-selection list (issue #8).
///
/// Operators edit lane and machine scopes with this: arrows move the cursor,
/// `space` toggles the item under it, `a` selects all / none, `Enter` commits
/// the working set through [onCommit] and `Esc` cancels through [onCancel]
/// without writing anything. With [searchEnabled], typing narrows the list
/// incrementally (backspace widens it again) and `a` types into the query
/// instead of toggling all — `Ctrl+A` toggles all in that mode.
///
/// The working set is internal: only [onCommit] exposes it, so a cancel can
/// never leak a partial selection.
class MultiSelect<T> extends nocterm.StatefulComponent {
  const MultiSelect({
    super.key,
    required this.items,
    this.initialSelected = const {},
    this.labelOf,
    this.onCommit,
    this.onCancel,
    this.focused,
    this.searchEnabled = false,
    this.pointer = '> ',
    this.checkedMarker = '[x] ',
    this.uncheckedMarker = '[ ] ',
  });

  /// Every selectable item, in display order.
  final List<T> items;

  /// The items checked when the widget is mounted.
  final Set<T> initialSelected;

  /// Renders an item's label; defaults to `'$item'`.
  final String Function(T item)? labelOf;

  /// Called with the exact working set when Enter is pressed.
  final void Function(Set<T> selected)? onCommit;

  /// Called when Escape is pressed; the working set is discarded.
  final void Function()? onCancel;

  /// Whether the list owns the keyboard. When null, it inherits the focus of
  /// the enclosing [TuiFormScope] (and defaults to focused outside a form).
  final bool? focused;

  /// Whether typing filters the list incrementally.
  final bool searchEnabled;

  /// The prefix rendered in front of the cursor's item.
  final String pointer;

  /// The prefix rendered in front of a checked item.
  final String checkedMarker;

  /// The prefix rendered in front of an unchecked item.
  final String uncheckedMarker;

  @override
  nocterm.State<MultiSelect<T>> createState() => _MultiSelectState<T>();
}

class _MultiSelectState<T> extends nocterm.State<MultiSelect<T>> {
  int _cursor = 0;
  late Set<T> _checked;
  String _query = '';
  TuiFormScope? _scope;

  @override
  void initState() {
    super.initState();
    _checked = {...component.initialSelected};
  }

  @override
  void didUpdateComponent(MultiSelect<T> oldComponent) {
    super.didUpdateComponent(oldComponent);
    _cursor = _clampCursor(_cursor);
  }

  String _labelOf(T item) => component.labelOf?.call(item) ?? '$item';

  List<T> get _visible {
    if (!component.searchEnabled || _query.isEmpty) return component.items;
    final query = _query.toLowerCase();
    return [
      for (final item in component.items)
        if (_labelOf(item).toLowerCase().contains(query)) item,
    ];
  }

  int _clampCursor(int index) {
    final count = _visible.length;
    if (count == 0) return 0;
    return index.clamp(0, count - 1);
  }

  void _toggleAll(List<T> visible) {
    final allChecked = visible.every(_checked.contains);
    setState(() {
      if (allChecked) {
        _checked.removeAll(visible);
      } else {
        _checked.addAll(visible);
      }
    });
  }

  bool _handleKey(nocterm.KeyboardEvent event) {
    final key = event.logicalKey;
    final visible = _visible;

    if (key == nocterm.LogicalKey.tab) return false;

    if (key == nocterm.LogicalKey.escape) {
      final onCancel = component.onCancel;
      if (onCancel != null) {
        onCancel();
        return true;
      }
      if (_scope != null) {
        _scope!.cancel();
        return true;
      }
      return false;
    }

    if (key == nocterm.LogicalKey.enter) {
      final onCommit = component.onCommit;
      if (onCommit == null) return false;
      onCommit(Set<T>.unmodifiable(_checked));
      return true;
    }

    if (key == nocterm.LogicalKey.arrowUp) {
      setState(() => _cursor = _clampCursor(_cursor - 1));
      return true;
    }

    if (key == nocterm.LogicalKey.arrowDown) {
      setState(() => _cursor = _clampCursor(_cursor + 1));
      return true;
    }

    if (key == nocterm.LogicalKey.space) {
      if (visible.isNotEmpty) {
        final item = visible[_clampCursor(_cursor)];
        setState(() {
          if (!_checked.remove(item)) _checked.add(item);
        });
      }
      return true;
    }

    if (key == nocterm.LogicalKey.backspace &&
        component.searchEnabled &&
        _query.isNotEmpty) {
      setState(() {
        _query = _query.substring(0, _query.length - 1);
        _cursor = 0;
      });
      return true;
    }

    final character = event.character;
    if (character != null &&
        character.length == 1 &&
        character.codeUnitAt(0) >= 0x20 &&
        !event.isControlPressed) {
      if (component.searchEnabled) {
        setState(() {
          _query += character;
          _cursor = 0;
        });
        return true;
      }
      if (character == 'a') {
        _toggleAll(visible);
        return true;
      }
      return false;
    }

    // A key event without a character (the test harness, some terminals):
    // `a` still means all/none outside search, and Ctrl+A inside it.
    if (key == nocterm.LogicalKey.keyA) {
      if (!component.searchEnabled || event.isControlPressed) {
        _toggleAll(visible);
        return true;
      }
    }

    return false;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    _scope = TuiFormScope.maybeOf(context);
    final focused = component.focused ?? _scope?.focused ?? true;
    final visible = _visible;
    final cursor = _clampCursor(_cursor);

    final rows = <nocterm.Component>[];
    if (component.searchEnabled) {
      rows.add(nocterm.Text('Search: $_query'));
    }
    for (var i = 0; i < visible.length; i++) {
      final item = visible[i];
      final marker = _checked.contains(item)
          ? component.checkedMarker
          : component.uncheckedMarker;
      final prefix = i == cursor
          ? component.pointer
          : ' ' * displayWidth(component.pointer);
      rows.add(nocterm.Text('$prefix$marker${_labelOf(item)}'));
    }
    if (visible.isEmpty && component.searchEnabled) {
      rows.add(const nocterm.Text('(no matches)'));
    }

    return nocterm.Focusable(
      focused: focused,
      onKeyEvent: _handleKey,
      child: nocterm.Column(children: rows),
    );
  }
}
