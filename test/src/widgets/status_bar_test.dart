import 'package:nocterm_plus/nocterm.dart';
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';
import 'package:zuraffa_tui/src/widgets/status_bar.dart';

import '../../helpers/tui_harness.dart';

const _trueColor = TuiCapabilities(color: TuiColorDepth.trueColor);

ZuraffaTuiTheme get _theme => ZuraffaTuiThemeDefaults.defaultTheme();

void main() {
  for (final width in <int>[40, 80, 200]) {
    group('StatusBar at $width columns', () {
      late TuiHarness harness;

      setUp(() {
        harness = TuiHarness(size: Size(width.toDouble(), 1));
      });

      tearDown(() => harness.dispose());

      test('renders all three slots on one line', () async {
        await harness.mount(
          StatusBar(
            left: const StatusItem('pool'),
            center: const StatusItem('filter: all'),
            right: const StatusItem('12 tasks', severity: TuiSeverity.success),
            theme: _theme,
            capabilities: _trueColor,
          ),
        );

        final lines = harness.lastFrameText.split('\n');
        expect(lines, hasLength(1));
        expect(lines.single, contains('pool'));
        expect(lines.single, contains('filter: all'));
        expect(lines.single, contains('12 tasks'));
      });

      test('centres the centre slot on the bar', () async {
        await harness.mount(
          StatusBar(
            left: const StatusItem('pool'),
            center: const StatusItem('filter: all'),
            right: const StatusItem('12'),
            theme: _theme,
            capabilities: _trueColor,
          ),
        );

        final line = harness.lastFrameText;
        expect(
          line.indexOf('filter: all'),
          (width - 'filter: all'.length) ~/ 2,
        );
      });

      test('clips long slots to the width instead of wrapping', () async {
        await harness.mount(
          StatusBar(
            left: StatusItem('L' * 50),
            center: StatusItem('C' * 50),
            right: StatusItem('R' * 10),
            theme: _theme,
            capabilities: _trueColor,
          ),
        );

        final lines = harness.lastFrameText.split('\n');
        expect(lines, hasLength(1));
        final line = lines.single;
        expect(line.length, lessThanOrEqualTo(width));
        expect(line, contains('L'));
        expect(line, contains('C'));
        expect(line, contains('R'));
      });

      test('clips the right slot keeping its tail', () async {
        await harness.mount(
          StatusBar(
            right: StatusItem('head${'x' * 60}TAIL'),
            theme: _theme,
            capabilities: _trueColor,
          ),
        );

        final line = harness.lastFrameText.trimRight();
        expect(line, endsWith('TAIL'));
        expect(line.length, lessThanOrEqualTo(width));
      });

      test('compact packs the centre slot against the left slot', () async {
        await harness.mount(
          StatusBar(
            left: StatusItem('L' * 10),
            center: StatusItem('C' * 10),
            right: StatusItem('R' * 5),
            compact: true,
            theme: _theme,
            capabilities: _trueColor,
          ),
        );

        final line = harness.lastFrameText;
        expect(line.indexOf('C'), 10);
        expect(line.indexOf('R'), width - 5);
      });
    });
  }

  group('StatusBar theming', () {
    late TuiHarness harness;

    setUp(() {
      harness = TuiHarness(size: const Size(80, 1));
    });

    tearDown(() => harness.dispose());

    test(
      'paints the severity color when the terminal supports color',
      () async {
        await harness.mount(
          StatusBar(
            left: const StatusItem('ok', severity: TuiSeverity.success),
            theme: _theme,
            capabilities: _trueColor,
          ),
        );

        final cell = harness.lastFrameCells[0][0];
        expect(cell.char, 'o');
        expect(cell.style.color, isNotNull);
        expect(cell.style.fontWeight, FontWeight.bold);
      },
    );

    test('degrades under NO_COLOR: no color, emphasis kept', () async {
      final caps = TuiCapabilities.detect({'NO_COLOR': '1', 'TERM': 'xterm'});
      await harness.mount(
        StatusBar(
          left: const StatusItem('ok', severity: TuiSeverity.success),
          theme: _theme,
          capabilities: caps,
        ),
      );

      final style = harness.lastFrameCells[0][0].style;
      expect(style.color, isNull);
      expect(style.fontWeight, FontWeight.bold);
    });
  });
}
