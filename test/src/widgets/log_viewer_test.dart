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
