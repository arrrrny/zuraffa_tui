/// Terminal capability detection for Zuraffa TUIs (issue #22).
///
/// Terminals differ in what they can render: color depth, Unicode glyphs,
/// mouse tracking and OSC 8 hyperlinks. [TuiCapabilities.detect] reads that
/// from the process environment once, and the theme / glyph / width helpers
/// degrade to the detected level instead of assuming a fully capable
/// terminal.
library;

import 'dart:io' show Platform;

import 'package:meta/meta.dart';

/// How many colors the terminal can render.
enum TuiColorDepth {
  /// 24-bit color (`COLORTERM=truecolor` / `24bit`).
  trueColor(24),

  /// 256-color palette (`TERM=*-256color`).
  ansi256(8),

  /// The classic 16 ANSI colors.
  ansi16(4),

  /// No color at all (`NO_COLOR`, `TERM=dumb`, no `TERM`).
  none(0);

  const TuiColorDepth(this.bits);

  /// Bits per channel the depth is equivalent to (informational).
  final int bits;

  /// Whether this depth renders any color.
  bool get supportsColor => this != TuiColorDepth.none;
}

/// What the current terminal can render (issue #22).
///
/// Detected once from the environment with [TuiCapabilities.detect] and
/// threaded into the theme ([ZuraffaTuiTheme.degrade]), the glyph set
/// (`TuiGlyphs.forCapabilities`) and the width-aware layout helpers.
@immutable
class TuiCapabilities {
  const TuiCapabilities({
    this.color = TuiColorDepth.ansi16,
    this.unicode = true,
    this.mouse = false,
    this.osc8 = false,
  });

  /// The color depth the terminal supports.
  final TuiColorDepth color;

  /// Whether the terminal can render non-ASCII (Unicode) glyphs.
  final bool unicode;

  /// Whether mouse tracking is available.
  final bool mouse;

  /// Whether OSC 8 hyperlinks are supported.
  final bool osc8;

  /// Whether any color can be rendered.
  bool get supportsColor => color.supportsColor;

  /// Whether the terminal needs the ASCII fallback.
  bool get ascii => !unicode;

  /// The capabilities of the current process environment.
  static TuiCapabilities get current =>
      TuiCapabilities.detect(Platform.environment);

  /// Detects capabilities from an environment map (e.g.
  /// [Platform.environment] or a hand-built map in tests).
  ///
  /// Precedence, highest first:
  /// * `NO_COLOR` (non-empty) forces [TuiColorDepth.none] — the
  ///   <https://no-color.org> contract.
  /// * `TERM=dumb` forces no color, no Unicode, no mouse, no OSC 8.
  /// * `FORCE_COLOR` (`0`–`3`) overrides the depth the `TERM` implies.
  /// * `COLORTERM=truecolor|24bit` → [TuiColorDepth.trueColor],
  ///   `TERM=*-256color|*direct*` → [TuiColorDepth.ansi256], any other
  ///   non-empty `TERM` → [TuiColorDepth.ansi16], no `TERM` → none.
  ///
  /// Unicode follows the locale (`LC_ALL` > `LC_CTYPE` > `LANG`): a UTF-8
  /// locale keeps it, `C`/`POSIX` or any non-UTF-8 locale falls back to
  /// ASCII, and an absent locale assumes a UTF-8 terminal.
  /// `ZURAFFA_TUI_ASCII=1` forces the fallback. Mouse and OSC 8 are
  /// heuristics over `TERM` / `TERM_PROGRAM` / `VTE_VERSION`.
  factory TuiCapabilities.detect(Map<String, String> env) {
    final term = env['TERM'] ?? '';
    final dumb = term == 'dumb';
    final depth = _detectColorDepth(env, term: term, dumb: dumb);

    return TuiCapabilities(
      color: depth,
      unicode: _detectUnicode(env, dumb: dumb),
      mouse: !dumb && term.isNotEmpty,
      osc8: _detectOsc8(env, dumb: dumb),
    );
  }

  static TuiColorDepth _detectColorDepth(
    Map<String, String> env, {
    required String term,
    required bool dumb,
  }) {
    if ((env['NO_COLOR'] ?? '').isNotEmpty || dumb) {
      return TuiColorDepth.none;
    }

    final forced = int.tryParse(env['FORCE_COLOR'] ?? '');
    if (forced != null) {
      return switch (forced) {
        <= 0 => TuiColorDepth.none,
        1 => TuiColorDepth.ansi16,
        2 => TuiColorDepth.ansi256,
        _ => TuiColorDepth.trueColor,
      };
    }

    final colorTerm = (env['COLORTERM'] ?? '').toLowerCase();
    if (colorTerm.contains('truecolor') || colorTerm.contains('24bit')) {
      return TuiColorDepth.trueColor;
    }
    if (term.contains('256color') || term.contains('direct')) {
      return TuiColorDepth.ansi256;
    }
    return term.isEmpty ? TuiColorDepth.none : TuiColorDepth.ansi16;
  }

  static bool _detectUnicode(Map<String, String> env, {required bool dumb}) {
    if (dumb) return false;
    if (_isTruthy(env['ZURAFFA_TUI_ASCII'])) return false;

    final locale = env['LC_ALL'] ?? env['LC_CTYPE'] ?? env['LANG'];
    // No locale information at all: assume the terminal is UTF-8 capable.
    if (locale == null || locale.isEmpty) return true;

    final normalized = locale.toUpperCase();
    if (normalized.contains('UTF-8') || normalized.contains('UTF8')) {
      return true;
    }
    // `C`/`POSIX` or an explicit legacy encoding cannot render the glyphs.
    return false;
  }

  static bool _detectOsc8(Map<String, String> env, {required bool dumb}) {
    if (dumb) return false;
    if (env['VTE_VERSION'] != null) return true;

    final program = (env['TERM_PROGRAM'] ?? '').toLowerCase();
    const hyperlinkPrograms = {
      'iterm.app',
      'wezterm',
      'vscode',
      'hyper',
      'kitty',
      'ghostty',
      'terminology',
      'tabby',
    };
    if (hyperlinkPrograms.contains(program)) return true;

    final term = (env['TERM'] ?? '').toLowerCase();
    for (final name in const [
      'kitty',
      'wezterm',
      'ghostty',
      'foot',
      'contour',
    ]) {
      if (term.contains(name)) return true;
    }
    return false;
  }

  static bool _isTruthy(String? value) {
    if (value == null) return false;
    final normalized = value.toLowerCase();
    return normalized.isNotEmpty &&
        normalized != '0' &&
        normalized != 'false' &&
        normalized != 'no';
  }

  /// A copy with the given fields replaced.
  TuiCapabilities copyWith({
    TuiColorDepth? color,
    bool? unicode,
    bool? mouse,
    bool? osc8,
  }) => TuiCapabilities(
    color: color ?? this.color,
    unicode: unicode ?? this.unicode,
    mouse: mouse ?? this.mouse,
    osc8: osc8 ?? this.osc8,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiCapabilities &&
          color == other.color &&
          unicode == other.unicode &&
          mouse == other.mouse &&
          osc8 == other.osc8;

  @override
  int get hashCode => Object.hash(color, unicode, mouse, osc8);

  @override
  String toString() =>
      'TuiCapabilities(color: ${color.name}, unicode: $unicode, '
      'mouse: $mouse, osc8: $osc8)';
}
