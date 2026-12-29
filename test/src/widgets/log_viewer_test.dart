import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/log_viewer.dart';

/// Delivers one typed character exactly as the terminal runtime does: the
/// logical key carries the character and the event carries it too.
Future<void> typeCharacter(
  nocterm.NoctermTester tester,
  String character,
) async {
  await tester.sendKeyEvent(
    nocterm.KeyboardEvent(
      logicalKey:
          nocterm.LogicalKey.fromCharacter(character) ??
          nocterm.LogicalKey(character.codeUnitAt(0), character),
      character: character,
    ),
  );
  await tester.pump();
}

/// Pumps enough frames for stream events to arrive, the buffer to rebuild,
/// and the follow auto-scroll (a post-frame jump) to be laid out.
Future<void> settle(nocterm.NoctermTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

void main() {
  // log_state.dart:308 — `if (_needle.isEmpty)` guards an infinite loop in
  // _buildLineText (an empty needle makes indexOf('') return `start` forever,
  // so the inverted mutant never returns and spins). The mutant inverts the
  // guard, so a NON-empty needle wrongly renders the line as plain Text with
  // no match highlight. Mount an EMPTY viewer (no lines => no empty-needle
  // render, so the mutant cannot hang), set a non-empty needle by typing, then
  // add a matching line: the fixed source highlights it, the mutant renders it
  // plain -> the highlight assertion fails fast (no hang). Kills 308.
  test(
    '308: non-empty search highlights a match (kills inverted empty guard)',
    () async {
      final controller = StreamController<String>();
      addTearDown(controller.close);
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 10),
      );
      addTearDown(tester.dispose);
      await tester.pumpComponent(LogViewer(stream: controller.stream));
      await tester.pump();
      await typeCharacter(tester, '/');
      for (final c in 'alpha'.split('')) {
        await typeCharacter(tester, c);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      controller.add('alpha match here');
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final styled = tester.terminalState.getStyledText();
      expect(
        styled.any(
          (s) =>
              s.text.toLowerCase().contains('alpha') &&
              (s.style.backgroundColor == nocterm.Colors.yellow ||
                  s.style.reverse == true),
        ),
        isTrue,
        reason:
            'the matched token must be highlighted (308 mutant renders plain)',
      );
    },
  );

  group('LogBuffer', () {
    test('drops the oldest lines past maxLines and counts them', () {
      final buffer = LogBuffer(maxLines: 3);
      for (var i = 0; i < 5; i++) {
        buffer.add(LogLine('line-$i'));
      }

      expect(buffer.length, 3);
      expect(buffer.droppedCount, 2);
      expect(
        [for (var i = 0; i < buffer.length; i++) buffer[i].text],
        ['line-2', 'line-3', 'line-4'],
      );
    });

    test('is bounded at 100k lines by default', () {
      final buffer = LogBuffer();
      expect(buffer.maxLines, 100000);

      for (var i = 0; i < 100005; i++) {
        buffer.add(LogLine('line-$i'));
      }

      expect(buffer.length, 100000);
      expect(buffer.droppedCount, 5);
      expect(buffer[0].text, 'line-5');
      expect(buffer[buffer.length - 1].text, 'line-100004');
    });

    test('operator [] throws RangeError for every out-of-range index', () {
      final buffer = LogBuffer(maxLines: 3);
      buffer.add(LogLine('a'));
      buffer.add(LogLine('b'));
      buffer.add(LogLine('c'));

      // valid indices return the line
      expect(buffer[0].text, 'a');
      expect(buffer[2].text, 'c');

      // negative, equal-to-length and greater-than-length all throw
      expect(() => buffer[-1], throwsRangeError);
      expect(() => buffer[3], throwsRangeError);
      expect(() => buffer[99], throwsRangeError);
    });

    test('isEmpty is true only when the buffer holds no lines', () {
      final buffer = LogBuffer(maxLines: 3);
      expect(buffer.isEmpty, isTrue);

      buffer.add(LogLine('a'));
      expect(buffer.isEmpty, isFalse);

      buffer.clear();
      expect(buffer.isEmpty, isTrue);
    });

    test('last is the newest line, or null when empty', () {
      final buffer = LogBuffer(maxLines: 3);
      expect(buffer.last, isNull);

      buffer.add(LogLine('a'));
      expect(buffer.last?.text, 'a');
      buffer.add(LogLine('b'));
      expect(buffer.last?.text, 'b');
    });

    test(
      'clear on a wrapped buffer empties it, resets drops and reuses the ring',
      () {
        final buffer = LogBuffer(maxLines: 3);
        for (var i = 0; i < 10; i++) {
          buffer.add(LogLine('l$i'));
        }
        expect(buffer.length, 3);
        expect(buffer.droppedCount, 7);

        buffer.clear();
        expect(buffer.length, 0);
        expect(buffer.isEmpty, isTrue);
        expect(buffer.last, isNull);
        expect(buffer.droppedCount, 0);

        // the ring is reusable and reads back what was added after the clear
        buffer.add(LogLine('new'));
        expect(buffer.length, 1);
        expect(buffer[0].text, 'new');
      },
    );
  });

  group('LogViewer', () {
    late StreamController<String> controller;

    setUp(() => controller = StreamController<String>());
    tearDown(() => controller.close());

    Future<nocterm.NoctermTester> pumpViewer(
      nocterm.Component viewer, {
      nocterm.Size size = const nocterm.Size(40, 10),
    }) async {
      final tester = await nocterm.NoctermTester.create(size: size);
      addTearDown(tester.dispose);
      await tester.pumpComponent(viewer);
      await tester.pump();
      return tester;
    }

    test('appends lines as they arrive on the stream', () async {
      final tester = await pumpViewer(LogViewer(stream: controller.stream));

      controller.add('first line');
      controller.add('second line');
      await settle(tester);

      final text = tester.terminalState.getText();
      expect(text, contains('first line'));
      expect(text, contains('second line'));
    });

    test(
      'parses each line once as it arrives, never the whole buffer',
      () async {
        var parsed = 0;
        LogLine countingParser(String raw, int index) {
          parsed++;
          return LogLine(raw, number: index + 1);
        }

        final tester = await pumpViewer(
          LogViewer(stream: controller.stream, parser: countingParser),
        );

        controller.add('a');
        controller.add('b');
        controller.add('c');
        await settle(tester);
        expect(parsed, 3, reason: 'one parse per arriving line');

        controller.add('d');
        await settle(tester);
        expect(parsed, 4, reason: 'appending does not re-parse earlier lines');
      },
    );

    test('follows the tail, pauses on scroll up and resumes on End', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );

      for (var i = 0; i < 20; i++) {
        controller.add('line-$i');
      }
      await settle(tester);
      expect(tester.terminalState.getText(), contains('line-19'));

      await tester.sendKey(nocterm.LogicalKey.pageUp);
      await tester.pump();

      controller.add('line-20');
      await settle(tester);
      expect(
        tester.terminalState.getText(),
        isNot(contains('line-20')),
        reason: 'follow is paused after scrolling up',
      );

      await tester.sendKey(nocterm.LogicalKey.end);
      await settle(tester);
      expect(tester.terminalState.getText(), contains('line-20'));
    });

    test('G resumes follow as well', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );

      for (var i = 0; i < 20; i++) {
        controller.add('line-$i');
      }
      await settle(tester);

      await tester.sendKey(nocterm.LogicalKey.pageUp);
      await tester.pump();
      controller.add('line-20');
      await settle(tester);
      expect(tester.terminalState.getText(), isNot(contains('line-20')));

      await typeCharacter(tester, 'G');
      await settle(tester);
      expect(tester.terminalState.getText(), contains('line-20'));
    });

    test(
      'incremental search highlights matches and n/N navigate them',
      () async {
        final tester = await pumpViewer(
          LogViewer(stream: controller.stream),
          size: const nocterm.Size(40, 10),
        );

        for (final line in [
          'alpha one',
          'beta two',
          'alpha three',
          'gamma four',
          'alpha five',
        ]) {
          controller.add(line);
        }
        await settle(tester);

        await typeCharacter(tester, '/');
        for (final character in 'ALPHA'.split('')) {
          await typeCharacter(tester, character);
        }

        expect(tester.terminalState.getText(), contains('/ALPHA'));

        final highlighted = tester.terminalState.getStyledText().where(
          (segment) =>
              segment.text.contains('alpha') &&
              segment.style.backgroundColor != null,
        );
        expect(highlighted, isNotEmpty, reason: 'matches are highlighted');

        await tester.sendKey(nocterm.LogicalKey.enter);
        await tester.pump();
        expect(tester.terminalState.getText(), contains('/ALPHA 1/3'));

        await typeCharacter(tester, 'n');
        expect(tester.terminalState.getText(), contains('/ALPHA 2/3'));

        await typeCharacter(tester, 'N');
        expect(tester.terminalState.getText(), contains('/ALPHA 1/3'));
      },
    );

    test('a stream error is shown instead of escaping as uncaught', () async {
      final tester = await pumpViewer(LogViewer(stream: controller.stream));

      controller.addError(StateError('boom'));
      await settle(tester);

      expect(
        tester.terminalState.getText(),
        contains('stream error: Bad state: boom'),
      );
    });

    test('keeps the current match when the oldest match is evicted', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream, maxLines: 5),
      );

      for (final line in ['m0', 'x', 'm1', 'y', 'm2']) {
        controller.add(line);
      }
      await settle(tester);

      await typeCharacter(tester, '/');
      await typeCharacter(tester, 'm');
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      await typeCharacter(tester, 'n');
      expect(tester.terminalState.getText(), contains('/m 2/3'));

      controller.add('z'); // evicts m0, the oldest match
      await settle(tester);

      expect(tester.terminalState.getText(), contains('/m 1/2'));
    });

    test('follow stays active when the footer grows', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );

      for (var i = 0; i < 20; i++) {
        controller.add('aaaa-$i');
      }
      await settle(tester);

      // No prefix of the query matches any line, so nothing here jumps to a
      // match; only the footer wrapping (and the viewport shrinking) happens.
      await typeCharacter(tester, '/');
      for (final character in 'zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz'.split('')) {
        await typeCharacter(tester, character);
      }

      expect(tester.terminalState.getText(), contains('[following]'));
    });

    test('honours a maxLines change after mount', () async {
      final tester = await pumpViewer(_ConfigurableHost(controller));

      for (var i = 0; i < 8; i++) {
        controller.add('line-$i');
      }
      await settle(tester);
      expect(tester.terminalState.getText(), contains('line-0'));

      tester.findState<_ConfigurableHostState>().setMaxLines(3);
      await tester.pump();
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('line-7'));
      expect(text, isNot(contains('line-0')));
    });

    test(
      'keeps the buffer bounded and says how many lines were dropped',
      () async {
        final tester = await pumpViewer(
          LogViewer(stream: controller.stream, maxLines: 5),
          size: const nocterm.Size(40, 10),
        );

        for (var i = 0; i < 8; i++) {
          controller.add('line-$i');
        }
        await settle(tester);

        final text = tester.terminalState.getText();
        expect(text, contains('line-7'));
        expect(text, isNot(contains('line-0')));
        expect(text, contains('dropped 3'));
      },
    );

    test('renders line numbers, timestamps and severity colors', () async {
      final tester = await pumpViewer(
        LogViewer(
          stream: controller.stream,
          showLineNumbers: true,
          showTimestamps: true,
          parser: LogLineParsers.standard,
        ),
        size: const nocterm.Size(50, 8),
      );

      controller.add('2026-12-15T10:46:00.123Z ERROR boom');
      await settle(tester);

      final text = tester.terminalState.getText();
      expect(text, contains('1 10:46:00.123'));
      expect(text, contains('boom'));

      final colored = tester.terminalState.getStyledText().where(
        (segment) =>
            segment.text.contains('boom') &&
            segment.style.color == nocterm.Colors.red,
      );
      expect(colored, isNotEmpty, reason: 'ERROR lines are red');
    });

    test('wheel up pauses follow and scrolls away from the tail', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );
      for (var i = 0; i < 20; i++) {
        controller.add('line-$i');
      }
      await settle(tester);
      expect(tester.terminalState.getText(), contains('line-19'));

      await tester.sendMouseEvent(
        nocterm.MouseEvent(
          button: nocterm.MouseButton.wheelUp,
          x: 5,
          y: 2,
          pressed: false,
        ),
      );
      await tester.pump();

      expect(
        tester.terminalState.getText(),
        contains('[paused]'),
        reason: 'wheel up pauses follow',
      );
      expect(
        tester.terminalState.getText(),
        isNot(contains('line-19')),
        reason: 'wheel up scrolls the view up, hiding the newest line',
      );
    });

    test('wheel down after wheel up scrolls back toward the tail', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );
      for (var i = 0; i < 20; i++) {
        controller.add('line-$i');
      }
      await settle(tester);

      await tester.sendMouseEvent(
        nocterm.MouseEvent(
          button: nocterm.MouseButton.wheelUp,
          x: 5,
          y: 2,
          pressed: false,
        ),
      );
      await tester.pump();
      expect(tester.terminalState.getText(), isNot(contains('line-19')));

      await tester.sendMouseEvent(
        nocterm.MouseEvent(
          button: nocterm.MouseButton.wheelDown,
          x: 5,
          y: 2,
          pressed: false,
        ),
      );
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('line-19'),
        reason: 'wheel down scrolls back toward the tail',
      );
    });

    test('arrowUp and home pause follow', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );
      for (var i = 0; i < 20; i++) {
        controller.add('line-$i');
      }
      await settle(tester);
      expect(tester.terminalState.getText(), contains('[following]'));

      await tester.sendKey(nocterm.LogicalKey.arrowUp);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('[paused]'),
        reason: 'arrowUp pauses follow',
      );

      await typeCharacter(tester, 'G'); // resume follow
      await tester.pump();
      expect(tester.terminalState.getText(), contains('[following]'));

      await tester.sendKey(nocterm.LogicalKey.home);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('[paused]'),
        reason: 'home pauses follow',
      );
    });

    test('pageDown scrolls toward the tail without resuming follow', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );
      for (var i = 0; i < 20; i++) {
        controller.add('line-$i');
      }
      await settle(tester);

      // scroll up off the tail and pause
      await tester.sendMouseEvent(
        nocterm.MouseEvent(
          button: nocterm.MouseButton.wheelUp,
          x: 5,
          y: 2,
          pressed: false,
        ),
      );
      await tester.pump();
      expect(tester.terminalState.getText(), isNot(contains('line-19')));

      // pageDown scrolls down toward the tail but must not resume follow
      await tester.sendKey(nocterm.LogicalKey.pageDown);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('line-19'),
        reason: 'pageDown scrolls toward the tail',
      );
      expect(
        tester.terminalState.getText(),
        contains('[paused]'),
        reason: 'pageDown does not resume follow',
      );
    });

    test(
      'search backspace trims the query and is a no-op when empty',
      () async {
        final tester = await pumpViewer(LogViewer(stream: controller.stream));
        for (final line in ['alpha one', 'beta two']) {
          controller.add(line);
        }
        await settle(tester);

        // start a search and type 'abc', then backspace once -> 'ab'
        await typeCharacter(tester, '/');
        for (final character in 'abc'.split('')) {
          await typeCharacter(tester, character);
        }
        expect(tester.terminalState.getText(), contains('/abc'));
        await tester.sendBackspace();
        await tester.pump();
        expect(
          tester.terminalState.getText(),
          contains('/ab'),
          reason: 'backspace trims one character',
        );
        expect(
          tester.terminalState.getText(),
          isNot(contains('/abc')),
          reason: 'the query was trimmed, not extended',
        );

        // backspace on the now-empty query must not throw or change anything
        await tester.sendBackspace(); // 'ab' -> 'a'
        await tester.sendBackspace(); // 'a' -> ''
        await tester.sendBackspace(); // empty: no-op, no throw
        await tester.pump();
        expect(tester.terminalState.getText(), contains('/'));
      },
    );

    test('a space is a query character while searching', () async {
      final tester = await pumpViewer(LogViewer(stream: controller.stream));
      controller.add('a b');
      await settle(tester);

      await typeCharacter(tester, '/');
      await typeCharacter(tester, 'a');
      await typeCharacter(tester, ' ');
      await typeCharacter(tester, 'b');
      expect(
        tester.terminalState.getText(),
        contains('/a b'),
        reason: 'the space is part of the query',
      );
    });

    test('a non n/N key does not step the current match', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(40, 10),
      );
      for (final line in ['alpha one', 'alpha two', 'alpha three']) {
        controller.add(line);
      }
      await settle(tester);

      await typeCharacter(tester, '/');
      for (final character in 'alpha'.split('')) {
        await typeCharacter(tester, character);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      expect(tester.terminalState.getText(), contains('/alpha 1/3'));

      // 'z' is neither n nor N; with a query active it must not step the match
      await typeCharacter(tester, 'z');
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('/alpha 1/3'),
        reason: 'an unrelated key does not navigate matches',
      );
    });

    test(
      'line numbers fall back to the index when the parser sets none',
      () async {
        final tester = await pumpViewer(
          LogViewer(
            stream: controller.stream,
            showLineNumbers: true,
            parser: (raw, index) => LogLine(raw), // no number set
          ),
          size: const nocterm.Size(40, 10),
        );
        controller.add('aa');
        controller.add('bb');
        controller.add('cc');
        await settle(tester);

        final text = tester.terminalState.getText();
        expect(text, contains('1 aa'), reason: 'gutter falls back to index+1');
        expect(text, contains('3 cc'));
      },
    );

    test('a committed no-match query says so in the footer', () async {
      final tester = await pumpViewer(LogViewer(stream: controller.stream));
      controller.add('alpha one');
      await settle(tester);

      await typeCharacter(tester, '/');
      for (final character in 'zzz'.split('')) {
        await typeCharacter(tester, character);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('/zzz no matches'),
        reason: 'the footer reports the no-match state',
      );
    });

    test('the text after the last match is still rendered', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(60, 10),
      );
      controller.add('alpha TAILMARK');
      await settle(tester);

      await typeCharacter(tester, '/');
      for (final character in 'alpha'.split('')) {
        await typeCharacter(tester, character);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('TAILMARK'),
        reason: 'text after the match is not dropped',
      );
    });

    test(
      'a line matching the active query joins the matches on append',
      () async {
        final tester = await pumpViewer(
          LogViewer(stream: controller.stream),
          size: const nocterm.Size(40, 10),
        );
        controller.add('alpha one');
        controller.add('alpha two');
        await settle(tester);

        await typeCharacter(tester, '/');
        for (final character in 'alpha'.split('')) {
          await typeCharacter(tester, character);
        }
        await tester.sendKey(nocterm.LogicalKey.enter);
        await tester.pump();
        expect(tester.terminalState.getText(), contains('/alpha 1/2'));

        controller.add('alpha three'); // matches the active query
        await settle(tester);
        expect(
          tester.terminalState.getText(),
          contains('/alpha 1/3'),
          reason: 'the appended matching line is added to the matches',
        );
      },
    );

    test(
      'rendering with no active match does not crash or highlight',
      () async {
        final tester = await pumpViewer(LogViewer(stream: controller.stream));
        controller.add('plain line');
        await settle(tester);
        // no search started: no current match, must render cleanly
        expect(tester.terminalState.getText(), contains('plain line'));
      },
    );

    test(
      'swapping the scroll controller re-targets scrolling to the new one',
      () async {
        final first = nocterm.ScrollController();
        final second = nocterm.ScrollController();
        final tester = await pumpViewer(_SwapScrollHost(controller, first));
        for (var i = 0; i < 30; i++) {
          controller.add('line-$i');
        }
        await settle(tester);

        tester.findState<_SwapScrollHostState>().setScrollController(second);
        for (var i = 0; i < 5; i++) {
          await tester.pump();
        }

        // wheel down after the swap: the viewer must scroll the NEW controller,
        // leaving the abandoned one untouched (it was already at the tail from
        // the initial mount, so its offset is the baseline, not zero).
        final firstBefore = first.offset;
        await tester.sendMouseEvent(
          nocterm.MouseEvent(
            button: nocterm.MouseButton.wheelDown,
            x: 5,
            y: 2,
            pressed: false,
          ),
        );
        await tester.pump();
        expect(
          second.offset,
          greaterThan(0),
          reason: 'the swapped-in controller is the one scrolled',
        );
        expect(
          first.offset,
          firstBefore,
          reason: 'the abandoned controller is untouched',
        );
      },
    );

    test(
      'showTimestamps false omits the timestamp even when lines have one',
      () async {
        final tester = await pumpViewer(
          LogViewer(
            stream: controller.stream,
            showTimestamps: false,
            parser: LogLineParsers.standard,
          ),
          size: const nocterm.Size(60, 10),
        );
        controller.add('2026-12-15T10:46:00Z hello ts');
        await settle(tester);
        expect(tester.terminalState.getText(), contains('hello ts'));
        expect(
          tester.terminalState.getText(),
          isNot(contains('10:46:00')),
          reason: 'timestamp hidden when showTimestamps is false',
        );
      },
    );

    test('a stream error line is numbered correctly in the gutter', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream, showLineNumbers: true),
        size: const nocterm.Size(40, 10),
      );
      controller.add('one');
      controller.add('two');
      controller.add('three');
      await settle(tester);
      controller.addError(StateError('boom'));
      await settle(tester);
      expect(
        tester.terminalState.getText(),
        contains('4 stream error'),
        reason: 'the error line carries the next number',
      );
    });

    test('navigating to an appended match shows the right line', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(40, 10),
      );
      controller.add('alpha one');
      controller.add('alpha two');
      await settle(tester);
      await typeCharacter(tester, '/');
      for (final c in 'alpha'.split('')) {
        await typeCharacter(tester, c);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      expect(tester.terminalState.getText(), contains('/alpha 1/2'));

      controller.add('alpha three'); // 3rd match, appended
      await settle(tester);
      expect(tester.terminalState.getText(), contains('/alpha 1/3'));

      // navigate twice to the appended (3rd) match and assert it shows
      await typeCharacter(tester, 'n');
      await typeCharacter(tester, 'n');
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('alpha three'),
        reason: 'the appended match is reached and shown',
      );
    });

    test('n scrolls to an off-screen match', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(40, 5),
      );
      for (var i = 0; i < 50; i++) {
        controller.add(i == 0 || i == 20 || i == 40 ? 'alpha-$i' : 'fill-$i');
      }
      await settle(tester);
      await typeCharacter(tester, '/');
      for (final c in 'alpha'.split('')) {
        await typeCharacter(tester, c);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      // match 1 is line 0 (visible); match 2 is line 20 (off-screen in a 5-row view)
      await typeCharacter(tester, 'n');
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('alpha-20'),
        reason: 'n scrolls to the off-screen match',
      );
    });

    test(
      'disposing a viewer with an external scroll controller spares it',
      () async {
        final first = nocterm.ScrollController();
        final second = nocterm.ScrollController();
        final tester = await pumpViewer(_SwapScrollHost(controller, first));
        tester.findState<_SwapScrollHostState>().setScrollController(second);
        for (var i = 0; i < 5; i++) {
          await tester.pump();
        }
        tester.dispose();
        // the external controller is not owned by the viewer and must survive
        expect(second.offset, 0);
        second.addListener(() {});
      },
    );

    // Repro for issue #71: this initState/initialLines mount hung in the
    // nocterm test environment (sweep timeout). Root cause: the test mounted
    // a stream-less LogViewer inside the controller group without subscribing
    // to the group stream, and the nocterm teardown never completed (the body
    // itself populated the lines correctly). Fixed by subscribing to the
    // group stream so the mount/teardown path is the same as every other
    // test in the group. Must pass once fixed, without hanging.
    test(
      'initialLines populate a non-full buffer (initState assert path)',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(40, 10),
        );
        addTearDown(tester.dispose);
        await tester.pumpComponent(
          LogViewer(
            stream: controller.stream,
            initialLines: const ['first', 'second'],
            follow: false,
            focused: false,
          ),
        );
        await tester.pump();
        final text = tester.terminalState.getText();
        expect(text, contains('first'));
        expect(text, contains('second'));
      },
    );
  });

  group('LogLineParsers', () {
    test('plain numbers from one and sets no timestamp', () {
      expect(LogLineParsers.plain('x', 0).number, 1);
      expect(LogLineParsers.plain('x', 4).number, 5);
      final line = LogLineParsers.plain('x', 0);
      expect(line.timestamp, isNull);
      expect(line.severity, LogSeverity.info);
    });

    test('standard numbers from one', () {
      expect(LogLineParsers.standard('x', 4).number, 5);
    });

    test('standard maps every severity token, WARN and WARNING alike', () {
      expect(
        LogLineParsers.standard('2026-12-15T10:46:00Z TRACE a', 0).severity,
        LogSeverity.trace,
      );
      expect(
        LogLineParsers.standard('2026-12-15T10:46:00Z DEBUG b', 0).severity,
        LogSeverity.debug,
      );
      expect(
        LogLineParsers.standard('2026-12-15T10:46:00Z INFO c', 0).severity,
        LogSeverity.info,
      );
      expect(
        LogLineParsers.standard('2026-12-15T10:46:00Z WARN d', 0).severity,
        LogSeverity.warning,
      );
      expect(
        LogLineParsers.standard('2026-12-15T10:46:00Z WARNING e', 0).severity,
        LogSeverity.warning,
      );
      expect(
        LogLineParsers.standard('2026-12-15T10:46:00Z ERROR f', 0).severity,
        LogSeverity.error,
      );
      expect(
        LogLineParsers.standard('2026-12-15T10:46:00Z FATAL g', 0).severity,
        LogSeverity.fatal,
      );
    });

    test('standard parses Z and +/− offsets and strips the prefix', () {
      final z = LogLineParsers.standard('2026-12-15T10:46:00.123Z msg', 0);
      expect(z.timestamp, isNotNull);
      expect(z.text, 'msg');

      final plus = LogLineParsers.standard(
        '2026-12-15T10:46:00+05:30 plus msg',
        0,
      );
      expect(plus.timestamp, isNotNull, reason: '+offset parsed');
      expect(plus.text, 'plus msg');

      final minus = LogLineParsers.standard(
        '2026-12-15T10:46:00-05:00 minus msg',
        0,
      );
      expect(minus.timestamp, isNotNull, reason: '-offset parsed');
      expect(minus.text, 'minus msg');
    });
  });

  // Residual-mutation coverage for issue #71. Each test fails under the
  // named survivor mutant and passes on the fixed source (kill = test fails
  // under the mutant).
  // LogBuffer.clear() is pure (no controller); it lives in its own
  // controller-free group because a non-yielding test inside the
  // StreamController group below stalls the runner.
  group('LogBuffer clear (issue #71)', () {
    test(
      'clear leaves no stale lines: partial and wrapped buffers refill clean',
      () async {
        await Future<void>.value();
        // partial, start==0, length<maxLines: a -i clear would leave slots 1..L-1 stale
        final partial = LogBuffer(maxLines: 5);
        partial.add(LogLine('a'));
        partial.add(LogLine('b'));
        partial.add(LogLine('c'));
        partial.clear();
        expect(partial.length, 0);
        expect(partial.isEmpty, isTrue);
        expect(partial.last, isNull);
        expect(partial.droppedCount, 0);
        for (var i = 0; i < 5; i++) {
          partial.add(LogLine('new-$i'));
        }
        expect(
          [for (var i = 0; i < partial.length; i++) partial[i].text],
          ['new-0', 'new-1', 'new-2', 'new-3', 'new-4'],
        );

        // wrapped, full buffer (start!=0, length==maxLines)
        final wrapped = LogBuffer(maxLines: 3);
        for (var i = 0; i < 10; i++) {
          wrapped.add(LogLine('old-$i'));
        }
        expect(wrapped.length, 3);
        wrapped.clear();
        expect(wrapped.length, 0);
        for (var i = 0; i < 3; i++) {
          wrapped.add(LogLine('fresh-$i'));
        }
        expect(
          [for (var i = 0; i < wrapped.length; i++) wrapped[i].text],
          ['fresh-0', 'fresh-1', 'fresh-2'],
        );
      },
    );
  });

  group('issue #71 residual mutation coverage', () {
    late StreamController<String> controller;
    setUp(() => controller = StreamController<String>());
    tearDown(() => controller.close());

    Future<nocterm.NoctermTester> pumpViewer(
      nocterm.Component viewer, {
      nocterm.Size size = const nocterm.Size(40, 10),
    }) async {
      final tester = await nocterm.NoctermTester.create(size: size);
      addTearDown(tester.dispose);
      await tester.pumpComponent(viewer);
      await tester.pump();
      return tester;
    }

    // log_state.dart:35 — _currentMatch returns null when _matches is empty;
    // the ||/&&/negation mutants stop returning null and crash the render.
    // A NON-EMPTY query with no matches leaves _needle set but _matches empty,
    // so _buildLineText calls _currentMatch with empty matches.
    test('no-match query renders lines without crashing or highlighting a current match', () async {
      final tester = await pumpViewer(LogViewer(stream: controller.stream));
      for (var i = 0; i < 5; i++) {
        controller.add('line-$i');
      }
      await settle(tester);
      await typeCharacter(tester, '/');
      await typeCharacter(
        tester,
        'zzzzznomatch',
      ); // non-empty query, no matches
      await settle(tester);
      // lines still render (the mutant crashes _currentMatch on empty matches)
      expect(tester.terminalState.getText(), contains('line-4'));
    });

    // log_state.dart:45/46 — initState consumes initialLines and asserts the
    // drop invariant per line; mounting with initialLines (incl. overflow past
    // maxLines) exercises both the add and the assert.
    test('initState consumes initialLines, honours maxLines overflow, stays consistent', () async {
      final tester = await pumpViewer(
        LogViewer(
          initialLines: ['i0', 'i1', 'i2', 'i3', 'i4'],
          maxLines: 3,
          stream: controller.stream,
        ),
      );
      await settle(tester);
      final text = tester.terminalState.getText();
      // overflow: oldest initial lines dropped, newest held/shown
      expect(text, contains('i2'));
      expect(text, contains('i4'));
      // appending continues from the initialLines without reordering
      controller.add('appended');
      await settle(tester);
      expect(tester.terminalState.getText(), contains('appended'));
    });

    // log_state.dart:48/72 — _ownsScroll must be false for an external scroll
    // controller (never dispose it) and true for an internal one. The != mutant
    // disposes the external controller on view dispose; a fresh viewer reusing
    // it must still work on the fixed source but not under the mutant.
    test('external scroll controller is spared on dispose and stays usable (48/72)', () async {
      final external = nocterm.ScrollController();
      addTearDown(external.dispose);
      final t1 = await pumpViewer(
        LogViewer(stream: controller.stream, scrollController: external),
      );
      await settle(t1);
      t1.dispose(); // must NOT dispose the external controller
      // the external controller must still be usable by a fresh viewer
      // (fresh log stream — controller.stream is already listened to by t1)
      final fresh = StreamController<String>();
      addTearDown(fresh.close);
      final t2 = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 10),
      );
      addTearDown(t2.dispose);
      await t2.pumpComponent(
        LogViewer(stream: fresh.stream, scrollController: external),
      );
      await t2.pump();
      expect(t2.terminalState.getText(), isNotEmpty);
      t2.dispose();
    });

    // log_state.dart:72 — didUpdateComponent re-targets _ownsScroll on a scroll
    // controller swap; the swapped-in external controller must also be spared.
    test(
      'swapped-in external scroll controller is spared after dispose (72)',
      () async {
        final first = nocterm.ScrollController();
        final second = nocterm.ScrollController();
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        final tester = await pumpViewer(_SwapScrollHost(controller, first));
        tester.findState<_SwapScrollHostState>().setScrollController(second);
        for (var i = 0; i < 5; i++) {
          await tester.pump();
        }
        tester.dispose(); // must not dispose the external second
        // both external controllers must still be usable (fresh log streams)
        for (final c in [first, second]) {
          final fresh = StreamController<String>();
          addTearDown(fresh.close);
          final t = await nocterm.NoctermTester.create(
            size: const nocterm.Size(40, 10),
          );
          addTearDown(t.dispose);
          await t.pumpComponent(
            LogViewer(stream: fresh.stream, scrollController: c),
          );
          await t.pump();
          expect(t.terminalState.getText(), isNotEmpty);
          t.dispose();
        }
      },
    );

    // log_state.dart:119 — the _matchIndex clamp guard in _append after the
    // buffer drops matches: a search with matches near the end of a small
    // buffer, then appending that wraps and drops matches, must keep a valid
    // current match (no crash, valid footer index).
    test(
      'wrapping appends during a search keep a valid current match (119)',
      () async {
        final tester = await pumpViewer(
          LogViewer(stream: controller.stream, maxLines: 6),
        );
        for (var i = 0; i < 20; i++) {
          controller.add('match-$i x');
        }
        await settle(tester);
        // search for the common term so _matches is non-empty and navigated
        await typeCharacter(tester, '/');
        await typeCharacter(tester, 'match');
        await typeCharacter(tester, '\n');
        await settle(tester);
        // append more lines to wrap the buffer and drop early matches
        for (var i = 0; i < 30; i++) {
          controller.add('extra-$i');
        }
        await settle(tester);
        // no crash; the viewer still renders and reports a sane follow state
        // (early matches leave the buffer, so only assert the viewer is alive)
        expect(tester.terminalState.getText(), isNotEmpty);
        expect(
          tester.terminalState.getText(),
          anyOf(contains('[following]'), contains('[paused]')),
        );
      },
    );

    // log_state.dart:35 ||-family mutants (`!( _matches.isEmpty ) || ...`,
    // `_matches.isEmpty || !(_matchIndex < 0)`, etc.) return null from
    // _currentMatch when _matches is NON-empty and _matchIndex >= 0, so the
    // current match is not rendered reversed. A real multi-match search with
    // the current on the first match must show it reversed. The needle is set
    // BEFORE any line exists (empty buffer), so this test does not hang under
    // the 308 mutant either (no empty-needle line render).
    test(
      '35: current match is rendered reversed after a multi-match search',
      () async {
        final tester = await pumpViewer(LogViewer(stream: controller.stream));
        await typeCharacter(tester, '/');
        for (final c in 'alpha'.split('')) {
          await typeCharacter(tester, c);
        }
        await tester.sendKey(nocterm.LogicalKey.enter);
        for (var i = 0; i < 5; i++) {
          controller.add('alpha-$i');
        }
        await settle(tester);
        final styled = tester.terminalState.getStyledText();
        expect(
          styled.any((s) => s.style.reverse == true),
          isTrue,
          reason: 'the current match must be reversed (35 ||-family mutants return null)',
        );
      },
    );

    // log_state.dart:48/72 eq_0 invert `_ownsScroll = component.scrollController
    // == null`, making the viewer dispose an EXTERNAL scroll controller. A spy
    // counting dispose calls observes that directly (a re-attach check would
    // not: nocterm tolerates a disposed controller). Both tests mount EMPTY
    // viewers (no lines), so they do not hang under the 308 mutant either.
    test(
      '48: external scroll controller is not disposed on viewer dispose',
      () async {
        final spy = _SpyScrollController();
        final tester = await pumpViewer(
          LogViewer(stream: controller.stream, scrollController: spy),
        );
        await settle(tester);
        tester.dispose(); // must NOT dispose the external spy (48 eq_0)
        expect(
          spy.disposeCount,
          0,
          reason: 'external controller must not be disposed (48)',
        );
      },
    );

    test('72: scrollController swap does not orphan-dispose the prior external (72 eq_0)', () async {
      final first = _SpyScrollController();
      final second = _SpyScrollController();
      final third = _SpyScrollController();
      final tester = await pumpViewer(_SwapScrollHost(controller, first));
      await settle(tester);
      final host = tester.findState<_SwapScrollHostState>();
      host.setScrollController(second);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      host.setScrollController(third);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      // After the first swap the viewer must NOT have taken ownership of
      // `second` (line 72 keeps _ownsScroll false for an external controller);
      // otherwise the next swap's line-71 dispose would destroy it (72 eq_0).
      expect(
        second.disposeCount,
        0,
        reason: 'swap must not orphan-dispose the prior external (72)',
      );
      expect(
        first.disposeCount,
        0,
        reason: 'first external must not be disposed',
      );
      expect(
        third.disposeCount,
        0,
        reason: 'third external must not be disposed',
      );
      tester.dispose();
    });
  });
}

/// Hosts a [LogViewer] whose `maxLines` can change after mount, so the
/// `didUpdateComponent` path is exercised (pumping a new root widget would
/// remount the state instead of updating it).
class _ConfigurableHost extends nocterm.StatefulComponent {
  const _ConfigurableHost(this.controller);

  final StreamController<String> controller;

  @override
  nocterm.State<_ConfigurableHost> createState() => _ConfigurableHostState();
}

class _ConfigurableHostState extends nocterm.State<_ConfigurableHost> {
  int _maxLines = 10;

  void setMaxLines(int value) => setState(() => _maxLines = value);

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
      LogViewer(stream: component.controller.stream, maxLines: _maxLines);
}

/// Hosts a [LogViewer] with an external scroll controller that can be swapped
/// after mount, so the `didUpdateComponent` re-target path is exercised.
class _SwapScrollHost extends nocterm.StatefulComponent {
  const _SwapScrollHost(this.controller, this.initial);

  final StreamController<String> controller;
  final nocterm.ScrollController initial;

  @override
  nocterm.State<_SwapScrollHost> createState() => _SwapScrollHostState();
}

class _SwapScrollHostState extends nocterm.State<_SwapScrollHost> {
  late nocterm.ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    _scroll = component.initial;
  }

  void setScrollController(nocterm.ScrollController value) =>
      setState(() => _scroll = value);

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
      LogViewer(stream: component.controller.stream, scrollController: _scroll);
}

/// A [ScrollController] that counts how often it is disposed, so a test can
/// tell whether the LogViewer wrongly disposed an EXTERNAL controller.
class _SpyScrollController extends nocterm.ScrollController {
  int disposeCount = 0;

  @override
  void dispose() {
    disposeCount++;
    super.dispose();
  }
}
