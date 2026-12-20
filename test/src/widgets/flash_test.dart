import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';
import 'package:zuraffa_tui/src/widgets/flash.dart';

import '../../helpers/tui_harness.dart';

/// The capabilities a color-capable, Unicode test terminal has.
const TuiCapabilities _colorCaps = TuiCapabilities(
  color: TuiColorDepth.trueColor,
  unicode: true,
);

/// The capabilities of a terminal without color (NO_COLOR).
const TuiCapabilities _noColorCaps = TuiCapabilities(
  color: TuiColorDepth.none,
  unicode: true,
);

/// The capabilities of an ASCII-only terminal.
const TuiCapabilities _asciiCaps = TuiCapabilities(
  color: TuiColorDepth.trueColor,
  unicode: false,
);

/// The nocterm color a [TuiColor] token paints, for style assertions.
nocterm.Color? _expectColor(TuiColor token) {
  final hex = token.fg.replaceFirst('#', '');
  if (hex.isEmpty) return null;
  return nocterm.Color(int.parse(hex, radix: 16));
}

void main() {
  group('FlashController', () {
    test('the latest message is shown; earlier ones stay queued', () {
      final controller = FlashController();
      addTearDown(controller.dispose);

      expect(controller.current, isNull);
      expect(controller.isVisible, isFalse);

      controller.show('first');
      controller.show('second', severity: FlashSeverity.error);

      expect(controller.current!.message, 'second');
      expect(controller.current!.severity, FlashSeverity.error);
      expect(controller.pendingCount, 2);

      controller.dismiss();
      expect(controller.current!.message, 'first');
      expect(controller.pendingCount, 1);

      controller.dismiss();
      expect(controller.current, isNull);
    });

    test('manual dismiss of an empty controller is a no-op', () {
      final controller = FlashController();
      addTearDown(controller.dispose);
      controller.dismiss();
      expect(controller.current, isNull);
    });

    test('advance auto-dismisses the message at the timeout', () {
      final controller = FlashController(timeout: const Duration(seconds: 2));
      addTearDown(controller.dispose);
      controller.show('hello');

      expect(controller.advance(const Duration(milliseconds: 1500)), isFalse);
      expect(controller.current!.message, 'hello');

      expect(controller.advance(const Duration(milliseconds: 500)), isTrue);
      expect(controller.current, isNull);
    });

    test('a new message restarts the timeout clock', () {
      final controller = FlashController(timeout: const Duration(seconds: 2));
      addTearDown(controller.dispose);
      controller.show('first');
      controller.advance(const Duration(milliseconds: 1900));

      controller.show('second');
      // The first message's almost-expired clock does not dismiss the new one.
      expect(controller.advance(const Duration(milliseconds: 100)), isFalse);
      expect(controller.current!.message, 'second');
      expect(controller.advance(const Duration(milliseconds: 1900)), isTrue);
      // The queued first message is shown next, with a fresh clock.
      expect(controller.current!.message, 'first');
    });

    test('notifies listeners on show, dismiss and auto-dismiss', () {
      final controller = FlashController(timeout: const Duration(seconds: 1));
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.show('hello');
      expect(notifications, 1);

      controller.advance(const Duration(seconds: 1));
      expect(notifications, 2);

      controller.dismiss();
      expect(notifications, 2, reason: 'nothing left to dismiss');
    });

    test('rejects a non-positive timeout', () {
      expect(
        () => FlashController(timeout: Duration.zero),
        throwsArgumentError,
      );
    });

    test('clear empties the queue and resets the clock', () {
      final controller = FlashController();
      addTearDown(controller.dispose);
      controller.show('a');
      controller.show('b');
      controller.advance(const Duration(seconds: 1));

      controller.clear();
      expect(controller.current, isNull);
      expect(controller.pendingCount, 0);
      expect(controller.isVisible, isFalse);
      expect(controller.elapsed, Duration.zero);
    });

    test('clear on an empty controller is a no-op', () {
      final controller = FlashController();
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.clear();
      expect(notifications, 0);
    });

    test('elapsed tracks the displayed message clock', () {
      final controller = FlashController(timeout: const Duration(seconds: 5));
      addTearDown(controller.dispose);
      controller.show('hello');
      expect(controller.elapsed, Duration.zero);

      controller.advance(const Duration(seconds: 2));
      expect(controller.elapsed, const Duration(seconds: 2));

      controller.dismiss();
      expect(controller.elapsed, Duration.zero);
    });

    test('advance ignores a non-positive delta', () {
      final controller = FlashController(timeout: const Duration(seconds: 1));
      addTearDown(controller.dispose);
      controller.show('hello');

      expect(controller.advance(Duration.zero), isFalse);
      expect(controller.advance(const Duration(seconds: -1)), isFalse);
      expect(controller.elapsed, Duration.zero);
      expect(controller.current!.message, 'hello');
    });

    test('FlashMessage compares by message and severity', () {
      const info = FlashMessage('hello');
      const same = FlashMessage('hello');
      const error = FlashMessage('hello', severity: FlashSeverity.error);

      expect(info, same);
      expect(info.hashCode, same.hashCode);
      expect(info, isNot(error));
      expect(
        const FlashMessage('other'),
        isNot(info),
        reason: 'the text is part of the identity',
      );
      expect(info.toString(), 'FlashMessage(info: hello)');
      expect(error.toString(), 'FlashMessage(error: hello)');
    });
  });

  group('FlashHost', () {
    test('renders the flash and auto-dismisses on the fake clock', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 4));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(seconds: 3));
      addTearDown(controller.dispose);

      await harness.mount(
        FlashHost(controller: controller, capabilities: _colorCaps),
      );
      expect(harness.lastFrameText, isNot(contains('hello')));

      controller.show('hello', severity: FlashSeverity.success);
      await harness.pump();
      expect(harness.lastFrameText, contains('hello'));
      expect(harness.lastFrameText, contains('✓'));

      await harness.pump(const Duration(seconds: 1));
      expect(harness.lastFrameText, contains('hello'));

      await harness.pump(const Duration(seconds: 2));
      expect(
        harness.lastFrameText,
        isNot(contains('hello')),
        reason: 'the 3s timeout elapsed on the fake clock',
      );
      expect(controller.current, isNull);
    });

    test('Escape dismisses the flash early', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 4));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);

      await harness.mount(
        FlashHost(controller: controller, capabilities: _colorCaps),
      );
      controller.show('dismiss me');
      await harness.pump();
      expect(harness.lastFrameText, contains('dismiss me'));

      await harness.press('escape');
      expect(controller.current, isNull);
      expect(harness.lastFrameText, isNot(contains('dismiss me')));
    });

    test('severity changes both the glyph and the color token', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 4));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);
      final theme = ZuraffaTuiThemeDefaults.defaultTheme();

      await harness.mount(
        FlashHost(
          controller: controller,
          theme: theme,
          capabilities: _colorCaps,
        ),
      );

      final expectations = <(FlashSeverity, String, TuiColor)>[
        (FlashSeverity.info, 'ℹ', theme.status.info),
        (FlashSeverity.success, '✓', theme.status.success),
        (FlashSeverity.warning, '⚠', theme.status.warning),
        (FlashSeverity.error, '✗', theme.status.error),
      ];

      for (final (severity, glyph, token) in expectations) {
        controller.show('message ${severity.name}', severity: severity);
        await harness.pump();

        final text = harness.lastFrameText;
        expect(text, contains('$glyph message ${severity.name}'));

        final cells = harness.lastFrameCells;
        expect(cells[0][0].char, glyph);
        expect(
          cells[0][0].style.color,
          _expectColor(token),
          reason: '${severity.name} paints the theme status token',
        );
      }
    });

    test('NO_COLOR keeps the severity glyph (color degrades)', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 4));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);

      await harness.mount(
        FlashHost(controller: controller, capabilities: _noColorCaps),
      );
      controller.show('still readable', severity: FlashSeverity.error);
      await harness.pump();

      expect(harness.lastFrameText, contains('✗ still readable'));
      expect(
        harness.lastFrameCells[0][0].style.color,
        isNull,
        reason: 'NO_COLOR drops the color but keeps the glyph',
      );
    });

    test('a long message stays on one line with an ellipsis', () async {
      final harness = TuiHarness(size: const nocterm.Size(30, 6));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);

      await harness.mount(
        FlashHost(controller: controller, capabilities: _colorCaps),
      );
      controller.show(
        'a very long message that certainly exceeds thirty columns of width',
      );
      await harness.pump();

      final lines = harness.lastFrameText.split('\n');
      expect(lines, hasLength(1), reason: 'the flash is a one-line contract');
      expect(lines.single, endsWith('...'));
    });

    test('the status token background is painted too', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 4));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);
      final theme = ZuraffaTuiThemeDefaults.defaultTheme();
      final token = theme.status.error;

      await harness.mount(
        FlashHost(
          controller: controller,
          theme: theme,
          capabilities: _colorCaps,
        ),
      );
      controller.show('boom', severity: FlashSeverity.error);
      await harness.pump();

      expect(
        harness.lastFrameCells[0][0].style.backgroundColor,
        nocterm.Color(int.parse(token.bg.replaceFirst('#', ''), radix: 16)),
        reason: 'the token background is part of the style',
      );
    });

    test('NO_COLOR drops the background along with the foreground', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 4));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);

      await harness.mount(
        FlashHost(controller: controller, capabilities: _noColorCaps),
      );
      controller.show('still readable', severity: FlashSeverity.error);
      await harness.pump();

      expect(harness.lastFrameCells[0][0].style.backgroundColor, isNull);
    });

    test('ASCII capabilities replace the glyphs', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 4));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);

      await harness.mount(
        FlashHost(controller: controller, capabilities: _asciiCaps),
      );
      controller.show('ascii', severity: FlashSeverity.warning);
      await harness.pump();

      expect(harness.lastFrameText, contains('! ascii'));
      expect(harness.lastFrameText.runes.every((rune) => rune < 0x80), isTrue);
    });

    test('the host never steals focus from the app', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 6));
      addTearDown(harness.dispose);
      final controller = FlashController(timeout: const Duration(minutes: 1));
      addTearDown(controller.dispose);
      final received = <String>[];

      await harness.mount(
        nocterm.Column(
          children: [
            FlashHost(controller: controller, capabilities: _colorCaps),
            nocterm.Focusable(
              focused: true,
              onKeyEvent: (event) {
                received.add(
                  event.logicalKey == nocterm.LogicalKey.escape
                      ? 'escape'
                      : event.character ?? 'other',
                );
                return false;
              },
              child: const nocterm.Text('app'),
            ),
          ],
        ),
      );

      controller.show('a flash');
      await harness.pump();

      // Ordinary keys still reach the app while the flash is visible.
      await harness.type('a');
      expect(received, ['a']);

      // Escape is claimed by the flash (early dismiss), not by the app.
      await harness.press('escape');
      expect(controller.current, isNull);
      expect(received, ['a']);

      // Once the flash is gone, Escape reaches the app again.
      await harness.press('escape');
      expect(received, ['a', 'escape']);
    });
  });
}
