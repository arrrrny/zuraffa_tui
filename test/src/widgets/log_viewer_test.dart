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

    // --- gap tests for the survivors of the 100% mutation gate (issue #68) ---
    // Each targets one or more surviving mutants; all pass on the unmutated
    // source and fail under the mutant, which is what kills it.
    test('current match uses the current style while other matches use the match style', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(40, 10),
      );
      for (final line in ['alpha one', 'beta two', 'alpha three', 'gamma four']) {
        controller.add(line);
      }
      await settle(tester);
      await typeCharacter(tester, '/');
      for (final c in 'ALPHA'.split('')) {
        await typeCharacter(tester, c);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();

      final reversed = tester.terminalState.getStyledText()
          .where((s) => s.style.reverse == true)
          .map((s) => s.text)
          .join();
      expect(
        reversed.contains('alpha'),
        isTrue,
        reason: 'the current match is rendered with the current (reverse) style',
      );
    });

    test('showTimestamps renders a timestamp only for lines that have one', () async {
      final tester = await pumpViewer(
        LogViewer(
          stream: controller.stream,
          showTimestamps: true,
          parser: LogLineParsers.plain, // no timestamps
        ),
        size: const nocterm.Size(40, 10),
      );
      controller.add('plainmarker');
      await settle(tester);
      expect(
        tester.terminalState.getText(),
        contains('plainmarker'),
        reason: 'a timestamp-less line still renders its text',
      );
      expect(
        tester.terminalState.getText(),
        isNot(contains(':')),
        reason: 'a timestamp-less line must NOT render a timestamp',
      );
    });

    test('arrowUp pauses follow and scrolls up; pageDown scrolls down; home goes to the start', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );
      for (var i = 0; i < 30; i++) {
        controller.add('line-$i');
      }
      await settle(tester);

      // arrowUp pauses follow: a new line must not auto-scroll into view.
      await tester.sendKey(nocterm.LogicalKey.arrowUp);
      await tester.pump();
      controller.add('AFTERUP');
      await settle(tester);
      expect(
        tester.terminalState.getText(),
        isNot(contains('AFTERUP')),
        reason: 'arrowUp pauses follow',
      );

      // pageDown scrolls (view text changes) while paused.
      final before = tester.terminalState.getText();
      await tester.sendKey(nocterm.LogicalKey.pageDown);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        isNot(before),
        reason: 'pageDown scrolls the view',
      );

      // home scrolls to the start and pauses follow.
      await tester.sendKey(nocterm.LogicalKey.home);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('line-0'),
        reason: 'home scrolls to the first line',
      );
    });

    test('wheel up pauses follow and scrolls up; wheel down scrolls down', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 12),
      );
      for (var i = 0; i < 30; i++) {
        controller.add('line-$i');
      }
      await settle(tester);

      // wheel up pauses follow.
      await tester.sendMouseEvent(const nocterm.MouseEvent(
        button: nocterm.MouseButton.wheelUp,
        x: 2,
        y: 2,
        pressed: true,
      ));
      await tester.pump();
      controller.add('AFTERWHEELUP');
      await settle(tester);
      expect(
        tester.terminalState.getText(),
        isNot(contains('AFTERWHEELUP')),
        reason: 'wheel up pauses follow',
      );

      // wheel down scrolls the view (we are scrolled up, so there is room).
      final before = tester.terminalState.getText();
      await tester.sendMouseEvent(const nocterm.MouseEvent(
        button: nocterm.MouseButton.wheelDown,
        x: 2,
        y: 2,
        pressed: true,
      ));
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        isNot(before),
        reason: 'wheel down scrolls the view',
      );
    });

    test('backspace edits the query and a space is part of the query', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(40, 10),
      );
      for (final line in ['abc one', 'abd two']) {
        controller.add(line);
      }
      await settle(tester);

      await typeCharacter(tester, '/');
      for (final c in 'abc'.split('')) {
        await typeCharacter(tester, c);
      }
      expect(tester.terminalState.getText(), contains('/abc'));

      await tester.sendKey(nocterm.LogicalKey.backspace);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('/ab'),
        reason: 'backspace removes the last character',
      );

      // A space (0x20) must be accepted into the query (>= 0x20, not >).
      await typeCharacter(tester, ' ');
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('/ab '),
        reason: 'a space is appended to the query',
      );
    });

    test('jumping to a match pauses follow', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(30, 10),
      );
      for (var i = 0; i < 30; i++) {
        controller.add(i.isEven ? 'hit $i' : 'miss $i');
      }
      await settle(tester);

      await typeCharacter(tester, '/');
      for (final c in 'hit'.split('')) {
        await typeCharacter(tester, c);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      // 'n' jumps to the next match and must pause follow.
      await typeCharacter(tester, 'n');
      await tester.pump();
      controller.add('AFTERJUMP');
      await settle(tester);
      expect(
        tester.terminalState.getText(),
        isNot(contains('AFTERJUMP')),
        reason: 'jumping to a match pauses follow',
      );
    });

    test('no matches shows the no-matches footer', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(40, 10),
      );
      controller.add('alpha one');
      await settle(tester);
      await typeCharacter(tester, '/');
      for (final c in 'zzz'.split('')) {
        await typeCharacter(tester, c);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('/zzz no matches'),
        reason: 'the footer reports no matches',
      );
    });

    test('text after the last match is rendered (trailing span)', () async {
      final tester = await pumpViewer(
        LogViewer(stream: controller.stream),
        size: const nocterm.Size(40, 10),
      );
      controller.add('xx NEEDLE yy');
      await settle(tester);
      await typeCharacter(tester, '/');
      for (final c in 'NEEDLE'.split('')) {
        await typeCharacter(tester, c);
      }
      await tester.sendKey(nocterm.LogicalKey.enter);
      await tester.pump();
      expect(
        tester.terminalState.getText(),
        contains('yy'),
        reason: 'the trailing text after the match is rendered',
      );
    });

    test('with showLineNumbers a stream error gets the next line number', () async {
      final tester = await pumpViewer(
        LogViewer(
          stream: controller.stream,
          showLineNumbers: true,
        ),
        size: const nocterm.Size(40, 10),
      );
      controller.add('one');
      controller.add('two');
      controller.addError(StateError('boom'));
      await settle(tester);
      // The error line is the 3rd line; its gutter number must be 3, not 2.
      expect(
        tester.terminalState.getText(),
        contains('3 stream error'),
        reason: 'the error line number is correct',
      );
    });

    test('the line-number gutter falls back to the index when the parser has no number', () async {
      final tester = await pumpViewer(
        LogViewer(
          stream: controller.stream,
          showLineNumbers: true,
          parser: (raw, index) => LogLine(raw), // number == null
        ),
        size: const nocterm.Size(40, 10),
      );
      controller.add('aaaa');
      controller.add('bbbb');
      await settle(tester);
      expect(
        tester.terminalState.getText(),
        contains('1 aaaa'),
        reason: 'the gutter shows the 1-based index, not index-1',
      );
      expect(
        tester.terminalState.getText(),
        contains('2 bbbb'),
        reason: 'the second row gutter shows 2',
      );
    });
  });

  // assert-cluster mutants (log_state.dart:45-46): the initState assert runs
  // for every non-empty initialLines add to a non-full buffer
  // (dropped==null, droppedCount==0). The original passes; the mutated
  // conditions are false and throw. Also kills the removeVoidCall mutant
  // that skips the initialLines add (lines would not render).
  // Standalone pattern (manual tester, focused:false, follow:false, no
  // LogViewer-group controller): the in-group version hung the nocterm
  // harness; this isolated group avoids it.
  group('LogViewer initialLines assert path', () {
    test('initialLines populate a non-full buffer (initState assert path)', () async {
      final tester = await nocterm.NoctermTester.create(size: const nocterm.Size(40, 10));
      addTearDown(tester.dispose);
      await tester.pumpComponent(LogViewer(
        initialLines: const ['first', 'second'],
        follow: false,
        focused: false,
      ));
      await tester.pump();
      final text = tester.terminalState.getText();
      expect(text, contains('first'));
      expect(text, contains('second'));
    });
  });

  group('LogBuffer boundaries', () {
    test('rejects negative, equal-to-length and beyond-length indexes with RangeError', () {
      final buffer = LogBuffer(maxLines: 3);
      buffer.add(LogLine('a'));
      buffer.add(LogLine('b'));
      buffer.add(LogLine('c'));
      expect(() => buffer[-1], throwsRangeError);
      expect(() => buffer[3], throwsRangeError); // == length
      expect(() => buffer[4], throwsRangeError); // > length
    });

    test('isEmpty is true only when empty', () {
      final buffer = LogBuffer();
      expect(buffer.isEmpty, isTrue);
      buffer.add(LogLine('a'));
      expect(buffer.isEmpty, isFalse);
    });

    test('last is null when empty and the newest line otherwise', () {
      final empty = LogBuffer();
      expect(empty.last, isNull);
      final buffer = LogBuffer();
      buffer.add(LogLine('a'));
      buffer.add(LogLine('b'));
      expect(buffer.last?.text, 'b');
    });

    test('clear empties the buffer, resets droppedCount, and is reusable', () {
      final buffer = LogBuffer(maxLines: 3);
      for (var i = 0; i < 6; i++) {
        buffer.add(LogLine('l$i'));
      }
      expect(buffer.droppedCount, 3);
      buffer.clear();
      expect(buffer.length, 0);
      expect(buffer.isEmpty, isTrue);
      expect(buffer.last, isNull);
      expect(buffer.droppedCount, 0);
      buffer.add(LogLine('fresh'));
      expect(buffer.length, 1);
      expect(buffer.last?.text, 'fresh');
    });
  });

  group('LogLineParsers', () {
    test('standard maps every severity word, WARN/WARNING to warning and DEBUG to debug', () {
      expect(LogLineParsers.standard('2026-12-15T10:46:00Z WARN a', 0).severity, LogSeverity.warning);
      expect(LogLineParsers.standard('2026-12-15T10:46:00Z WARNING b', 0).severity, LogSeverity.warning);
      expect(LogLineParsers.standard('2026-12-15T10:46:00Z DEBUG c', 0).severity, LogSeverity.debug);
      expect(LogLineParsers.standard('2026-12-15T10:46:00Z TRACE d', 0).severity, LogSeverity.trace);
      expect(LogLineParsers.standard('2026-12-15T10:46:00Z INFO e', 0).severity, LogSeverity.info);
      expect(LogLineParsers.standard('2026-12-15T10:46:00Z ERROR f', 0).severity, LogSeverity.error);
      expect(LogLineParsers.standard('2026-12-15T10:46:00Z FATAL g', 0).severity, LogSeverity.fatal);
    });

    test('standard parses numeric UTC offsets (+/-) and strips them from the text', () {
      final pos = LogLineParsers.standard('2026-12-15T10:46:00+02:00 after plus', 0);
      expect(pos.timestamp, isNotNull);
      expect(pos.text, 'after plus');
      final neg = LogLineParsers.standard('2026-12-15T10:46:00-05:00 after minus', 0);
      expect(neg.timestamp, isNotNull);
      expect(neg.text, 'after minus');
    });

    test('plain and standard number lines one-based from the index', () {
      expect(LogLineParsers.plain('x', 7).number, 8);
      expect(LogLineParsers.standard('x', 7).number, 8);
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
