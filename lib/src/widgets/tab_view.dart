import 'package:nocterm/nocterm.dart' as nocterm;

import '../input/key_map.dart';
import 'tab_bar.dart';

/// One page of a [TabView] (issue #10).
///
/// A page is its strip [label], the component it [builder]s, and the key
/// [hints] it contributes to the hint bar while it is the active page.
class TabPage {
  const TabPage({
    required this.label,
    required this.builder,
    this.hints = const <KeyHint>[],
  });

  /// The label the [TabBar] shows for this page.
  final String label;

  /// Builds the page's component. Called only while this page is active
  /// (and, with [TabView.keepAlive], once per visited page).
  final nocterm.Component Function() builder;

  /// The page's own key hints, shown in the hint line while it is active.
  ///
  /// They are the page's hints, not the pager's: the pager never rewrites
  /// them, so an app that owns a key hint bar can read the same [KeyHint]s
  /// from its page definitions and compose them with its global bindings.
  final List<KeyHint> hints;
}

/// A tabbed, paged container for Zuraffa TUIs (issue #10).
///
/// Renders a [TabBar] strip naming every page and the active page below it.
/// Settings screens and task details are naturally paged (Lanes / Schedule /
/// Concurrency / Machines; Spec / Result / Conversation / Audit) and this is
/// the primitive for them.
///
/// Paging:
///   * `[` and `]` move to the previous / next tab, **wrapping** at both
///     ends.
///   * with [showDigits], `1`-`9` jump directly to that tab (tabs past the
///     ninth are reachable with `[`/`]`).
///   * keys the pager does not use bubble down to the active page, so a page
///     keeps its own key handling and hints.
///
/// Only the active page is built. Switching tabs discards the page's state
/// (its cursor, selection, scroll offset) unless [keepAlive] is set; with
/// [keepAlive] every visited page stays mounted, laid out offscreen when
/// inactive, so switching back restores it exactly.
///
/// ```dart
/// TabView(
///   pages: [
///     TabPage(label: 'Lanes', builder: () => const LanesPane()),
///     TabPage(label: 'Schedule', builder: () => const SchedulePane()),
///   ],
/// )
/// ```
class TabView extends nocterm.StatefulComponent {
  const TabView({
    super.key,
    required this.pages,
    this.initialIndex = 0,
    this.showDigits = false,
    this.keepAlive = false,
    this.focused = true,
    this.onChanged,
    this.hintStyle = const nocterm.TextStyle(
      fontWeight: nocterm.FontWeight.dim,
    ),
  }) : assert(initialIndex >= 0, 'initialIndex must be >= 0');

  /// The pages, in strip order.
  final List<TabPage> pages;

  /// The page shown first (clamped into range).
  final int initialIndex;

  /// Whether the strip shows digit slots and `1`-`9` jump to a tab.
  final bool showDigits;

  /// Whether a visited page is kept mounted (and its state preserved) when
  /// another tab becomes active. Defaults to `false`: switching rebuilds.
  final bool keepAlive;

  /// Whether the pager currently owns `[` / `]` / digit keys.
  final bool focused;

  /// Called with the new index after the active tab changes.
  final void Function(int index)? onChanged;

  /// The style of the per-page hint line (default: dim).
  final nocterm.TextStyle? hintStyle;

  @override
  nocterm.State<TabView> createState() => _TabViewState();
}

class _TabViewState extends nocterm.State<TabView> {
  late int _index;

  /// Pages kept mounted under [TabView.keepAlive], keyed by page index.
  final Map<int, nocterm.Component> _kept = <int, nocterm.Component>{};

  @override
  void initState() {
    super.initState();
    _index = _clamp(component.initialIndex);
    _remember(_index);
  }

  @override
  void didUpdateComponent(TabView oldComponent) {
    super.didUpdateComponent(oldComponent);
    _index = _clamp(_index);
    if (!component.keepAlive) {
      _kept.clear();
    } else {
      _kept.removeWhere((index, _) => index >= component.pages.length);
    }
    _remember(_index);
  }

  int _clamp(int index) {
    final count = component.pages.length;
    if (count == 0) return 0;
    return index.clamp(0, count - 1);
  }

  void _remember(int index) {
    if (!component.keepAlive || component.pages.isEmpty) return;
    _kept.putIfAbsent(index, () => component.pages[index].builder());
  }

  void _select(int index) {
    final count = component.pages.length;
    if (count == 0) return;
    final next = (index % count + count) % count;
    if (next == _index) return;
    setState(() {
      _index = next;
      _remember(next);
    });
    component.onChanged?.call(next);
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    if (!component.focused || component.pages.isEmpty) return false;
    final key = event.logicalKey;
    final character = event.character;
    if (key == nocterm.LogicalKey.bracketRight || character == ']') {
      _select(_index + 1);
      return true;
    }
    if (key == nocterm.LogicalKey.bracketLeft || character == '[') {
      _select(_index - 1);
      return true;
    }
    if (component.showDigits && character != null) {
      final digit = int.tryParse(character);
      if (digit != null && digit >= 1 && digit <= component.pages.length) {
        _select(digit - 1);
        return true;
      }
    }
    return false;
  }

  /// The page area.
  ///
  /// Without [TabView.keepAlive] the active page is built in a
  /// [nocterm.Builder] keyed by its index: a switch replaces the element, so
  /// the page's state is discarded.
  ///
  /// With it, every visited page stays in a [Stack]; the active one sits at
  /// the origin and the others are positioned one viewport to the right,
  /// where the stack's clipping keeps them unpainted but laid out (and
  /// therefore alive).
  nocterm.Component _pageArea() {
    final pages = component.pages;
    if (pages.isEmpty) return const nocterm.SizedBox.shrink();
    if (!component.keepAlive) {
      return nocterm.Builder(
        key: nocterm.ValueKey<int>(_index),
        builder: (_) => pages[_index].builder(),
      );
    }
    return nocterm.LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final indices = _kept.keys.toList()..sort();
        return nocterm.Stack(
          fit: nocterm.StackFit.expand,
          clipBehavior: nocterm.Clip.hardEdge,
          children: [
            for (final index in indices)
              nocterm.Positioned(
                key: nocterm.ValueKey<int>(index),
                left: index == _index ? 0 : width,
                top: 0,
                width: width.isFinite ? width : null,
                height: height.isFinite ? height : null,
                child: _kept[index]!,
              ),
          ],
        );
      },
    );
  }

  nocterm.Component _hintLine(TabPage page) {
    final hints = page.hints
        .map((hint) => '${hint.sequence} ${hint.action}')
        .join('  ');
    return nocterm.Text(' $hints', style: component.hintStyle);
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final pages = component.pages;
    final active = pages.isEmpty ? null : pages[_index];
    return nocterm.Focusable(
      focused: component.focused,
      onKeyEvent: _onKey,
      child: nocterm.Column(
        mainAxisSize: nocterm.MainAxisSize.max,
        crossAxisAlignment: nocterm.CrossAxisAlignment.stretch,
        children: [
          TabBar(
            labels: [for (final page in pages) page.label],
            activeIndex: _index,
            showDigits: component.showDigits,
          ),
          nocterm.Expanded(child: _pageArea()),
          if (active != null && active.hints.isNotEmpty) _hintLine(active),
        ],
      ),
    );
  }
}
