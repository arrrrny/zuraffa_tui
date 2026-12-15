import 'package:test/test.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';
import 'package:zuraffa_tui/src/terminal/glyphs.dart';

bool _isAscii(String text) => text.runes.every((rune) => rune < 0x80);

void main() {
  group('TuiGlyphs (issue #22)', () {
    test('the ASCII set renders only ASCII', () {
      for (final glyph in TuiGlyphs.ascii.values) {
        expect(_isAscii(glyph), isTrue, reason: 'not ASCII: $glyph');
      }
    });

    test('every unicode glyph has an ASCII fallback', () {
      for (final glyph in TuiGlyphs.unicode.values) {
        expect(
          _isAscii(TuiGlyphs.toAscii(glyph)),
          isTrue,
          reason: 'no ASCII fallback for "$glyph"',
        );
      }
    });

    test('the check and pointer fallbacks match the issue', () {
      expect(TuiGlyphs.ascii.check, 'OK');
      expect(TuiGlyphs.ascii.pointer, '>');
      expect(TuiGlyphs.unicode.check, '✓');
      expect(TuiGlyphs.unicode.pointer, '▸');
    });

    test('forCapabilities picks the ASCII set when unicode is unsupported', () {
      final caps = TuiCapabilities.detect({'TERM': 'xterm', 'LANG': 'C'});
      expect(TuiGlyphs.forCapabilities(caps), same(TuiGlyphs.ascii));
    });

    test('forCapabilities keeps the unicode set on a UTF-8 terminal', () {
      final caps = TuiCapabilities.detect({
        'TERM': 'xterm',
        'LANG': 'en_US.UTF-8',
      });
      expect(TuiGlyphs.forCapabilities(caps), same(TuiGlyphs.unicode));
    });

    test('toAscii replaces every non-ASCII glyph the package renders', () {
      // The progress bar is the one widget that renders raw block glyphs.
      expect(TuiGlyphs.toAscii('█'), '#');
      expect(TuiGlyphs.toAscii('░'), '-');
    });

    test('toAscii keeps user content such as CJK titles intact', () {
      expect(TuiGlyphs.toAscii('Task 界 ✓'), 'Task 界 OK');
    });

    test('toAscii is idempotent on plain ASCII', () {
      expect(TuiGlyphs.toAscii('plain > text'), 'plain > text');
    });
  });
}
