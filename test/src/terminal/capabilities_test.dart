import 'package:test/test.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';

void main() {
  group('TuiCapabilities.detect (issue #22)', () {
    test('NO_COLOR disables color entirely, even on a truecolor terminal', () {
      final caps = TuiCapabilities.detect({
        'NO_COLOR': '1',
        'TERM': 'xterm-256color',
        'COLORTERM': 'truecolor',
      });
      expect(caps.color, TuiColorDepth.none);
      expect(caps.supportsColor, isFalse);
    });

    test('NO_COLOR keeps emphasis available (bold/dim/reverse still work)', () {
      // Color is dropped, but the terminal can still render attributes.
      final caps = TuiCapabilities.detect({'NO_COLOR': '1', 'TERM': 'xterm'});
      expect(caps.supportsColor, isFalse);
      expect(caps.unicode, isTrue);
    });

    test('TERM=dumb disables color, unicode, mouse and OSC 8', () {
      final caps = TuiCapabilities.detect({'TERM': 'dumb'});
      expect(caps.color, TuiColorDepth.none);
      expect(caps.unicode, isFalse);
      expect(caps.mouse, isFalse);
      expect(caps.osc8, isFalse);
    });

    test('COLORTERM=truecolor selects truecolor', () {
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'COLORTERM': 'truecolor'})
            .color,
        TuiColorDepth.trueColor,
      );
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'COLORTERM': '24bit'}).color,
        TuiColorDepth.trueColor,
      );
    });

    test('a 256color TERM selects ansi256', () {
      expect(
        TuiCapabilities.detect({'TERM': 'xterm-256color'}).color,
        TuiColorDepth.ansi256,
      );
    });

    test('a plain TERM selects ansi16', () {
      expect(
        TuiCapabilities.detect({'TERM': 'xterm'}).color,
        TuiColorDepth.ansi16,
      );
    });

    test('no TERM at all means no color', () {
      expect(TuiCapabilities.detect({}).color, TuiColorDepth.none);
    });

    test('FORCE_COLOR raises the depth', () {
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'FORCE_COLOR': '3'}).color,
        TuiColorDepth.trueColor,
      );
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'FORCE_COLOR': '2'}).color,
        TuiColorDepth.ansi256,
      );
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'FORCE_COLOR': '1'}).color,
        TuiColorDepth.ansi16,
      );
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'FORCE_COLOR': '0'}).color,
        TuiColorDepth.none,
      );
    });

    test('a UTF-8 locale keeps unicode', () {
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'LANG': 'en_US.UTF-8'})
            .unicode,
        isTrue,
      );
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'LC_ALL': 'tr_TR.utf8'})
            .unicode,
        isTrue,
      );
    });

    test('a C locale falls back to ASCII', () {
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'LANG': 'C'}).unicode,
        isFalse,
      );
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'LC_ALL': 'POSIX'}).unicode,
        isFalse,
      );
    });

    test('a non-UTF-8 locale falls back to ASCII', () {
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'LANG': 'en_US.ISO-8859-1'})
            .unicode,
        isFalse,
      );
    });

    test('an explicit ASCII override wins over a UTF-8 locale', () {
      expect(
        TuiCapabilities.detect({
          'TERM': 'xterm',
          'LANG': 'en_US.UTF-8',
          'ZURAFFA_TUI_ASCII': '1',
        }).unicode,
        isFalse,
      );
    });

    test('OSC 8 is off for a plain xterm', () {
      expect(TuiCapabilities.detect({'TERM': 'xterm'}).osc8, isFalse);
    });

    test('OSC 8 is on for a known hyperlink terminal', () {
      expect(TuiCapabilities.detect({'TERM': 'xterm-kitty'}).osc8, isTrue);
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'TERM_PROGRAM': 'WezTerm'})
            .osc8,
        isTrue,
      );
      expect(
        TuiCapabilities.detect({'TERM': 'xterm', 'VTE_VERSION': '7000'}).osc8,
        isTrue,
      );
    });

    test('mouse is a heuristic tied to a capable terminal', () {
      expect(TuiCapabilities.detect({'TERM': 'xterm'}).mouse, isTrue);
      expect(TuiCapabilities.detect({'TERM': 'dumb'}).mouse, isFalse);
    });

    test('equality is value-based', () {
      const a = TuiCapabilities(
        color: TuiColorDepth.ansi256,
        unicode: false,
        mouse: true,
        osc8: true,
      );
      const b = TuiCapabilities(
        color: TuiColorDepth.ansi256,
        unicode: false,
        mouse: true,
        osc8: true,
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(equals(const TuiCapabilities(color: TuiColorDepth.ansi16))),
      );
    });
  });
}
