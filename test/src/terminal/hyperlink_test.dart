import 'package:test/test.dart';

import 'package:zuraffa_tui/src/terminal/hyperlink.dart';
import 'package:zuraffa_tui/src/terminal/terminal_capabilities.dart';

const _supported = TerminalCapabilities(hyperlinks: true, clipboard: true);
const _unsupported = TerminalCapabilities(hyperlinks: false, clipboard: false);

/// OSC 8 hyperlink rendering (issue #21).
void main() {
  group('osc8 (issue #21)', () {
    test('emits open / text / close when the terminal supports it', () {
      expect(
        osc8(
          'https://github.com/arrrrny/forklift/pull/1',
          'PR #1',
          capabilities: _supported,
        ),
        '\x1b]8;;https://github.com/arrrrny/forklift/pull/1\x1b\\PR #1'
        '\x1b]8;;\x1b\\',
      );
    });

    test('falls back to the URL as plain text when unsupported', () {
      expect(
        osc8('https://example.com/a', 'a link', capabilities: _unsupported),
        'https://example.com/a',
      );
    });

    test('strips control characters so a URL cannot inject its own OSC', () {
      expect(
        osc8(
          'https://example.com/\x1b]52;c;evil\x07',
          'x',
          capabilities: _supported,
        ),
        '\x1b]8;;https://example.com/]52;c;evil\x1b\\x\x1b]8;;\x1b\\',
      );
      expect(
        osc8('https://example.com/\n', 'x', capabilities: _unsupported),
        'https://example.com/',
      );
    });

    test('strips C1 controls (8-bit ST) as well', () {
      expect(
        osc8('https://example.com/\u009c', 'x\u0085', capabilities: _supported),
        '\x1b]8;;https://example.com/\x1b\\x\x1b]8;;\x1b\\',
      );
    });
  });
}
