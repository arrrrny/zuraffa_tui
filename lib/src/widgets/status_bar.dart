/// The footer's first line: what the app is doing right now (issue #9).
///
/// [StatusBar] lays a left / centre / right slot out on one terminal line and
/// clips by display width instead of letting the line wrap. Severity colors
/// come from [ZuraffaTuiTheme.status] and collapse to terminal emphasis on a
/// monochrome terminal ([ZuraffaTuiTheme.degrade]), so the same bar works in
/// color and under `NO_COLOR`.
library;

import 'package:meta/meta.dart';
import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../terminal/capabilities.dart';
import '../text/display_width.dart';
import '../theme/theme.dart';
import 'tui_text_style.dart';

/// The semantic severity of a [StatusItem].
enum TuiSeverity {
  /// Ordinary state text.
  normal,

  /// Informational state.
  info,

  /// A healthy or completed state.
  success,

  /// A state that needs attention.
  warning,

  /// A failed state.
  error,
}

/// One status slot: [text] painted with the color of [severity].
@immutable
class StatusItem {
  const StatusItem(this.text, {this.severity = TuiSeverity.normal});

  /// The slot text, clipped to the space the bar can give it.
  final String text;

  /// The semantic severity selecting the slot's color.
  final TuiSeverity severity;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StatusItem && other.text == text && other.severity == severity;

  @override
  int get hashCode => Object.hash(text, severity);

  @override
  String toString() => 'StatusItem($text, ${severity.name})';
}

/// A one-line status bar with left, centre and right slots (issue #9).
///
/// The right slot is the state slot: it keeps the line's tail, the left slot
/// the head, and the centre slot is horizontally centred in between. When the
/// bar is narrower than its slots it clips by display width (never wrapping):
/// the right slot is served first, then the left and centre slots share what
/// remains.
///
/// With [compact] the centre slot is packed against the left slot instead of
/// being centred, which fits more information on a narrow terminal.
///
/// ```dart
/// StatusBar(
///   left: const StatusItem('pool 127.0.0.1:8888'),
///   center: const StatusItem('filter: all'),
///   right: const StatusItem('12 tasks', severity: TuiSeverity.info),
/// )
/// ```
class StatusBar extends nocterm.StatelessComponent {
  const StatusBar({
    super.key,
    this.left,
    this.center,
    this.right,
    this.theme,
    this.capabilities,
    this.compact = false,
  });

  /// The leading slot (context, identity).
  final StatusItem? left;

  /// The middle slot, centred when the bar is wide enough.
  final StatusItem? center;

  /// The trailing slot (counts, connection state); it keeps the line's tail.
  final StatusItem? right;

  /// The theme to paint with; defaults to [ZuraffaTuiThemeDefaults.defaultTheme].
  final ZuraffaTuiTheme? theme;

  /// The terminal capabilities to render for; detected when `null`.
  final TuiCapabilities? capabilities;

  /// Whether to pack the centre slot against the left slot.
  final bool compact;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final caps = capabilities ?? TuiCapabilities.current;
    final theme = (this.theme ?? ZuraffaTuiThemeDefaults.defaultTheme())
        .degrade(caps);
    return nocterm.LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite) return _packed(theme);
        final width = maxWidth.floor();
        if (width <= 0) return const nocterm.SizedBox.shrink();
        return _fitted(width, theme);
      },
    );
  }

  /// The unbounded-width fallback: slots in order, one space apart.
  nocterm.Component _packed(ZuraffaTuiTheme theme) {
    final children = <nocterm.Component>[];
    for (final item in <StatusItem?>[left, center, right]) {
      if (item == null || item.text.isEmpty) continue;
      if (children.isNotEmpty) children.add(const nocterm.Text(' '));
      children.add(_slot(item.text, _severityColor(theme, item.severity)));
    }
    return nocterm.Row(children: children);
  }

  /// The bar fitted into exactly [width] cells.
  nocterm.Component _fitted(int width, ZuraffaTuiTheme theme) {
    final leftText = left?.text ?? '';
    final centerText = center?.text ?? '';
    final rightText = right?.text ?? '';
    final leftWidth = displayWidth(leftText);
    final centerWidth = displayWidth(centerText);
    final rightWidth = displayWidth(rightText);

    // The right slot keeps the tail; the other two share what remains.
    final shownRight = _min(rightWidth, width);
    final rest = width - shownRight;
    final int shownLeft;
    final int shownCenter;
    if (leftWidth + centerWidth <= rest) {
      shownLeft = leftWidth;
      shownCenter = centerWidth;
    } else if (leftWidth + centerWidth == 0) {
      shownLeft = 0;
      shownCenter = 0;
    } else {
      shownLeft = leftWidth * rest ~/ (leftWidth + centerWidth);
      shownCenter = rest - shownLeft;
    }

    final rightStart = width - shownRight;
    final centerStart = compact
        ? shownLeft
        : _clamp(
            (width - shownCenter) ~/ 2,
            shownLeft,
            rightStart - shownCenter,
          );
    final leftGap = centerStart - shownLeft;
    final rightGap = rightStart - centerStart - shownCenter;

    return nocterm.Row(
      children: <nocterm.Component>[
        _slot(
          clip(leftText, shownLeft),
          _severityColor(theme, left?.severity ?? TuiSeverity.normal),
        ),
        nocterm.SizedBox(width: leftGap.toDouble()),
        _slot(
          clip(centerText, shownCenter),
          _severityColor(theme, center?.severity ?? TuiSeverity.normal),
        ),
        nocterm.SizedBox(width: rightGap.toDouble()),
        _slot(
          clipTail(rightText, shownRight),
          _severityColor(theme, right?.severity ?? TuiSeverity.normal),
        ),
      ],
    );
  }

  nocterm.Text _slot(String text, TuiColor color) => nocterm.Text(
    text,
    style: tuiTextStyle(color),
    softWrap: false,
    maxLines: 1,
  );

  static TuiColor _severityColor(ZuraffaTuiTheme theme, TuiSeverity severity) =>
      switch (severity) {
        TuiSeverity.normal => theme.emphasis.medium,
        TuiSeverity.info => theme.status.info,
        TuiSeverity.success => theme.status.success,
        TuiSeverity.warning => theme.status.warning,
        TuiSeverity.error => theme.status.error,
      };

  static int _min(int a, int b) => a < b ? a : b;

  static int _clamp(int value, int lower, int upper) => value < lower
      ? lower
      : value > upper
      ? upper
      : value;
}
