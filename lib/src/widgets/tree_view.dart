import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../text/display_width.dart';

/// Visual status of a tree row, rendered as a colored badge.
///
/// The three states mirror the dependency-graph vocabulary an operator reads
/// on a task board: [open] work that can still depart, [locked] work waiting
/// on a dependency, and [done] work that has settled.
enum TreeStatus {
  open('open', nocterm.Colors.blue),
  locked('locked', nocterm.Colors.yellow),
  done('done', nocterm.Colors.green);

  const TreeStatus(this.label, this.color);

  /// The badge text.
  final String label;

  /// The badge color.
  final nocterm.Color color;
}

/// A keyboard-navigable tree widget for Zuraffa TUIs (issue #14).
///
/// Dependencies are a directed graph and task families form trees, so an
/// operator needs to see a node's chain and expand/collapse it in place.
/// [TreeView] renders [roots] depth-first and lets the caller decide which
/// nodes have children:
///
/// * [childrenOf] returns a node's children synchronously;
/// * [lazyChildrenOf] fetches them on first expansion instead, showing the
///   [loadingGlyph] plus [loadingLabel] while the future is pending. A node's
///   children are loaded at most once and reused on later expand/collapse
///   cycles.
///
/// The visible rows (roots plus the descendants of expanded nodes) are the
/// only navigable rows:
///
/// * `↑` / `↓` move the cursor over visible rows, clamped to the ends;
/// * `→` expands the cursor node (or steps into its first child when it is
///   already expanded);
/// * `←` collapses the cursor node, or jumps to its parent when it is not
///   expanded;
/// * `Enter` activates the cursor node through [onActivate].
///
/// Expanding or collapsing keeps the cursor on the toggled node. Rows are
/// rendered through a lazy [nocterm.ListView], so only the rows in and near
/// the viewport are built, and the cursor row is kept scrolled into view.
///
/// [T] is used as a map/set key, so it must have stable value equality (or be
/// an identity-stable instance) across rebuilds.
class TreeView<T> extends nocterm.StatefulComponent {
  const TreeView({
    super.key,
    required this.roots,
    required this.labelOf,
    this.childrenOf,
    this.lazyChildrenOf,
    this.detailOf,
    this.statusOf,
    this.initiallyExpanded = const {},
    this.onExpansionChanged,
    this.onActivate,
    this.focused = true,
    this.pointer = '> ',
    this.collapsedGlyph = '▸ ',
    this.expandedGlyph = '▾ ',
    this.leafGlyph = '  ',
    this.loadingGlyph = '⋯ ',
    this.loadingLabel = 'loading…',
  });

  /// The top-level nodes, rendered in order.
  final List<T> roots;

  /// The row label for a node.
  final String Function(T node) labelOf;

  /// The synchronous children of a node; `null` or empty marks a leaf.
  final List<T> Function(T node)? childrenOf;

  /// Fetches a node's children the first time it is expanded.
  ///
  /// Ignored for a node whose [childrenOf] already returns children.
  final Future<List<T>> Function(T node)? lazyChildrenOf;

  /// Optional trailing detail rendered dimmed after the label.
  final String? Function(T node)? detailOf;

  /// Optional status badge rendered after the label.
  final TreeStatus Function(T node)? statusOf;

  /// Nodes expanded before the first interaction.
  final Set<T> initiallyExpanded;

  /// Called with the node and its new expansion state.
  final void Function(T node, bool expanded)? onExpansionChanged;

  /// Called with the cursor node when `Enter` is pressed.
  final void Function(T node)? onActivate;

  /// Whether the tree currently owns the arrow / enter keys.
  final bool focused;

  /// The prefix rendered in front of the cursor row.
  final String pointer;

  /// The glyph in front of a collapsed node.
  final String collapsedGlyph;

  /// The glyph in front of an expanded node.
  final String expandedGlyph;

  /// The glyph in front of a leaf.
  final String leafGlyph;

  /// The glyph in front of a node whose lazy children are loading.
  final String loadingGlyph;

  /// The text after the label while lazy children are loading.
  final String loadingLabel;

  @override
  nocterm.State<TreeView<T>> createState() => _TreeViewState<T>();
}

class _TreeViewState<T> extends nocterm.State<TreeView<T>> {
  final Set<T> _expanded = <T>{};
  final Map<T, List<T>> _loadedChildren = <T, List<T>>{};
  final Set<T> _loading = <T>{};
  final nocterm.ScrollController _scroll = nocterm.ScrollController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _expanded.addAll(component.initiallyExpanded);
  }

  @override
  void didUpdateComponent(TreeView<T> old) {
    super.didUpdateComponent(old);
    final length = _visibleEntries().length;
    if (length > 0 && _index >= length) _index = length - 1;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<T> _childrenOf(T node) {
    final loaded = _loadedChildren[node];
    if (loaded != null) return loaded;
    return component.childrenOf?.call(node) ?? <T>[];
  }

  bool _isExpandable(T node) {
    final sync = component.childrenOf?.call(node);
    if (sync != null && sync.isNotEmpty) return true;
    if (component.lazyChildrenOf != null) {
      final loaded = _loadedChildren[node];
      return loaded == null || loaded.isNotEmpty;
    }
    return false;
  }

  bool _isExpanded(T node) => _expanded.contains(node) && _isExpandable(node);

  /// The visible rows in depth-first order, paired with their depth.
  List<(T, int)> _visibleEntries() {
    final entries = <(T, int)>[];
    // Dependency graphs can cycle, so the walk tracks the nodes on the current
    // path: a repeat is rendered but not descended into, which keeps the
    // flattening finite instead of recursing until the stack overflows.
    void visit(T node, int depth, Set<T> path) {
      if (!path.add(node)) return;
      entries.add((node, depth));
      if (_isExpanded(node)) {
        for (final child in _childrenOf(node)) {
          visit(child, depth + 1, path);
        }
      }
      path.remove(node);
    }

    for (final root in component.roots) {
      visit(root, 0, <T>{});
    }
    return entries;
  }

  int _cursorIndex(int length) => length == 0 ? 0 : _index.clamp(0, length - 1);

  int _indexOfNode(T node) {
    final entries = _visibleEntries();
    final index = entries.indexWhere((entry) => entry.$1 == node);
    // A missing node keeps the clamped cursor where it is; falling back to 0
    // would silently jump to the top of the tree.
    return index < 0 ? _cursorIndex(entries.length) : index;
  }

  void _revealCursor() {
    final viewport = _scroll.viewportDimension;
    if (viewport <= 0) return;
    final cursor = _index.toDouble();
    final offset = _scroll.offset;
    if (cursor < offset) {
      _scroll.jumpTo(cursor);
    } else if (cursor >= offset + viewport) {
      _scroll.jumpTo(cursor - viewport + 1);
    }
  }

  void _loadLazyChildren(T node) {
    final loader = component.lazyChildrenOf;
    if (loader == null) return;
    if (_loadedChildren.containsKey(node) || _loading.contains(node)) return;
    final sync = component.childrenOf?.call(node);
    if (sync != null && sync.isNotEmpty) return;

    setState(() => _loading.add(node));
    // Future.sync turns a synchronous throw from the loader into a failed
    // future, so the error handler below always runs and clears the marker.
    Future.sync(() => loader(node)).then(
      (children) {
        if (!mounted) return;
        setState(() {
          _loadedChildren[node] = children;
          _loading.remove(node);
        });
      },
      onError: (Object _) {
        if (!mounted) return;
        // Drop the failed node from the expanded set: `_isExpanded` then reads
        // false, the row renders collapsed, and the next `→` retries the load
        // instead of stepping into children that were never fetched.
        setState(() {
          _loading.remove(node);
          _expanded.remove(node);
        });
      },
    );
  }

  void _expand(T node) {
    if (!_isExpandable(node)) return;
    if (_isExpanded(node)) {
      // Already open: step into the first child.
      final entries = _visibleEntries();
      final cursor = _cursorIndex(entries.length);
      if (cursor + 1 < entries.length) {
        setState(() => _index = cursor + 1);
        _revealCursor();
      }
      return;
    }
    setState(() {
      _expanded.add(node);
      _index = _indexOfNode(node);
    });
    component.onExpansionChanged?.call(node, true);
    _loadLazyChildren(node);
    _revealCursor();
  }

  void _collapseOrJumpToParent(T node) {
    if (_isExpanded(node)) {
      setState(() {
        _expanded.remove(node);
        _index = _indexOfNode(node);
      });
      component.onExpansionChanged?.call(node, false);
      _revealCursor();
      return;
    }
    // Not expanded: jump to the parent row (the nearest preceding row one
    // level up in the depth-first ordering).
    final entries = _visibleEntries();
    final cursor = _cursorIndex(entries.length);
    final depth = entries[cursor].$2;
    if (depth == 0) return;
    for (var i = cursor - 1; i >= 0; i--) {
      if (entries[i].$2 == depth - 1) {
        setState(() => _index = i);
        _revealCursor();
        return;
      }
    }
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    if (!component.focused) return false;
    final entries = _visibleEntries();
    if (entries.isEmpty) return false;
    final cursor = _cursorIndex(entries.length);
    final node = entries[cursor].$1;
    final key = event.logicalKey;

    if (key == nocterm.LogicalKey.arrowDown) {
      setState(() => _index = (cursor + 1).clamp(0, entries.length - 1));
      _revealCursor();
      return true;
    }
    if (key == nocterm.LogicalKey.arrowUp) {
      setState(() => _index = (cursor - 1).clamp(0, entries.length - 1));
      _revealCursor();
      return true;
    }
    if (key == nocterm.LogicalKey.arrowRight) {
      _expand(node);
      return true;
    }
    if (key == nocterm.LogicalKey.arrowLeft) {
      _collapseOrJumpToParent(node);
      return true;
    }
    if (key == nocterm.LogicalKey.enter) {
      component.onActivate?.call(node);
      return true;
    }
    return false;
  }

  nocterm.Component _row(T node, int depth, {required bool selected}) {
    final loading = _loading.contains(node);
    final expandable = _isExpandable(node);
    final expanded = _isExpanded(node);
    final glyph = loading
        ? component.loadingGlyph
        : !expandable
        ? component.leafGlyph
        : expanded
        ? component.expandedGlyph
        : component.collapsedGlyph;

    final spans = <nocterm.TextSpan>[
      nocterm.TextSpan(
        text: selected
            ? component.pointer
            : ' ' * displayWidth(component.pointer),
      ),
      nocterm.TextSpan(text: '  ' * depth),
      nocterm.TextSpan(text: glyph),
      nocterm.TextSpan(
        text: component.labelOf(node),
        style: selected
            ? const nocterm.TextStyle(fontWeight: nocterm.FontWeight.bold)
            : null,
      ),
    ];

    final detail = component.detailOf?.call(node);
    if (detail != null && detail.isNotEmpty) {
      spans.add(
        nocterm.TextSpan(
          text: '  $detail',
          style: const nocterm.TextStyle(color: nocterm.Colors.grey),
        ),
      );
    }

    final status = component.statusOf?.call(node);
    if (status != null) {
      spans.add(
        nocterm.TextSpan(
          text: '  ${status.label}',
          style: nocterm.TextStyle(color: status.color),
        ),
      );
    }

    if (loading) {
      spans.add(
        nocterm.TextSpan(
          text: '  ${component.loadingLabel}',
          style: const nocterm.TextStyle(color: nocterm.Colors.grey),
        ),
      );
    }

    return nocterm.RichText(
      text: nocterm.TextSpan(children: spans),
      maxLines: 1,
      overflow: nocterm.TextOverflow.clip,
    );
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final entries = _visibleEntries();
    if (entries.isEmpty) {
      return nocterm.Focusable(
        focused: component.focused,
        onKeyEvent: _onKey,
        child: const nocterm.Text(''),
      );
    }
    // Read the clamped cursor locally: build() stays pure, and `_index` is
    // written only by the key handlers, a collapse, or didUpdateComponent.
    final cursor = _cursorIndex(entries.length);
    return nocterm.Focusable(
      focused: component.focused,
      onKeyEvent: _onKey,
      child: nocterm.ListView.builder(
        controller: _scroll,
        lazy: true,
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final (node, depth) = entries[index];
          return _row(node, depth, selected: index == cursor);
        },
      ),
    );
  }
}
