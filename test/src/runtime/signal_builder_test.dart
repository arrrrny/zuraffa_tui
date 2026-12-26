import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/runtime/signal_builder.dart';

void main() {
  group('SignalBuilder (ZFC-004 bridge)', () {
    test('rebuilds when a signal it reads changes', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 3),
      );
      addTearDown(tester.dispose);
      final owner = Object();
      final count = ZfaSignal<int>(owner, 0);
      addTearDown(count.dispose);

      await tester.pumpComponent(
        SignalBuilder(builder: (_) => nocterm.Text('count: ${count.value}')),
      );
      await tester.pump();
      expect(tester.terminalState.getText(), contains('count: 0'));

      count.value = 1;
      await tester.pump();
      expect(tester.terminalState.getText(), contains('count: 1'));
    });

    test(
      'a new builder re-subscribes and dispose releases the effect',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(40, 3),
        );
        addTearDown(tester.dispose);
        final owner = Object();
        final first = ZfaSignal<int>(owner, 0);
        final second = ZfaSignal<int>(owner, 0);
        addTearDown(first.dispose);
        addTearDown(second.dispose);

        await tester.pumpComponent(
          SignalBuilder(builder: (_) => nocterm.Text('first: ${first.value}')),
        );
        await tester.pump();
        expect(tester.terminalState.getText(), contains('first: 0'));

        await tester.pumpComponent(
          SignalBuilder(
            builder: (_) => nocterm.Text('second: ${second.value}'),
          ),
        );
        await tester.pump();
        expect(tester.terminalState.getText(), contains('second: 0'));

        second.value = 5;
        await tester.pump();
        expect(tester.terminalState.getText(), contains('second: 5'));

        first.value = 9;
        await tester.pump();
        expect(
          tester.terminalState.getText(),
          contains('second: 5'),
          reason: 'the old builder no longer subscribes this widget',
        );

        await tester.pumpComponent(nocterm.Text('unmounted'));
        await tester.pump();
        expect(tester.terminalState.getText(), contains('unmounted'));
      },
    );
  });
}
