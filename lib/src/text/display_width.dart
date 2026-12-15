/// Display-width aware text helpers for terminal layout (issue #22).
///
/// A terminal is a grid of cells, not a sequence of UTF-16 code units:
/// East-Asian wide characters and most emoji occupy two cells, combining
/// marks occupy none, and ANSI escape sequences occupy none. Measuring with
/// `String.length` therefore misaligns every column that contains a CJK title
/// or an emoji.
///
/// [displayWidth] counts cells; [displayUnits] exposes the unit walker every
/// measurement is built on, so cell arithmetic elsewhere (mouse hit testing)
/// derives from this one table instead of keeping a parallel one;
/// [clip] / [pad] / [fit] / [wrap] are the layout operations built on it.
/// [clip] and [fit] never split a wide character: if it does not fit whole,
/// it is dropped.
library;

/// The number of terminal cells [text] occupies.
///
/// ANSI escape sequences, combining marks, variation selectors, zero-width
/// joiners and emoji ZWJ continuations count as zero; East-Asian wide and
/// emoji characters count as two; everything else as one.
int displayWidth(String text) {
  var width = 0;
  for (final unit in displayUnits(text)) {
    width += unit.width;
  }
  return width;
}

/// The longest prefix of [text] that fits in [width] cells.
///
/// Never splits a wide character: a 2-cell character with only 1 cell left
/// is dropped entirely. ANSI escape sequences are preserved (they are
/// zero-width) but no closing reset is appended.
String clip(String text, int width) {
  if (width <= 0) return '';
  final buffer = StringBuffer();
  var used = 0;
  for (final unit in displayUnits(text)) {
    if (used + unit.width > width) break;
    buffer.write(unit.text);
    used += unit.width;
  }
  return buffer.toString();
}

/// The longest suffix of [text] that fits in [width] cells.
///
/// The mirror of [clip] for slots that keep their tail (a right-aligned status
/// slot, a counter). Never splits a wide character: a 2-cell character with
/// only 1 cell left is dropped entirely. ANSI escape sequences are preserved
/// (they are zero-width), but no opening sequence for the kept suffix is
/// prepended.
String clipTail(String text, int width) {
  if (width <= 0) return '';
  final units = displayUnits(text).toList();
  final kept = <String>[];
  var used = 0;
  for (var i = units.length - 1; i >= 0; i--) {
    final unit = units[i];
    if (used + unit.width > width) break;
    kept.add(unit.text);
    used += unit.width;
  }
  return kept.reversed.join();
}

/// Pads [text] to [width] cells with [fill], clipping it when it is longer.
///
/// The fill character is assumed to be one cell wide (the space default is).
String pad(String text, int width, {String fill = ' '}) {
  if (width <= 0) return '';
  final clipped = clip(text, width);
  final remaining = width - displayWidth(clipped);
  if (remaining <= 0) return clipped;
  return '$clipped${fill * remaining}';
}

/// Fits [text] into exactly [width] cells: pads when short, clips when long.
///
/// The result is [width] cells wide unless a wide character had to be
/// dropped at the clipping boundary, in which case the gap is padded.
String fit(String text, int width) => pad(text, width);

/// Greedy word wrap at [width] cells.
///
/// Breaks at spaces when possible and hard-wraps words longer than [width].
/// Every returned line satisfies `displayWidth(line) <= width` for
/// `width >= 2`, and wide characters are never split. At `width == 1` a wide
/// character cannot fit at all and is emitted alone on its own line.
List<String> wrap(String text, int width) {
  if (text.isEmpty) return const [];
  if (width <= 0) return [text];

  final lines = <String>[];
  for (final paragraph in text.split('\n')) {
    if (paragraph.isEmpty) {
      lines.add('');
      continue;
    }

    var remaining = paragraph;
    while (remaining.isNotEmpty) {
      if (displayWidth(remaining) <= width) {
        lines.add(remaining);
        break;
      }

      final prefix = clip(remaining, width);
      if (prefix.isEmpty) {
        // A single wide character wider than the whole line: emit it alone
        // rather than looping forever on an empty prefix.
        final rune = remaining.runes.first;
        final char = String.fromCharCode(rune);
        lines.add(char);
        remaining = remaining.substring(char.length);
        continue;
      }

      final nextIsSpace =
          remaining.length > prefix.length &&
          remaining.codeUnitAt(prefix.length) == 0x20;
      final lastSpace = prefix.lastIndexOf(' ');
      final line = (!nextIsSpace && lastSpace > 0)
          ? prefix.substring(0, lastSpace)
          : prefix;

      lines.add(line);
      remaining = remaining
          .substring(line.length)
          .replaceFirst(RegExp(r'^\s+'), '');
    }
  }
  return lines;
}

/// One display unit: the text it contributes and the cells it occupies.
class DisplayUnit {
  const DisplayUnit(this.text, this.width);

  /// The source text of this unit (a rune, a grapheme continuation, or an
  /// ANSI escape sequence).
  final String text;

  /// The terminal cells this unit paints.
  final int width;
}

/// Splits [text] into display units, folding zero-width characters into the
/// preceding cluster (combining marks, ZWJ emoji sequences, regional-indicator
/// flag pairs) and treating ANSI escape sequences as zero-width units.
Iterable<DisplayUnit> displayUnits(String text) sync* {
  var index = 0;
  var joinNext = false;
  var previousWasRegional = false;

  while (index < text.length) {
    final unit = text.codeUnitAt(index);

    // ANSI escape sequence: zero width, kept verbatim.
    if (unit == 0x1B) {
      final end = _escapeEnd(text, index);
      yield DisplayUnit(text.substring(index, end), 0);
      index = end;
      continue;
    }

    final rune = _runeAt(text, index);
    final length = rune > 0xFFFF ? 2 : 1;
    final char = text.substring(index, index + length);
    index += length;

    if (_isZeroWidth(rune)) {
      if (rune == 0x200D) joinNext = true;
      yield DisplayUnit(char, 0);
      continue;
    }

    if (_isRegionalIndicator(rune)) {
      if (previousWasRegional) {
        previousWasRegional = false;
        yield DisplayUnit(char, 0);
        continue;
      }
      previousWasRegional = true;
      yield DisplayUnit(char, 2);
      continue;
    }
    previousWasRegional = false;

    if (joinNext) {
      joinNext = false;
      yield DisplayUnit(char, 0);
      continue;
    }

    yield DisplayUnit(char, _isWide(rune) ? 2 : 1);
  }
}

/// The rune starting at code-unit [index] of [text].
int _runeAt(String text, int index) {
  final unit = text.codeUnitAt(index);
  if (unit >= 0xD800 && unit <= 0xDBFF && index + 1 < text.length) {
    final low = text.codeUnitAt(index + 1);
    if (low >= 0xDC00 && low <= 0xDFFF) {
      return 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00);
    }
  }
  return unit;
}

/// The code-unit index just past the escape sequence starting at [start].
int _escapeEnd(String text, int start) {
  var index = start + 1;
  if (index >= text.length) return index;

  final next = text.codeUnitAt(index);
  // CSI: ESC [ … final byte in 0x40..0x7E.
  if (next == 0x5B) {
    index++;
    while (index < text.length) {
      final unit = text.codeUnitAt(index);
      index++;
      if (unit >= 0x40 && unit <= 0x7E) break;
    }
    return index;
  }
  // OSC: ESC ] … terminated by BEL or ST (ESC \).
  if (next == 0x5D) {
    index++;
    while (index < text.length) {
      final unit = text.codeUnitAt(index);
      if (unit == 0x07) return index + 1;
      if (unit == 0x1B &&
          index + 1 < text.length &&
          text.codeUnitAt(index + 1) == 0x5C) {
        return index + 2;
      }
      index++;
    }
    return index;
  }
  // Two-character escape (e.g. ESC ( B) or a lone ESC.
  return index + 1;
}

bool _isRegionalIndicator(int rune) => rune >= 0x1F1E6 && rune <= 0x1F1FF;

bool _isZeroWidth(int rune) {
  if (rune == 0) return true;
  // C0 / C1 controls.
  if (rune < 0x20 || (rune >= 0x7F && rune < 0xA0)) return true;
  // Skin-tone modifiers combine with the preceding emoji.
  if (rune >= 0x1F3FB && rune <= 0x1F3FF) return true;
  return _inRanges(rune, _zeroWidthRanges);
}

bool _isWide(int rune) => _inRanges(rune, _wideRanges);

bool _inRanges(int rune, List<int> ranges) {
  // Ranges are stored as inclusive [start, end] pairs, ascending.
  var low = 0;
  var high = ranges.length ~/ 2 - 1;
  while (low <= high) {
    final middle = (low + high) ~/ 2;
    final start = ranges[middle * 2];
    final end = ranges[middle * 2 + 1];
    if (rune < start) {
      high = middle - 1;
    } else if (rune > end) {
      low = middle + 1;
    } else {
      return true;
    }
  }
  return false;
}

/// Zero-width code points: combining marks, variation selectors, joiners and
/// other invisible formatting characters (a practical subset of Unicode
/// `Mn`/`Me` plus the format characters terminals never advance on).
const _zeroWidthRanges = <int>[
  0x0300, 0x036F, // Combining Diacritical Marks
  0x0483, 0x0489, // Cyrillic combining
  0x0591, 0x05BD, // Hebrew accents
  0x05BF, 0x05BF,
  0x05C1, 0x05C2,
  0x05C4, 0x05C5,
  0x05C7, 0x05C7,
  0x0610, 0x061A, // Arabic marks
  0x064B, 0x065F,
  0x0670, 0x0670,
  0x06D6, 0x06DC,
  0x06DF, 0x06E4,
  0x06E7, 0x06E8,
  0x06EA, 0x06ED,
  0x0711, 0x0711,
  0x0730, 0x074A,
  0x07A6, 0x07B0,
  0x07EB, 0x07F3,
  0x0816, 0x0819,
  0x081B, 0x0823,
  0x0825, 0x0827,
  0x0829, 0x082D,
  0x0859, 0x085B,
  0x08E3, 0x0902, // Indic / Devanagari marks
  0x093A, 0x093A,
  0x093C, 0x093C,
  0x0941, 0x0948,
  0x094D, 0x094D,
  0x0951, 0x0957,
  0x0962, 0x0963,
  0x0E31, 0x0E31, // Thai
  0x0E34, 0x0E3A,
  0x0E47, 0x0E4E,
  0x1AB0, 0x1AFF, // Combining Diacritical Marks Extended
  0x1DC0, 0x1DFF, // Combining Diacritical Marks Supplement
  0x200B, 0x200F, // Zero-width space / joiners / bidi marks
  0x2028, 0x202E, // Line/paragraph separators, bidi overrides
  0x2060, 0x2064, // Word joiner and invisible operators
  0x20D0, 0x20FF, // Combining Diacritical Marks for Symbols
  0xFE00, 0xFE0F, // Variation selectors
  0xFE20, 0xFE2F, // Combining Half Marks
  0xFEFF, 0xFEFF, // Byte-order mark
  0xE0100, 0xE01EF, // Variation selectors supplement
];

/// East Asian Width `W`/`F` code point ranges (plus the emoji that terminals
/// render two cells wide).
const _wideRanges = <int>[
  0x1100, 0x115F, // Hangul Jamo initial consonants
  0x231A, 0x231B,
  0x2329, 0x232A,
  0x23E9, 0x23EC,
  0x23F0, 0x23F0,
  0x23F3, 0x23F3,
  0x25FD, 0x25FE,
  0x2614, 0x2615,
  0x2648, 0x2653,
  0x267F, 0x267F,
  0x2693, 0x2693,
  0x26A1, 0x26A1,
  0x26AA, 0x26AB,
  0x26BD, 0x26BE,
  0x26C4, 0x26C5,
  0x26CE, 0x26CE,
  0x26D4, 0x26D4,
  0x26EA, 0x26EA,
  0x26F2, 0x26F3,
  0x26F5, 0x26F5,
  0x26FA, 0x26FA,
  0x26FD, 0x26FD,
  0x2705, 0x2705,
  0x270A, 0x270B,
  0x2728, 0x2728,
  0x274C, 0x274C,
  0x274E, 0x274E,
  0x2753, 0x2755,
  0x2757, 0x2757,
  0x2795, 0x2797,
  0x27B0, 0x27B0,
  0x27BF, 0x27BF,
  0x2B1B, 0x2B1C,
  0x2B50, 0x2B50,
  0x2B55, 0x2B55,
  0x2E80, 0x2E99, // CJK Radicals Supplement
  0x2E9B, 0x2EF3,
  0x2F00, 0x2FD5, // Kangxi Radicals
  0x2FF0, 0x2FFB, // Ideographic Description Characters
  0x3000, 0x303E, // CJK Symbols and Punctuation
  0x3041, 0x3096, // Hiragana
  0x3099, 0x30FF, // Katakana
  0x3105, 0x312D, // Bopomofo
  0x3131, 0x318E, // Hangul Compatibility Jamo
  0x3190, 0x31BA, // Kanbun / Bopomofo Extended
  0x31C0, 0x31E3, // CJK Strokes
  0x31F0, 0x321E, // Katakana Phonetic Extensions
  0x3220, 0x3247, // Enclosed CJK Letters and Months
  0x3250, 0x32FE,
  0x3300, 0x4DBF, // CJK Compatibility, Extension A
  0x4E00, 0xA48C, // CJK Unified Ideographs, Yi
  0xA490, 0xA4C6, // Yi Radicals
  0xA960, 0xA97C, // Hangul Jamo Extended-A
  0xAC00, 0xD7A3, // Hangul Syllables
  0xF900, 0xFAFF, // CJK Compatibility Ideographs
  0xFE10, 0xFE19, // Vertical forms
  0xFE30, 0xFE52, // CJK Compatibility Forms
  0xFE54, 0xFE66,
  0xFE68, 0xFE6B,
  0xFF01, 0xFF60, // Fullwidth Forms
  0xFFE0, 0xFFE6,
  0x16FE0, 0x16FE4,
  0x17000, 0x187F7, // Tangut
  0x18800, 0x18CD5,
  0x1B000, 0x1B152, // Kana Supplement
  0x1B164, 0x1B167,
  0x1B170, 0x1B2FB,
  0x1F004, 0x1F004,
  0x1F0CF, 0x1F0CF,
  0x1F18E, 0x1F18E,
  0x1F191, 0x1F19A,
  0x1F200, 0x1F320, // Enclosed Ideographic Supplement / emoji
  0x1F32D, 0x1F335,
  0x1F337, 0x1F37C,
  0x1F37E, 0x1F393,
  0x1F3A0, 0x1F3CA,
  0x1F3CF, 0x1F3D3,
  0x1F3E0, 0x1F3F0,
  0x1F3F4, 0x1F3F4,
  0x1F3F8, 0x1F43E,
  0x1F440, 0x1F440,
  0x1F442, 0x1F4FC,
  0x1F4FF, 0x1F53D,
  0x1F54B, 0x1F54E,
  0x1F550, 0x1F567,
  0x1F57A, 0x1F57A,
  0x1F595, 0x1F596,
  0x1F5A4, 0x1F5A4,
  0x1F5FB, 0x1F64F,
  0x1F680, 0x1F6C5,
  0x1F6CC, 0x1F6CC,
  0x1F6D0, 0x1F6D2,
  0x1F6D5, 0x1F6D7,
  0x1F6EB, 0x1F6EC,
  0x1F6F4, 0x1F6FC,
  0x1F7E0, 0x1F7EB,
  0x1F90C, 0x1F93A,
  0x1F93C, 0x1F945,
  0x1F947, 0x1F9FF,
  0x1FA70, 0x1FAFF,
  0x20000, 0x3FFFD, // CJK Extension B and beyond
];
