/// Glyph vocabulary with an ASCII fallback (issue #22).
///
/// The package renders a small set of non-ASCII glyphs (check marks,
/// pointers, progress blocks). [TuiGlyphs.unicode] is the rich set and
/// [TuiGlyphs.ascii] is the terminal-safe equivalent; [forCapabilities] picks
/// one from a [TuiCapabilities] value, and [toAscii] rewrites any text that
/// carries the rich glyphs into ASCII without touching user content.
library;

import 'package:meta/meta.dart';

import 'capabilities.dart';

/// The glyph vocabulary shared by widgets and screens.
@immutable
class TuiGlyphs {
  const TuiGlyphs({
    required this.check,
    required this.cross,
    required this.pointer,
    required this.bullet,
    required this.ellipsis,
    required this.arrowRight,
    required this.arrowLeft,
    required this.arrowUp,
    required this.arrowDown,
    required this.warning,
    required this.info,
    required this.barFull,
    required this.barEmpty,
    required this.separator,
    required this.vline,
  });

  /// Success / done marker.
  final String check;

  /// Failure / error marker.
  final String cross;

  /// Selection pointer in a list.
  final String pointer;

  /// List bullet.
  final String bullet;

  /// Truncation marker.
  final String ellipsis;

  /// Right arrow (navigation, flow).
  final String arrowRight;

  /// Left arrow.
  final String arrowLeft;

  /// Up arrow.
  final String arrowUp;

  /// Down arrow.
  final String arrowDown;

  /// Warning marker.
  final String warning;

  /// Informational marker.
  final String info;

  /// Filled progress cell.
  final String barFull;

  /// Empty progress cell.
  final String barEmpty;

  /// Horizontal rule.
  final String separator;

  /// Vertical rule.
  final String vline;

  /// Every glyph in this set (used to prove the ASCII set is ASCII).
  List<String> get values => [
    check,
    cross,
    pointer,
    bullet,
    ellipsis,
    arrowRight,
    arrowLeft,
    arrowUp,
    arrowDown,
    warning,
    info,
    barFull,
    barEmpty,
    separator,
    vline,
  ];

  /// The rich Unicode glyph set.
  static const TuiGlyphs unicode = TuiGlyphs(
    check: '✓',
    cross: '✗',
    pointer: '▸',
    bullet: '•',
    ellipsis: '…',
    arrowRight: '→',
    arrowLeft: '←',
    arrowUp: '↑',
    arrowDown: '↓',
    warning: '⚠',
    info: 'ℹ',
    barFull: '█',
    barEmpty: '░',
    separator: '─',
    vline: '│',
  );

  /// The terminal-safe ASCII glyph set.
  static const TuiGlyphs ascii = TuiGlyphs(
    check: 'OK',
    cross: 'X',
    pointer: '>',
    bullet: '*',
    ellipsis: '...',
    arrowRight: '->',
    arrowLeft: '<-',
    arrowUp: '^',
    arrowDown: 'v',
    warning: '!',
    info: 'i',
    barFull: '#',
    barEmpty: '-',
    separator: '-',
    vline: '|',
  );

  /// The glyph set matching [capabilities].
  static TuiGlyphs forCapabilities(TuiCapabilities capabilities) =>
      capabilities.unicode ? unicode : ascii;

  /// ASCII fallbacks for every non-ASCII glyph the package renders.
  static const Map<String, String> asciiFallbacks = {
    // TuiGlyphs.unicode
    '✓': 'OK',
    '✗': 'X',
    '▸': '>',
    '•': '*',
    '…': '...',
    '→': '->',
    '←': '<-',
    '↑': '^',
    '↓': 'v',
    '⚠': '!',
    'ℹ': 'i',
    '█': '#',
    '░': '-',
    '─': '-',
    '│': '|',
    // Progress-bar shading variants.
    '▓': '#',
    '▒': '#',
    '▉': '#',
    '▊': '#',
    '▋': '#',
    '▌': '#',
    '▍': '#',
    '▎': '#',
    '▏': '#',
    // Status glyphs apps commonly render.
    '✔': 'OK',
    '✘': 'X',
    '❯': '>',
    '●': '*',
    '○': 'o',
    '◆': '*',
    '◇': '<>',
    '⏵': '>',
    '⏸': '||',
    '⏹': '[]',
    '↳': '->',
    '↺': '<-',
  };

  /// Rewrites the package's rich glyphs in [text] to their ASCII fallbacks.
  ///
  /// Only known glyphs are replaced: user content (CJK titles, emoji the
  /// user typed) is left untouched, because it is not a glyph the package
  /// renders.
  static String toAscii(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(asciiFallbacks[char] ?? char);
    }
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiGlyphs && _listEquals(values, other.values);

  @override
  int get hashCode => Object.hashAll(values);

  @override
  String toString() => 'TuiGlyphs(${values.join(' ')})';
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
