import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';
import 'package:zuraffa_tui/src/widgets/progress.dart';

void main() {
  group('Progress glyph fallback (issue #22)', () {
    test('ASCII capabilities replace the block glyphs', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 3),
      );
      addTearDown(tester.dispose);
      final caps = TuiCapabilities.detect({'TERM': 'xterm', 'LANG': 'C'});

      await tester.pumpComponent(
        nocterm.Center(
          child: Progress(value: 0.5, width: 10, capabilities: caps),
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text.contains('█'), isFalse);
      expect(text.contains('░'), isFalse);
      expect(text.runes.every((rune) => rune < 0x80), isTrue);
    });

    test('unicode capabilities keep the block glyphs', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 3),
      );
      addTearDown(tester.dispose);
      final caps = TuiCapabilities.detect({
        'TERM': 'xterm',
        'LANG': 'en_US.UTF-8',
      });

      await tester.pumpComponent(
        nocterm.Center(
          child: Progress(value: 0.5, width: 10, capabilities: caps),
        ),
      );
      await tester.pump();

      expect(tester.terminalState.getText(), contains('█'));
    });
  });
}
