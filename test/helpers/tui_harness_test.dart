import 'dart:io';

import 'package:nocterm_plus/nocterm.dart';
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

import 'tui_harness.dart';

/// A ticking component driven by a [Ticker], so the harness's fake clock can
/// be observed in the rendered frame.
class _TickerProbe extends StatefulComponent {
  const _TickerProbe();

  @override
  State<_TickerProbe> createState() => _TickerProbeState();
}

class _TickerProbeState extends State<_TickerProbe> implements TickerProvider {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) => setState(() => _elapsed = elapsed));
    _ticker.start();
  }

  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Component build(BuildContext context) =>
      Text('t=${_elapsed.inMilliseconds}ms');
}

void main() {
  group('TuiHarness', () {
    late TuiHarness harness;

    setUp(() {
      harness = TuiHarness(size: const Size(20, 5));
    });

    tearDown(() {
      harness.dispose();
    });

    test('exposes the last frame as text and as a cell grid', () async {
      await harness.mount(const Text('hello'));

      expect(harness.lastFrameText, 'hello');
      expect(harness.frameCount, 1);
      expect(harness.frames, ['hello']);

      final grid = harness.lastFrameCells;
      expect(grid, hasLength(5));
      expect(grid.first, hasLength(20));
      expect(grid[0][0].char, 'h');
      expect(grid[0][4].char, 'o');
      expect(grid[0][5].char, ' ');
    });

    test('delivers key sequences exactly as the runtime would', () async {
      final events = <String>[];
      await harness.mount(
        Focusable(
          focused: true,
          onKeyEvent: (event) {
            events.add(
              '${event.logicalKey.debugName}:${event.character ?? ''}',
            );
            return true;
          },
          child: const Text('recorder'),
        ),
      );

      await harness.type('jj');
      await harness.press('Enter');
      await harness.press('ArrowDown');
      await harness.press(LogicalKey.escape);

      // Enter carries '\n' at runtime (KeyboardParser); arrows and Escape
      // carry no character.
      expect(events, ['keyJ:j', 'keyJ:j', 'enter:\n', 'arrowDown:', 'escape:']);
    });

    test('keeps wide glyphs at their terminal columns', () async {
      await harness.mount(const Text('界a'));

      final grid = harness.lastFrameCells;
      expect(grid[0][0].char, '界');
      expect(grid[0][1].char, '\u200B'); // the continuation cell
      expect(grid[0][2].char, 'a');

      // One placeholder per continuation cell, so 'a' is at string index 2,
      // the same column the terminal paints it in.
      expect(harness.lastFrameText, '界 a');
    });

    test('type delivers one event per rune, one frame at a time', () async {
      final events = <String>[];
      final framesAtDelivery = <int>[];
      await harness.mount(
        Focusable(
          focused: true,
          onKeyEvent: (event) {
            events.add(
              '${event.logicalKey.debugName}:${event.character ?? ''}',
            );
            framesAtDelivery.add(harness.frameCount);
            return true;
          },
          child: const Text('recorder'),
        ),
      );

      await harness.type('a😀b');

      // The emoji is one event carrying the whole character, not two corrupt
      // surrogate halves.
      expect(events, ['keyA:a', 'char(😀):😀', 'keyB:b']);
      // Each key was routed before the next frame was drawn, so the widget
      // sees the tree the previous key produced.
      expect(framesAtDelivery, [1, 2, 3]);
    });

    test('pumpAndSettle renders until nothing is scheduled', () async {
      await harness.mount(const Text('static'));
      final before = harness.frameCount;

      await harness.pumpAndSettle();

      expect(harness.frameCount, before + 1);
      expect(harness.frames.last, 'static');
    });

    test('pumpAndSettle throws when frames keep being scheduled', () async {
      await harness.mount(const _TickerProbe());

      await expectLater(
        harness.pumpAndSettle(
          step: const Duration(milliseconds: 100),
          maxIterations: 3,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('resize relayouts the tree and keeps widget state', () async {
      await harness.mount(const SelectableList(items: ['a', 'b', 'c']));
      await harness.press('ArrowDown');
      expect(harness.lastFrameText, contains('> b'));

      await harness.resize(10, 4);

      expect(harness.size, const Size(10, 4));
      expect(harness.lastFrameCells, hasLength(4));
      expect(harness.lastFrameCells.first, hasLength(10));
      // The selection survived the resize: the tree was relaid out, not
      // remounted (a remount would reset the selection to 'a').
      expect(harness.lastFrameText, contains('> b'));
      expect(harness.lastFrameText, isNot(contains('> a')));
    });

    test('timestamps frames with the fake clock', () async {
      await harness.mount(const _TickerProbe());
      expect(harness.lastFrameText, 't=0ms');
      expect(harness.clock.elapsed, Duration.zero);

      await harness.pump(const Duration(milliseconds: 100));
      expect(harness.lastFrameText, 't=100ms');

      await harness.pump(const Duration(milliseconds: 50));
      expect(harness.lastFrameText, 't=150ms');
      expect(harness.clock.elapsed, const Duration(milliseconds: 150));
    });

    test(
      'golden update mode writes and the normal run is byte-exact',
      () async {
        final dir = Directory.systemTemp.createTempSync('issue-23-goldens-');
        addTearDown(() => dir.deleteSync(recursive: true));

        await harness.mount(const Text('golden'));

        // Normal mode with no golden on disk fails loudly.
        await expectLater(
          expectGolden(harness, 'frame', goldenDir: dir.path, update: false),
          throwsA(isA<TestFailure>()),
        );

        // Update mode records the frame.
        await expectGolden(harness, 'frame', goldenDir: dir.path, update: true);
        expect(File('${dir.path}/frame.txt').readAsStringSync(), 'golden\n');

        // Normal mode is byte-exact against the recorded file.
        await expectGolden(
          harness,
          'frame',
          goldenDir: dir.path,
          update: false,
        );

        // A changed frame is a mismatch, not a pass.
        await harness.mount(const Text('changed'));
        await expectLater(
          expectGolden(harness, 'frame', goldenDir: dir.path, update: false),
          throwsA(isA<TestFailure>()),
        );
      },
    );
  });
}
