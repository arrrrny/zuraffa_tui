import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/input/display_cells.dart';
import 'package:zuraffa_tui/src/widgets/mouse_target.dart';

/// Pumps a fixed-size [MouseTarget] whose callbacks record their arguments.
Future<
  ({
    nocterm.NoctermTester tester,
    List<CellPosition> clicks,
    List<CellPosition> doubles,
    List<WheelDirection> scrolls,
  })
>
_pump({
  bool withDoubleClick = true,
  Duration doubleClickTimeout = const Duration(milliseconds: 300),
  DateTime Function()? clock,
}) async {
  final tester = await nocterm.NoctermTester.create(
    size: const nocterm.Size(20, 5),
  );
  addTearDown(tester.dispose);

  final clicks = <CellPosition>[];
  final doubles = <CellPosition>[];
  final scrolls = <WheelDirection>[];

  // Column loosens the root's tight full-screen constraints, so the target
  // really is 10x3 instead of being stretched to the terminal.
  await tester.pumpComponent(
    nocterm.Column(
      crossAxisAlignment: nocterm.CrossAxisAlignment.start,
      children: [
        MouseTarget(
          onClick: clicks.add,
          onDoubleClick: withDoubleClick ? doubles.add : null,
          onScroll: scrolls.add,
          doubleClickTimeout: doubleClickTimeout,
          clock: clock ?? DateTime.now,
          child: const nocterm.SizedBox(
            width: 10,
            height: 3,
            child: nocterm.Text('hello'),
          ),
        ),
      ],
    ),
  );
  await tester.pump();

  return (tester: tester, clicks: clicks, doubles: doubles, scrolls: scrolls);
}

void main() {
  group('MouseTarget (issue #20)', () {
    test('reports a click with its display-cell position', () async {
      final harness = await _pump();

      await harness.tester.tap(2, 1);

      expect(harness.clicks, [const CellPosition(2, 1)]);
      expect(harness.doubles, isEmpty);
    });

    test('a second click inside the window is a double click', () async {
      var now = DateTime(2026);
      final harness = await _pump(clock: () => now);

      await harness.tester.tap(4, 2);
      now = now.add(const Duration(milliseconds: 100));
      await harness.tester.tap(4, 2);

      // The first click selects; the second one completes the double click
      // instead of reporting another single click.
      expect(harness.clicks, [const CellPosition(4, 2)]);
      expect(harness.doubles, [const CellPosition(4, 2)]);
    });

    test(
      'a click outside the double-click window stays a single click',
      () async {
        var now = DateTime(2026);
        final harness = await _pump(clock: () => now);

        await harness.tester.tap(1, 1);
        now = now.add(const Duration(milliseconds: 301));
        await harness.tester.tap(1, 1);

        expect(harness.clicks, hasLength(2));
        expect(harness.doubles, isEmpty);
      },
    );

    test('reports wheel scroll direction', () async {
      final harness = await _pump();

      await harness.tester.sendMouseEvent(
        const nocterm.MouseEvent(
          button: nocterm.MouseButton.wheelDown,
          x: 1,
          y: 1,
          pressed: true,
        ),
      );
      await harness.tester.sendMouseEvent(
        const nocterm.MouseEvent(
          button: nocterm.MouseButton.wheelUp,
          x: 1,
          y: 1,
          pressed: true,
        ),
      );

      expect(harness.scrolls, [WheelDirection.down, WheelDirection.up]);
    });

    test('a click outside the region is not reported', () async {
      final harness = await _pump();

      // The child is 10x3 at the origin; (15, 4) is outside it.
      await harness.tester.tap(15, 4);

      expect(harness.clicks, isEmpty);
      expect(harness.doubles, isEmpty);
    });
  });
}
