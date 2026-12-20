/// The footer's second line: the keys that work right now (issue #9).
///
/// [KeyHintBar] renders `(keys, label)` pairs as `[a] assign  [/] filter` and
/// clips from the right with an overflow marker instead of wrapping, so the
/// footer stays exactly one line at any terminal width.
library;

import 'package:meta/meta.dart';
import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../terminal/capabilities.dart';
import '../text/display_width.dart';
import '../theme/theme.dart';
import 'tui_text_style.dart';

/// One `(keys, label)` pair rendered by [KeyHintBar] as `[keys] label`.
@immutable
class KeyHintEntry {
  const KeyHintEntry(this.keys, this.label);

  /// The key sequence, e.g. `a`, `g t` or `a 1..9`.
  final String keys;

  /// The human label of the action the keys trigger.
  final String label;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeyHintEntry && other.keys == keys && other.label == label;

  @override
  int get hashCode => Object.hash(keys, label);

  @override
  String toString() => 'KeyHintEntry($keys → $label)';
}

/// A one-line bar of key hints, clipped from the right (issue #9).
///
/// Each entry paints as `[keys] label`; entries are separated by [separator].
/// When they do not fit the bar's width, whole entries are kept left to right
/// and the remaining cells carry [overflowMarker] (default `…`, or `...` on an
/// ASCII-only terminal) instead of wrapping onto a second line.
///
/// The keys use the theme accent, labels the low emphasis and the separator /
/// marker the muted emphasis; a theme degraded under `NO_COLOR` keeps their
/// emphasis without color.
class KeyHintBar extends nocterm.StatelessComponent {
  const KeyHintBar({
    super.key,
    required this.hints,
    this.theme,
    this.capabilities,
    this.separator = '  ',
    this.overflowMarker,
  });

  /// The hints to render, in priority order.
  final List<KeyHintEntry> hints;

  /// The theme to paint with; defaults to [ZuraffaTuiThemeDefaults.defaultTheme].
  final ZuraffaTuiTheme? theme;

  /// The terminal capabilities to render for; detected when `null`.
  final TuiCapabilities? capabilities;

  /// The text between two entries.
  final String separator;

  /// The marker shown when hints are clipped; defaults to `…` (`...` on an
  /// ASCII-only terminal).
  final String? overflowMarker;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final caps = capabilities ?? TuiCapabilities.current;
    final theme = (this.theme ?? ZuraffaTuiThemeDefaults.defaultTheme())
        .degrade(caps);
    final marker = overflowMarker ?? (caps.ascii ? '...' : '…');
    return nocterm.LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite) return _row(_segments(theme, marker, null));
        final width = maxWidth.floor();
        if (width <= 0) return const nocterm.SizedBox.shrink();
        return _row(_segments(theme, marker, width));
      },
    );
  }

  /// The styled segments of the bar, clipped into [width] cells when given.
  List<_Segment> _segments(ZuraffaTuiTheme theme, String marker, int? width) {
    final segments = <_Segment>[];
    var used = 0;
    for (final entry in hints) {
      final key = '[${entry.keys}]';
      final label = ' ${entry.label}';
      final separator = segments.isEmpty ? '' : this.separator;
      final entryWidth =
          displayWidth(separator) + displayWidth(key) + displayWidth(label);

      if (width != null && used + entryWidth > width) {
        _appendMarker(segments, theme, marker, width - used);
        break;
      }
      if (separator.isNotEmpty) {
        segments.add(_Segment(separator, theme.emphasis.muted));
        used += displayWidth(separator);
      }
      segments.add(_Segment(key, theme.accent));
      used += displayWidth(key);
      segments.add(_Segment(label, theme.emphasis.low));
      used += displayWidth(label);
    }
    return segments;
  }

  /// Appends the overflow marker into [remaining] cells, if it fits.
  static void _appendMarker(
    List<_Segment> segments,
    ZuraffaTuiTheme theme,
    String marker,
    int remaining,
  ) {
    if (remaining <= 0) return;
    var prefix = segments.isEmpty ? '' : ' ';
    var available = remaining - prefix.length;
    if (available < 1 && prefix.isNotEmpty) {
      prefix = '';
      available = remaining;
    }
    final drawn = clip(marker, available);
    if (prefix.isNotEmpty) {
      segments.add(_Segment(prefix, theme.emphasis.muted));
    }
    if (drawn.isNotEmpty) {
      segments.add(_Segment(drawn, theme.emphasis.muted));
    }
  }

  nocterm.Component _row(List<_Segment> segments) => nocterm.Row(
    children: <nocterm.Component>[
      for (final segment in segments)
        nocterm.Text(
          segment.text,
          style: tuiTextStyle(segment.color),
          softWrap: false,
          maxLines: 1,
        ),
    ],
  );
}

/// A run of text painted with one theme token.
@immutable
class _Segment {
  const _Segment(this.text, this.color);

  final String text;
  final TuiColor color;
}
