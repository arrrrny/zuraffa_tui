import 'package:nocterm_plus/nocterm.dart' hide isEmpty;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/widgets.dart';

Future<NoctermTester> _mount(
  Component child, {
  Size size = const Size(40, 12),
}) async {
  final tester = await NoctermTester.create(size: size);
  addTearDown(tester.dispose);
  await tester.pumpComponent(child);
  await tester.pump();
  return tester;
}

List<String> _lines(NoctermTester tester) => [
  for (final line in tester.terminalState.getText().split('\n'))
    line.trimRight(),
];

void main() {
  group('TuiForm', () {
    test('renders every field label and child', () async {
      final tester = await _mount(
        const TuiForm(
          fields: [
            TuiFormField(
              label: 'First',
              child: TuiTextField(value: 'one'),
            ),
            TuiFormField(
              label: 'Second',
              child: TuiTextField(value: 'two'),
            ),
          ],
        ),
      );
      final text = tester.terminalState.getText();
      expect(text, contains('First'));
      expect(text, contains('one'));
      expect(text, contains('Second'));
      expect(text, contains('two'));
    });

    test('tab moves focus to the next field', () async {
      final controller = TuiFormController();
      final tester = await _mount(
        TuiForm(
          controller: controller,
          fields: const [
            TuiFormField(label: 'First', child: TuiTextField()),
            TuiFormField(label: 'Second', child: TuiTextField()),
          ],
        ),
      );
      await tester.enterText('a');
      await tester.sendTab();
      await tester.pump();
      await tester.enterText('b');
      await tester.pump();

      expect(controller.focusedIndex, 1);
      final lines = _lines(tester);
      // One label line and one field line per field, in order.
      expect(lines[1], 'a');
      expect(lines[3], 'b');
    });

    test('tab from the last field cycles back to the first', () async {
      final controller = TuiFormController();
      final tester = await _mount(
        TuiForm(
          controller: controller,
          fields: const [
            TuiFormField(label: 'First', child: TuiTextField()),
            TuiFormField(label: 'Second', child: TuiTextField()),
          ],
        ),
      );
      await tester.sendTab();
      await tester.sendTab();
      await tester.pump();

      expect(controller.focusedIndex, 0);
      await tester.enterText('x');
      await tester.pump();
      expect(_lines(tester)[1], 'x');
      expect(_lines(tester)[3], isEmpty);
    });

    test('shift+tab from the first field wraps to the last', () async {
      final controller = TuiFormController();
      final tester = await _mount(
        TuiForm(
          controller: controller,
          fields: const [
            TuiFormField(label: 'First', child: TuiTextField()),
            TuiFormField(label: 'Second', child: TuiTextField()),
          ],
        ),
      );
      await tester.sendKeyEvent(
        const KeyboardEvent(
          logicalKey: LogicalKey.tab,
          modifiers: ModifierKeys(shift: true),
        ),
      );
      await tester.pump();

      expect(controller.focusedIndex, 1);
    });

    test('aggregate validity gates submit and renders the message', () async {
      var name = '';
      var submitted = false;
      final controller = TuiFormController();
      final tester = await _mount(
        TuiForm(
          controller: controller,
          onSubmit: () => submitted = true,
          fields: [
            TuiFormField(
              label: 'Name',
              child: TuiTextField(onChanged: (value) => name = value),
              validator: () => name.isEmpty ? 'required' : null,
            ),
          ],
        ),
      );

      expect(controller.isValid, isFalse);
      expect(tester.terminalState.getText(), contains('required'));

      await tester.sendEnter();
      await tester.pump();
      expect(submitted, isFalse);

      await tester.enterText('abc');
      await tester.pump();
      expect(controller.isValid, isTrue);
      expect(tester.terminalState.getText(), isNot(contains('required')));

      await tester.sendEnter();
      await tester.pump();
      expect(submitted, isTrue);
    });

    test('every input participates in form focus, cancel and submit', () async {
      var submits = 0;
      var cancels = 0;
      final controller = TuiFormController();
      final tester = await _mount(
        TuiForm(
          controller: controller,
          onSubmit: () => submits++,
          onCancel: () => cancels++,
          fields: const [
            TuiFormField(label: 'Name', child: TuiTextField()),
            TuiFormField(
              label: 'Tags',
              child: MultiSelect<String>(items: ['alpha', 'beta']),
            ),
            TuiFormField(label: 'Count', child: NumberStepper()),
          ],
        ),
        size: const Size(40, 20),
      );

      // Tab cycles through every field kind and wraps.
      expect(controller.focusedIndex, 0);
      await tester.sendTab();
      await tester.pump();
      expect(controller.focusedIndex, 1);
      await tester.sendTab();
      await tester.pump();
      expect(controller.focusedIndex, 2);
      await tester.sendTab();
      await tester.pump();
      expect(controller.focusedIndex, 0);

      // Escape on a MultiSelect with no onCancel of its own cancels the form.
      await tester.sendTab();
      await tester.pump();
      expect(controller.focusedIndex, 1);
      await tester.sendEscape();
      await tester.pump();
      expect(cancels, 1);

      // Enter on a MultiSelect with no onCommit submits the form.
      await tester.sendEnter();
      await tester.pump();
      expect(submits, 1);

      // Enter on a NumberStepper with no typed digits submits the form.
      await tester.sendTab();
      await tester.pump();
      expect(controller.focusedIndex, 2);
      await tester.sendEnter();
      await tester.pump();
      expect(submits, 2);
    });
  });
}
