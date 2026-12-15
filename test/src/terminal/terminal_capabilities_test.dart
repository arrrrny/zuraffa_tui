import 'package:test/test.dart';

import 'package:zuraffa_tui/src/terminal/terminal_capabilities.dart';

/// Capability detection for the OSC 8 / OSC 52 helpers (issue #21).
///
/// Every case injects the environment map and the TTY flag, so the tests
/// describe the heuristic itself and never depend on the host terminal.
void main() {
  group('TerminalCapabilities.detect (issue #21)', () {
    TerminalCapabilities detect(
      Map<String, String> environment, {
      bool isTty = true,
    }) => TerminalCapabilities.detect(environment: environment, isTty: isTty);

    test('is conservative on an unknown terminal', () {
      final caps = detect({'TERM': 'dumb'});
      expect(caps.hyperlinks, isFalse);
      expect(caps.clipboard, isFalse);
    });

    test('non-TTY output supports neither', () {
      final caps = detect({
        'TERM_PROGRAM': 'iTerm.app',
        'TERM': 'xterm-256color',
      }, isTty: false);
      expect(caps.hyperlinks, isFalse);
      expect(caps.clipboard, isFalse);
    });

    test('iTerm2 reports hyperlinks and the OSC 52 clipboard', () {
      final caps = detect({
        'TERM_PROGRAM': 'iTerm.app',
        'TERM': 'xterm-256color',
      });
      expect(caps.hyperlinks, isTrue);
      expect(caps.clipboard, isTrue);
    });

    test('a bare xterm-256color keeps OSC 52 but is no hyperlink terminal', () {
      final caps = detect({'TERM': 'xterm-256color'});
      expect(caps.hyperlinks, isFalse);
      expect(caps.clipboard, isTrue);
    });

    test('kitty-style TERM values imply hyperlink support', () {
      final caps = detect({'TERM': 'xterm-kitty'});
      expect(caps.hyperlinks, isTrue);
    });

    test('Windows Terminal (WT_SESSION) supports both', () {
      final caps = detect({'TERM': 'xterm-256color', 'WT_SESSION': 'abc'});
      expect(caps.hyperlinks, isTrue);
      expect(caps.clipboard, isTrue);
    });

    test('VTE terminals support hyperlinks only from a modern VTE', () {
      expect(
        detect({'TERM': 'xterm-256color', 'VTE_VERSION': '4000'}).hyperlinks,
        isFalse,
      );
      expect(
        detect({'TERM': 'xterm-256color', 'VTE_VERSION': '5200'}).hyperlinks,
        isTrue,
      );
    });

    test('Apple Terminal is not advertised as OSC 52-capable', () {
      final caps = detect({
        'TERM_PROGRAM': 'Apple_Terminal',
        'TERM': 'xterm-256color',
      });
      expect(caps.clipboard, isFalse);
      expect(caps.hyperlinks, isFalse);
    });

    test('tmux keeps the OSC 52 clipboard available', () {
      final caps = detect({
        'TERM': 'screen-256color',
        'TMUX': '/tmp/tmux-501/default,1,0',
      });
      expect(caps.clipboard, isTrue);
      expect(caps.hyperlinks, isFalse);
    });

    test('an explicit instance carries the values it was built with', () {
      const caps = TerminalCapabilities(hyperlinks: true, clipboard: false);
      expect(caps.hyperlinks, isTrue);
      expect(caps.clipboard, isFalse);
    });
  });
}
