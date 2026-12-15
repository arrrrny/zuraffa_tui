/// Shared theming system for Zuraffa TUIs (FR-005).
///
/// [ZuraffaTuiTheme] is the visual vocabulary applied uniformly across
/// screens: colors, emphasis, spacing, and status semantics. Every Zuraffa
/// TUI uses the same theme tokens so users see a consistent look-and-feel
/// across apps; per-app overrides are allowed via a custom [ZuraffaTuiTheme]
/// instance but the token set is fixed.
library;

import 'package:meta/meta.dart';

import '../terminal/capabilities.dart';

/// A semantic color token in the TUI theme vocabulary.
///
/// Each token maps to a foreground/background pair (ANSI 256-color or
/// truecolor hex) plus terminal emphasis attributes. Tokens are *semantic* —
/// apps refer to "primary", "success", "warning" rather than raw ANSI codes so
/// a theme can be re-skinned without touching screen code.
@immutable
class TuiColor {
  const TuiColor(
    this.fg,
    this.bg, {
    this.bold = false,
    this.italic = false,
    this.dim = false,
    this.reverse = false,
  });

  /// Foreground color (hex, e.g. `#1f6feb`), or empty for the terminal
  /// default.
  final String fg;

  /// Background color (hex, e.g. `#0d1117`), or empty for the terminal
  /// default.
  final String bg;

  /// Bold emphasis flag.
  final bool bold;

  /// Italic emphasis flag.
  final bool italic;

  /// Dim (faint) emphasis flag.
  final bool dim;

  /// Reverse-video emphasis flag.
  final bool reverse;

  /// Whether this token carries any color (as opposed to emphasis only).
  bool get hasColor => fg.isNotEmpty || bg.isNotEmpty;

  /// Parses `#rrggbb` / `#rgb` into a packed RGB int, or `null` when invalid.
  ///
  /// This is the one hex parser in the library: [toAnsi] and widgets that
  /// paint a token into a terminal style all go through it, so a fix (a
  /// `#rgba` case, a trimmed `#`) reaches every caller.
  static int? rgbOf(String value) {
    var hex = value.trim();
    if (hex.startsWith('#')) hex = hex.substring(1);
    if (hex.length == 3) {
      hex = hex.split('').map((char) => '$char$char').join();
    }
    if (hex.length != 6) return null;
    return int.tryParse(hex, radix: 16);
  }

  /// The SGR reset sequence.
  static const String reset = '\x1b[0m';

  /// The opening SGR sequence for this token at the terminal's
  /// [capabilities] color depth.
  ///
  /// Color codes are downgraded to 256-color or the 16 ANSI colors as
  /// needed, dropped entirely when the terminal has no color, and emphasis
  /// (bold / dim / italic / reverse) is always kept. Returns an empty string
  /// for a plain token.
  String toAnsi(TuiCapabilities capabilities) {
    final codes = <String>[];
    if (capabilities.supportsColor && hasColor) {
      if (fg.isNotEmpty) {
        codes.add(_colorAnsi(fg, capabilities.color, background: false));
      }
      if (bg.isNotEmpty) {
        codes.add(_colorAnsi(bg, capabilities.color, background: true));
      }
    }
    if (bold) codes.add('\x1b[1m');
    if (dim) codes.add('\x1b[2m');
    if (italic) codes.add('\x1b[3m');
    if (reverse) codes.add('\x1b[7m');
    return codes.where((code) => code.isNotEmpty).join();
  }

  /// Renders [text] with this token's SGR codes, resetting afterwards.
  String apply(String text, TuiCapabilities capabilities) {
    final codes = toAnsi(capabilities);
    return codes.isEmpty ? text : '$codes$text$reset';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiColor &&
          runtimeType == other.runtimeType &&
          fg == other.fg &&
          bg == other.bg &&
          bold == other.bold &&
          italic == other.italic &&
          dim == other.dim &&
          reverse == other.reverse;

  @override
  int get hashCode => Object.hash(fg, bg, bold, italic, dim, reverse);

  @override
  String toString() =>
      'TuiColor(fg: $fg, bg: $bg, bold: $bold, italic: $italic, '
      'dim: $dim, reverse: $reverse)';
}

/// Parses `#rrggbb` / `#rgb` into a packed RGB int, or `null` when invalid.
///
/// Kept as the name the nocterm style bridge uses; the grammar itself lives
/// in [TuiColor.rgbOf].
int? parseHex(String value) => TuiColor.rgbOf(value);

String _colorAnsi(String hex, TuiColorDepth depth, {required bool background}) {
  final rgb = TuiColor.rgbOf(hex);
  if (rgb == null) return '';
  final r = (rgb >> 16) & 0xFF;
  final g = (rgb >> 8) & 0xFF;
  final b = rgb & 0xFF;

  switch (depth) {
    case TuiColorDepth.trueColor:
      return background ? '\x1b[48;2;$r;$g;${b}m' : '\x1b[38;2;$r;$g;${b}m';
    case TuiColorDepth.ansi256:
      final index = _ansi256Index(r, g, b);
      return background ? '\x1b[48;5;${index}m' : '\x1b[38;5;${index}m';
    case TuiColorDepth.ansi16:
      final index = _ansi16Index(r, g, b);
      final code = index < 8
          ? (background ? 40 + index : 30 + index)
          : (background ? 100 + index - 8 : 90 + index - 8);
      return '\x1b[${code}m';
    case TuiColorDepth.none:
      return '';
  }
}

const _cubeLevels = <int>[0, 95, 135, 175, 215, 255];

int _cubeIndex(int channel) {
  var best = 0;
  var bestDistance = 1 << 30;
  for (var i = 0; i < _cubeLevels.length; i++) {
    final distance = (channel - _cubeLevels[i]).abs();
    if (distance < bestDistance) {
      bestDistance = distance;
      best = i;
    }
  }
  return best;
}

int _ansi256Index(int r, int g, int b) {
  if (r == g && g == b) {
    if (r < 8) return 16;
    if (r > 248) return 231;
    return 232 + ((r - 8) / 10).round().clamp(0, 23);
  }
  return 16 + 36 * _cubeIndex(r) + 6 * _cubeIndex(g) + _cubeIndex(b);
}

const _ansi16Palette = <List<int>>[
  [0, 0, 0],
  [128, 0, 0],
  [0, 128, 0],
  [128, 128, 0],
  [0, 0, 128],
  [128, 0, 128],
  [0, 128, 128],
  [192, 192, 192],
  [128, 128, 128],
  [255, 0, 0],
  [0, 255, 0],
  [255, 255, 0],
  [0, 0, 255],
  [255, 0, 255],
  [0, 255, 255],
  [255, 255, 255],
];

int _ansi16Index(int r, int g, int b) {
  var best = 0;
  var bestDistance = 1 << 30;
  for (var i = 0; i < _ansi16Palette.length; i++) {
    final color = _ansi16Palette[i];
    final distance =
        (r - color[0]).abs() * (r - color[0]).abs() +
        (g - color[1]).abs() * (g - color[1]).abs() +
        (b - color[2]).abs() * (b - color[2]).abs();
    if (distance < bestDistance) {
      bestDistance = distance;
      best = i;
    }
  }
  return best;
}

/// Text emphasis levels (FR-005: "emphasis" vocabulary).
@immutable
class TuiEmphasis {
  const TuiEmphasis({
    required this.high,
    required this.medium,
    required this.low,
    required this.muted,
  });

  /// Highest emphasis — primary headings, active focus.
  final TuiColor high;

  /// Medium emphasis — secondary headings, labels.
  final TuiColor medium;

  /// Low emphasis — body text.
  final TuiColor low;

  /// Muted emphasis — hints, footnotes.
  final TuiColor muted;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiEmphasis &&
          high == other.high &&
          medium == other.medium &&
          low == other.low &&
          muted == other.muted;

  @override
  int get hashCode => Object.hash(high, medium, low, muted);
}

/// Spacing scale (FR-005: "spacing" vocabulary).
@immutable
class TuiSpacing {
  const TuiSpacing({
    required this.xxs,
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
  });

  final int xxs; // 0
  final int xs; // 1
  final int sm; // 2
  final int md; // 4
  final int lg; // 8
  final int xl; // 16

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiSpacing &&
          xxs == other.xxs &&
          xs == other.xs &&
          sm == other.sm &&
          md == other.md &&
          lg == other.lg &&
          xl == other.xl;

  @override
  int get hashCode => Object.hash(xxs, xs, sm, md, lg, xl);
}

/// Status semantics (FR-005: "status semantics" vocabulary).
@immutable
class TuiStatusColors {
  const TuiStatusColors({
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
  });

  final TuiColor success;
  final TuiColor warning;
  final TuiColor error;
  final TuiColor info;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiStatusColors &&
          success == other.success &&
          warning == other.warning &&
          error == other.error &&
          info == other.info;

  @override
  int get hashCode => Object.hash(success, warning, error, info);
}

/// The shared TUI theme vocabulary (FR-005).
///
/// A [ZuraffaTuiTheme] bundles:
/// * [primary] / [secondary] / [accent] brand colors,
/// * [emphasis] — text emphasis levels,
/// * [spacing] — spacing scale,
/// * [status] — success/warning/error/info semantic colors.
///
/// Every Zuraffa TUI uses the same token set so screens built from the
/// standard widget library look consistent across apps (SC-003).
@immutable
class ZuraffaTuiTheme {
  const ZuraffaTuiTheme({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.background,
    required this.emphasis,
    required this.spacing,
    required this.status,
  });

  /// Brand primary color.
  final TuiColor primary;

  /// Brand secondary color.
  final TuiColor secondary;

  /// Accent / highlight color (selections, focus rings).
  final TuiColor accent;

  /// Default background.
  final TuiColor background;

  /// Text emphasis levels.
  final TuiEmphasis emphasis;

  /// Spacing scale.
  final TuiSpacing spacing;

  /// Status semantic colors.
  final TuiStatusColors status;

  /// The canonical default theme shipped with every Zuraffa TUI.
  ///
  /// Apps MAY construct a custom [ZuraffaTuiTheme] for branding, but the
  /// token set is fixed (FR-005). The defaults follow GitHub's dark-theme
  /// palette so Zuraffa TUIs feel familiar to terminal users.
  factory ZuraffaTuiTheme.defaultTheme() => const ZuraffaTuiTheme(
    primary: TuiColor('#58a6ff', '#0d1117', bold: true),
    secondary: TuiColor('#79c0ff', '#0d1117'),
    accent: TuiColor('#1f6feb', '#0d1117', bold: true),
    background: TuiColor('#c9d1d9', '#0d1117'),
    emphasis: TuiEmphasis(
      high: TuiColor('#f0f6fc', '#0d1117', bold: true),
      medium: TuiColor('#c9d1d9', '#0d1117'),
      low: TuiColor('#8b949e', '#0d1117'),
      muted: TuiColor('#484f58', '#0d1117', italic: true),
    ),
    spacing: TuiSpacing(xxs: 0, xs: 1, sm: 2, md: 4, lg: 8, xl: 16),
    status: TuiStatusColors(
      success: TuiColor('#3fb950', '#0d1117', bold: true),
      warning: TuiColor('#d29922', '#0d1117', bold: true),
      error: TuiColor('#f85149', '#0d1117', bold: true),
      info: TuiColor('#58a6ff', '#0d1117'),
    ),
  );

  /// This theme degraded to what [capabilities] can render (issue #22).
  ///
  /// On a color-capable terminal the theme is returned unchanged. Without
  /// color (NO_COLOR / TERM=dumb), every semantic token collapses to terminal
  /// emphasis instead: headings stay bold, muted text goes dim, and selection /
  /// warning / error tokens go reverse-video so they remain distinguishable in
  /// monochrome. Glyph fallback is [TuiGlyphs.forCapabilities]'s job.
  ZuraffaTuiTheme degrade(TuiCapabilities capabilities) {
    if (capabilities.supportsColor) return this;

    TuiColor mono(
      TuiColor token, {
      bool bold = false,
      bool dim = false,
      bool reverse = false,
    }) => TuiColor(
      '',
      '',
      bold: token.bold || bold,
      italic: token.italic,
      dim: token.dim || dim,
      reverse: token.reverse || reverse,
    );

    return ZuraffaTuiTheme(
      primary: mono(primary, bold: true),
      secondary: mono(secondary),
      accent: mono(accent, reverse: true),
      background: mono(background),
      emphasis: TuiEmphasis(
        high: mono(emphasis.high, bold: true),
        medium: mono(emphasis.medium),
        low: mono(emphasis.low, dim: true),
        muted: mono(emphasis.muted, dim: true),
      ),
      spacing: spacing,
      status: TuiStatusColors(
        success: mono(status.success, bold: true),
        warning: mono(status.warning, reverse: true),
        error: mono(status.error, bold: true, reverse: true),
        info: mono(status.info, dim: true),
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ZuraffaTuiTheme &&
          runtimeType == other.runtimeType &&
          primary == other.primary &&
          secondary == other.secondary &&
          accent == other.accent &&
          background == other.background &&
          emphasis == other.emphasis &&
          spacing == other.spacing &&
          status == other.status;

  @override
  int get hashCode => Object.hash(
    primary,
    secondary,
    accent,
    background,
    emphasis,
    spacing,
    status,
  );

  @override
  String toString() => 'ZuraffaTuiTheme(primary: $primary, status: $status)';
}
