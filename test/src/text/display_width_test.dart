import 'package:test/test.dart';
import 'package:zuraffa_tui/src/text/display_width.dart';

void main() {
  group('displayWidth (issue #22)', () {
    test('counts ASCII as one cell per character', () {
      expect(displayWidth('hello'), 5);
      expect(displayWidth(''), 0);
    });

    test('counts CJK characters as two cells', () {
      expect(displayWidth('界'), 2);
      expect(displayWidth('日本語'), 6);
    });

    test('counts an emoji as two cells, not as its code units', () {
      // The trap this helper exists to fix: 👍 is 2 UTF-16 code units and
      // String.length agrees, but 👨 is one code unit yet still 2 cells.
      expect('👍'.length, 2);
      expect(displayWidth('👍'), 2);
      expect(displayWidth('👨'), 2);
    });

    test('combining marks add no width', () {
      expect('e\u0301'.length, 2);
      expect(displayWidth('e\u0301'), 1);
    });

    test('ANSI escape sequences add no width', () {
      expect(displayWidth('\x1b[31mred\x1b[0m'), 3);
      expect(displayWidth('\x1b[1;38;5;196mhot\x1b[0m'), 3);
    });

    test('a ZWJ emoji sequence is one two-cell cluster', () {
      expect(displayWidth('👨\u200d👩\u200d👧'), 2);
    });

    test('a regional-indicator flag pair is two cells', () {
      expect(displayWidth('🇹🇷'), 2);
    });

    test('control characters are zero width', () {
      expect(displayWidth('a\nb\tc'), 3);
    });
  });

  group('clipTail (issue #9)', () {
    test('keeps the suffix that fits', () {
      expect(clipTail('abcdef', 3), 'def');
      expect(clipTail('abc', 5), 'abc');
      expect(clipTail('abc', 3), 'abc');
    });

    test('never splits a wide character', () {
      expect(clipTail('界界', 3), '界');
      expect(displayWidth(clipTail('界界', 3)), 2);
    });

    test('returns empty for a non-positive width', () {
      expect(clipTail('abc', 0), '');
      expect(clipTail('abc', -1), '');
    });
  });

  group('clip (issue #22)', () {
    test('keeps text that fits', () {
      expect(clip('abc', 5), 'abc');
      expect(clip('abc', 3), 'abc');
    });

    test('clips ASCII to the exact width', () {
      expect(clip('abcdef', 3), 'abc');
    });

    test('never splits a wide character', () {
      // The second 界 needs 2 cells but only 1 remains: drop it entirely.
      expect(clip('界界', 3), '界');
      expect(displayWidth(clip('界界', 3)), 2);
      expect(clip('a界', 2), 'a');
    });

    test('zero or negative width yields the empty string', () {
      expect(clip('abc', 0), '');
      expect(clip('abc', -1), '');
    });

    test('does not leave a dangling ANSI escape', () {
      expect(clip('\x1b[31mabcdef\x1b[0m', 3), '\x1b[31mabc');
    });
  });

  group('pad (issue #22)', () {
    test('pads to width using display width, not code units', () {
      expect(pad('界', 4), '界  ');
      expect(displayWidth(pad('界', 4)), 4);
    });

    test('clips when the text is longer than the width', () {
      expect(pad('abcdef', 3), 'abc');
    });

    test('accepts a custom fill character', () {
      expect(pad('ab', 4, fill: '.'), 'ab..');
    });
  });

  group('fit (issue #22)', () {
    test('always occupies exactly the requested width when possible', () {
      expect(fit('ab', 4), 'ab  ');
      expect(displayWidth(fit('界', 3)), 3);
    });

    test('never emits half a wide character', () {
      // 界 needs 2 cells, only 1 is available: render a space instead.
      expect(fit('界', 1), ' ');
      expect(displayWidth(fit('界', 1)), 1);
    });

    test('clips long content to the width', () {
      expect(fit('abcdef', 4), 'abcd');
    });
  });

  group('wrap (issue #22)', () {
    test('wraps at word boundaries', () {
      expect(wrap('the quick brown fox', 9), ['the quick', 'brown fox']);
    });

    test('hard-wraps a word longer than the width', () {
      final lines = wrap('界界界', 3);
      expect(lines.every((line) => displayWidth(line) <= 3), isTrue);
      expect(lines.join(), '界界界');
    });

    test('every wrapped line fits the width', () {
      final lines = wrap('a bb ccc dddd eeeee', 5);
      expect(lines.every((line) => displayWidth(line) <= 5), isTrue);
      expect(lines.join(' '), 'a bb ccc dddd eeeee');
    });
  });
}
