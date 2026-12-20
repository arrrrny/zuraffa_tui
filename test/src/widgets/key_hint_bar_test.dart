import 'package:nocterm_plus/nocterm.dart';
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/input/context_key_hints.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';
import 'package:zuraffa_tui/src/widgets/key_hint_bar.dart';

import '../../helpers/tui_harness.dart';

const _trueColor = TuiCapabilities(color: TuiColorDepth.trueColor);

ZuraffaTuiTheme get _theme => ZuraffaTuiThemeDefaults.defaultTheme();

List<KeyHintEntry> get _manyHints => <KeyHintEntry>[
  for (var i = 1; i <= 12; i++) KeyHintEntry('k$i', 'command-$i'),
];

void main() {
  final hints = <KeyHintEntry>[
    const KeyHintEntry('a', 'assign'),
    const KeyHintEntry('/', 'filter'),
    const KeyHintEntry('q', 'quit'),
  ];

  for (final width in <int>[40, 80, 200]) {
    group('KeyHintBar at $width columns', () {
      late TuiHarness harness;

      setUp(() {
        harness = TuiHarness(size: Size(width.toDouble(), 1));
      });

      tearDown(() => harness.dispose());

      test('renders hints as bracketed keys plus labels', () async {
        await harness.mount(
          KeyHintBar(hints: hints, theme: _theme, capabilities: _trueColor),
        );

        expect(harness.lastFrameText, '[a] assign  [/] filter  [q] quit');
      });

      test('clips from the right with an overflow marker', () async {
        await harness.mount(
          KeyHintBar(
            hints: _manyHints,
            theme: _theme,
            capabilities: _trueColor,
          ),
        );

        final lines = harness.lastFrameText.split('\n');
        expect(lines, hasLength(1));
        final line = lines.single;
        expect(line.length, lessThanOrEqualTo(width));

        // 12 entries are 190 cells wide: only a 200-column bar fits them all.
        if (width < 190) {
          expect(line, contains('…'));
          expect(line, endsWith('…'));
        } else {
          expect(line, isNot(contains('…')));
          expect(line, contains('command-12'));
        }
      });
    });
  }

  group('KeyHintBar details', () {
    late TuiHarness harness;

    setUp(() {
      harness = TuiHarness(size: const Size(40, 1));
    });

    tearDown(() => harness.dispose());

    test('uses the ASCII overflow marker without unicode', () async {
      final caps = TuiCapabilities(
        color: TuiColorDepth.trueColor,
        unicode: false,
      );
      await harness.mount(
        KeyHintBar(hints: _manyHints, theme: _theme, capabilities: caps),
      );

      final line = harness.lastFrameText;
      expect(line, contains('...'));
      expect(line, isNot(contains('…')));
      expect(line.length, lessThanOrEqualTo(40));
    });

    test('honours a custom separator and overflow marker', () async {
      await harness.mount(
        KeyHintBar(
          hints: hints,
          separator: ' | ',
          overflowMarker: '+',
          theme: _theme,
          capabilities: _trueColor,
        ),
      );

      expect(harness.lastFrameText, '[a] assign | [/] filter | [q] quit');
    });

    test('reflects the active overlay bindings', () async {
      const context = ContextKeyHints(
        screen: {'j': 'task.next', 'q': 'app.quit'},
        overlay: {'q': 'menu.close', 'enter': 'menu.choose'},
        labels: {
          'task.next': 'next',
          'app.quit': 'quit',
          'menu.close': 'close menu',
          'menu.choose': 'choose',
        },
      );

      await harness.mount(
        KeyHintBar(
          hints: context.entries(),
          theme: _theme,
          capabilities: _trueColor,
        ),
      );

      final line = harness.lastFrameText;
      expect(line, contains('[q] close menu'));
      expect(line, isNot(contains('[q] quit')));
      expect(line, contains('[enter] choose'));
      expect(line, contains('[j] next'));
    });
  });
}
