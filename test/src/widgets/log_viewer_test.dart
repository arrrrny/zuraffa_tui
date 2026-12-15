import 'dart:async';

import 'package:nocterm/nocterm.dart' as nocterm;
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
      LogViewer viewer, {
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
        for (final character in 'alpha'.split('')) {
          await typeCharacter(tester, character);
        }

        expect(tester.terminalState.getText(), contains('/alpha'));

        final highlighted = tester.terminalState.getStyledText().where(
          (segment) =>
              segment.text.contains('alpha') &&
              segment.style.backgroundColor != null,
        );
        expect(highlighted, isNotEmpty, reason: 'matches are highlighted');

        await tester.sendKey(nocterm.LogicalKey.enter);
        await tester.pump();
        expect(tester.terminalState.getText(), contains('/alpha 1/3'));

        await typeCharacter(tester, 'n');
        expect(tester.terminalState.getText(), contains('/alpha 2/3'));

        await typeCharacter(tester, 'N');
        expect(tester.terminalState.getText(), contains('/alpha 1/3'));
      },
    );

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
  });
}
