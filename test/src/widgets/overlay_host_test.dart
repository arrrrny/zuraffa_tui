import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/widgets.dart';

import '../../helpers/tui_harness.dart';

/// Acceptance tests for [OverlayHost] / [ConfirmDialog] (issue #6): a stack of
/// overlays above the root screen, keys routed to the top entry first, no key
/// leakage to the screen underneath, focus restored on pop, and a
/// confirmation dialog built on the host.
void main() {
  group('OverlayHostController stack', () {
    test('push / pop / popAll maintain a LIFO stack', () {
      final controller = OverlayHostController();
      expect(controller.isOpen, isFalse);
      expect(controller.depth, 0);
      expect(controller.top, isNull);

      controller.push(const nocterm.Text('first'));
      controller.push(const nocterm.Text('second'));

      expect(controller.depth, 2);
      expect(controller.isOpen, isTrue);
      expect(controller.entries.map((e) => e.component), hasLength(2));

      expect(controller.pop(), isTrue);
      expect(controller.depth, 1);

      controller.popAll();
      expect(controller.depth, 0);
      expect(controller.isOpen, isFalse);

      // Popping an empty stack is a no-op, not an error.
      expect(controller.pop(), isFalse);
    });

    test('listeners are notified on every stack change', () {
      final controller = OverlayHostController();
      var notifications = 0;
      void listener() => notifications++;
      controller.addListener(listener);

      controller.push(const nocterm.Text('a'));
      controller.pop();
      controller.removeListener(listener);
      controller.push(const nocterm.Text('b'));

      expect(notifications, 2);
    });
  });

  group('OverlayHost key routing', () {
    late TuiHarness harness;
    late OverlayHostController controller;
    late int backgroundKeys;

    nocterm.Focusable background() => nocterm.Focusable(
      focused: true,
      onKeyEvent: (event) {
        backgroundKeys++;
        return true;
      },
      child: const nocterm.Text('background'),
    );

    setUp(() {
      harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      controller = OverlayHostController();
      backgroundKeys = 0;
    });

    test('background receives keys while no overlay is open', () async {
      await harness.mount(
        OverlayHost(controller: controller, child: background()),
      );

      await harness.type('x');
      expect(backgroundKeys, 1);
    });

    test('the background is dimmed while an overlay is open', () async {
      await harness.mount(
        OverlayHost(
          controller: controller,
          child: const nocterm.Text(
            'background',
            style: nocterm.TextStyle(color: nocterm.Colors.white),
          ),
        ),
      );
      final before = harness.lastFrameCells[0][0].style;

      controller.push(
        const nocterm.Padding(
          padding: nocterm.EdgeInsets.only(top: 2),
          child: nocterm.Text('overlay'),
        ),
      );
      await harness.pump();

      final after = harness.lastFrameCells[0][0];
      expect(after.char, 'b');
      expect(after.style, isNot(before));
    });

    test('keys do not leak to the screen underneath while open, and focus '
        'is restored on pop', () async {
      await harness.mount(
        OverlayHost(controller: controller, child: background()),
      );
      await harness.type('x');
      expect(backgroundKeys, 1);

      controller.push(const nocterm.Text('top overlay'));
      await harness.pump();
      expect(harness.lastFrameText, contains('top overlay'));

      // The overlay absorbs the key: the background never sees it.
      await harness.type('y');
      expect(backgroundKeys, 1);

      controller.pop();
      await harness.pump();

      // Focus was never taken from the background, only blocked, so the same
      // widget answers again once the overlay is gone.
      await harness.type('z');
      expect(backgroundKeys, 2);
    });

    test('the top overlay receives keys before a lower one', () async {
      final order = <String>[];
      await harness.mount(
        OverlayHost(controller: controller, child: const nocterm.Text('bg')),
      );

      controller.push(
        nocterm.Focusable(
          focused: true,
          onKeyEvent: (event) {
            order.add('bottom');
            return true;
          },
          child: const nocterm.Text('bottom overlay'),
        ),
      );
      controller.push(
        nocterm.Focusable(
          focused: true,
          onKeyEvent: (event) {
            order.add('top');
            return true;
          },
          child: const nocterm.Text('top overlay'),
        ),
      );
      await harness.pump();

      await harness.type('k');
      expect(order, ['top']);
    });

    test('an unhandled key in the top overlay is absorbed, never passed '
        'down', () async {
      final order = <String>[];
      await harness.mount(
        OverlayHost(controller: controller, child: const nocterm.Text('bg')),
      );

      controller.push(
        nocterm.Focusable(
          focused: true,
          onKeyEvent: (event) {
            order.add('bottom');
            return true;
          },
          child: const nocterm.Text('bottom overlay'),
        ),
      );
      // The top entry's own handler declines the key.
      controller.push(const nocterm.Text('top overlay'));
      await harness.pump();

      await harness.type('k');
      expect(order, isEmpty);
    });

    test('Escape pops the top entry and calls its onDismiss', () async {
      var dismissed = 0;
      await harness.mount(
        OverlayHost(controller: controller, child: const nocterm.Text('bg')),
      );

      controller.push(
        const nocterm.Text('first'),
        onDismiss: () => dismissed++,
      );
      controller.push(const nocterm.Text('second'));
      await harness.pump();

      await harness.press('escape');
      expect(controller.depth, 1);
      expect(dismissed, 0);

      await harness.press('escape');
      expect(controller.depth, 0);
      expect(dismissed, 1);
    });

    test('Escape handling is overridable per entry', () async {
      final seen = <String>[];
      await harness.mount(
        OverlayHost(controller: controller, child: const nocterm.Text('bg')),
      );

      controller.push(
        const nocterm.Text('sticky'),
        dismissOnEscape: false,
        onKey: (event) {
          seen.add(event.logicalKey.toString());
          return true;
        },
      );
      await harness.pump();

      await harness.press('escape');
      expect(controller.isOpen, isTrue);
      expect(seen, hasLength(1));
    });
  });

  group('ConfirmDialog', () {
    late TuiHarness harness;
    late OverlayHostController controller;

    setUp(() {
      harness = TuiHarness(size: const nocterm.Size(50, 10));
      addTearDown(harness.dispose);
      controller = OverlayHostController();
    });

    test(
      'Enter activates the focused button and fires cancel by default',
      () async {
        var cancelled = 0;
        var confirmed = 0;
        await harness.mount(
          OverlayHost(controller: controller, child: const nocterm.Text('bg')),
        );

        controller.push(
          ConfirmDialog(
            title: 'Delete task?',
            message: 'This cannot be undone.',
            onConfirm: () => confirmed++,
            onCancel: () => cancelled++,
          ),
        );
        await harness.pump();
        expect(harness.lastFrameText, contains('Delete task?'));

        await harness.press('enter');
        expect(cancelled, 1);
        expect(confirmed, 0);
        expect(controller.isOpen, isFalse);
      },
    );

    test('Tab moves focus, Enter then fires confirm', () async {
      var cancelled = 0;
      var confirmed = 0;
      await harness.mount(
        OverlayHost(controller: controller, child: const nocterm.Text('bg')),
      );

      controller.push(
        ConfirmDialog(
          title: 'Publish?',
          message: 'Ship it now.',
          confirmLabel: 'Ship',
          cancelLabel: 'Hold',
          onConfirm: () => confirmed++,
          onCancel: () => cancelled++,
        ),
      );
      await harness.pump();

      await harness.press('tab');
      await harness.press('enter');

      expect(confirmed, 1);
      expect(cancelled, 0);
      expect(controller.isOpen, isFalse);
    });

    test('an action that pushes another overlay keeps it on top', () async {
      await harness.mount(
        OverlayHost(controller: controller, child: const nocterm.Text('bg')),
      );

      controller.push(
        ConfirmDialog(
          title: 'Continue?',
          message: 'Then show progress.',
          initiallyConfirmFocused: true,
          onConfirm: () => controller.push(const nocterm.Text('progress')),
        ),
      );
      await harness.pump();

      await harness.press('enter');
      await harness.pump();

      // The dialog popped itself before the callback ran, so the overlay the
      // callback pushed is still open instead of being popped in its place.
      expect(controller.depth, 1);
      expect(controller.top?.component, isA<nocterm.Text>());
    });

    test('Escape dismisses the dialog as a cancel', () async {
      var cancelled = 0;
      await harness.mount(
        OverlayHost(controller: controller, child: const nocterm.Text('bg')),
      );

      controller.push(
        ConfirmDialog(
          title: 'Discard?',
          message: 'Lose the draft?',
          onCancel: () => cancelled++,
        ),
      );
      await harness.pump();

      await harness.press('escape');
      expect(cancelled, 1);
      expect(controller.isOpen, isFalse);
    });
  });
}
