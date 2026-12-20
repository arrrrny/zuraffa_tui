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
  });
}
