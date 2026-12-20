import 'package:test/test.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';

void main() {
  group('theme degradation (issue #22)', () {
    test('NO_COLOR renders without ANSI color and keeps emphasis', () {
      final caps = TuiCapabilities.detect({
        'NO_COLOR': '1',
        'TERM': 'xterm-256color',
      });
      final theme = ZuraffaTuiThemeDefaults.defaultTheme().degrade(caps);
      final rendered = theme.primary.apply('title', caps);

      expect(rendered, isNot(contains('\x1b[38')));
      expect(rendered, isNot(contains('\x1b[48')));
      expect(rendered, contains('\x1b[1m')); // bold survives
      expect(rendered, contains('title'));
    });

    test('semantic tokens collapse to bold/dim/reverse without color', () {
      final caps = TuiCapabilities.detect({'NO_COLOR': '1'});
      final theme = ZuraffaTuiThemeDefaults.defaultTheme().degrade(caps);

      expect(theme.primary.fg, isEmpty);
      expect(theme.primary.bold, isTrue);
      expect(theme.accent.reverse, isTrue);
      expect(theme.emphasis.high.bold, isTrue);
      expect(theme.emphasis.low.dim, isTrue);
      expect(theme.emphasis.muted.dim, isTrue);
      expect(theme.status.warning.reverse, isTrue);
    });

    test('a colorful terminal keeps the color tokens', () {
      final caps = TuiCapabilities.detect({'TERM': 'xterm-256color'});
      final theme = ZuraffaTuiThemeDefaults.defaultTheme().degrade(caps);
      expect(theme.primary.fg, isNotEmpty);
    });

    test('truecolor emits 24-bit SGR', () {
      final caps = TuiCapabilities.detect({
        'TERM': 'xterm',
        'COLORTERM': 'truecolor',
      });
      expect(
        const TuiColor(fg: '#ff0000', bg: '#0000ff').toAnsi(caps),
        contains('\x1b[38;2;255;0;0m'),
      );
      expect(
        const TuiColor(fg: '#ff0000', bg: '#0000ff').toAnsi(caps),
        contains('\x1b[48;2;0;0;255m'),
      );
    });

    test('ansi256 emits a 256-color SGR', () {
      final caps = TuiCapabilities.detect({'TERM': 'xterm-256color'});
      final ansi = const TuiColor(fg: '#ff0000', bg: '').toAnsi(caps);
      expect(ansi, contains('\x1b[38;5;'));
    });

    test('ansi16 emits a basic SGR', () {
      final caps = TuiCapabilities.detect({'TERM': 'xterm'});
      final ansi = const TuiColor(fg: '#ff0000', bg: '').toAnsi(caps);
      expect(ansi, matches(RegExp(r'\x1b\[(9[0-7]|3[0-7])m')));
    });

    test('ansi256 gray indices stay inside the palette', () {
      final caps = TuiCapabilities.detect({'TERM': 'xterm-256color'});
      for (final hex in ['#f3f3f3', '#f5f5f5', '#f8f8f8', '#ffffff']) {
        final ansi = TuiColor(fg: hex, bg: '').toAnsi(caps);
        final match = RegExp(r'\x1b\[38;5;(\d+)m').firstMatch(ansi);
        expect(match, isNotNull, reason: hex);
        final index = int.parse(match!.group(1)!);
        expect(index, inInclusiveRange(0, 255), reason: hex);
      }
    });

    test('TuiColor keeps dim and reverse in equality', () {
      const a = TuiColor(fg: '', bg: '', dim: true);
      const b = TuiColor(fg: '', bg: '', dim: true);
      const c = TuiColor(fg: '', bg: '', reverse: true);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(equals(c)));
    });
  });
}
