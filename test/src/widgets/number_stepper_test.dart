import 'package:nocterm/nocterm.dart' hide isEmpty;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/widgets.dart';

Future<NoctermTester> _mount(
  Component child, {
  Size size = const Size(40, 4),
}) async {
  final tester = await NoctermTester.create(size: size);
  addTearDown(tester.dispose);
  await tester.pumpComponent(child);
  await tester.pump();
  return tester;
}

void main() {
  group('NumberStepper', () {
    test('plus and minus step the value and report it', () async {
      int? changed;
      final tester = await _mount(
        NumberStepper(value: 5, onChanged: (value) => changed = value),
      );
      await tester.sendKey(LogicalKey.add);
      await tester.pump();
      expect(changed, 6);

      await tester.sendKey(LogicalKey.minus);
      await tester.pump();
      expect(changed, 5);
      expect(tester.terminalState.getText(), contains('5'));
    });

    test('steps clamp at max and min', () async {
      int? changed;
      final tester = await _mount(
        NumberStepper(
          value: 10,
          min: 0,
          max: 10,
          onChanged: (value) => changed = value,
        ),
      );
      await tester.sendKey(LogicalKey.add);
      await tester.pump();
      expect(changed, isNull);

      await tester.sendKey(LogicalKey.minus);
      await tester.pump();
      expect(changed, 9);
    });

    test('digit entry builds a value and commits it on enter', () async {
      int? changed;
      final tester = await _mount(
        NumberStepper(
          value: 0,
          max: 100,
          digitEntry: true,
          onChanged: (value) => changed = value,
        ),
      );
      await tester.enterText('42');
      await tester.pump();
      expect(tester.terminalState.getText(), contains('42'));

      await tester.sendEnter();
      await tester.pump();
      expect(changed, 42);
    });

    test('a typed value beyond max clamps on commit', () async {
      int? changed;
      final tester = await _mount(
        NumberStepper(
          value: 0,
          max: 100,
          digitEntry: true,
          onChanged: (value) => changed = value,
        ),
      );
      await tester.enterText('500');
      await tester.sendEnter();
      await tester.pump();

      expect(changed, 100);
    });

    test('backspace edits the typed digits and escape clears them', () async {
      int? changed;
      final tester = await _mount(
        NumberStepper(
          value: 7,
          max: 100,
          digitEntry: true,
          onChanged: (value) => changed = value,
        ),
      );
      await tester.enterText('42');
      await tester.sendBackspace();
      await tester.pump();
      expect(tester.terminalState.getText(), contains('4'));

      await tester.sendEscape();
      await tester.pump();
      expect(tester.terminalState.getText(), contains('7'));

      await tester.sendEnter();
      await tester.pump();
      expect(changed, isNull);
    });

    test('an equal min and max never changes value', () async {
      int? changed;
      final tester = await _mount(
        NumberStepper(
          value: 3,
          min: 3,
          max: 3,
          onChanged: (value) => changed = value,
        ),
      );
      await tester.sendKey(LogicalKey.add);
      await tester.sendKey(LogicalKey.minus);
      await tester.pump();
      expect(changed, isNull);
    });
  });
}
