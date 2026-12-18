import 'package:nocterm_plus/nocterm.dart' hide isEmpty;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// A mutable [ValueListenable] so a test can rebuild a child in place, the
/// way a parent does, and exercise the controlled-value contract.
class _MutableListenable<T> extends ValueListenable<T> {
  _MutableListenable(this._value);

  T _value;
  final List<void Function()> _listeners = [];

  @override
  T get value => _value;

  void set(T value) {
    _value = value;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  @override
  void addListener(void Function() listener) => _listeners.add(listener);

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);
}

Future<NoctermTester> _mount(
  Component child, {
  Size size = const Size(40, 10),
}) async {
  final tester = await NoctermTester.create(size: size);
  addTearDown(tester.dispose);
  await tester.pumpComponent(child);
  await tester.pump();
  return tester;
}

String _frame(NoctermTester tester) => tester.terminalState.getText();

void main() {
  group('TuiTextField', () {
    test('renders its label, value and placeholder', () async {
      final tester = await _mount(
        const TuiTextField(label: 'Name', value: 'abc'),
      );
      expect(_frame(tester), contains('Name'));
      expect(_frame(tester), contains('abc'));
    });

    test('renders the placeholder while empty', () async {
      final tester = await _mount(
        const TuiTextField(placeholder: 'type here'),
        size: const Size(40, 4),
      );
      expect(_frame(tester), contains('type here'));
    });

    test(
      'typing appends characters and reports them through onChanged',
      () async {
        String? changed;
        final tester = await _mount(
          TuiTextField(onChanged: (value) => changed = value),
        );
        await tester.enterText('hello');
        await tester.pump();

        expect(changed, 'hello');
        expect(_frame(tester), contains('hello'));
      },
    );

    test('cursor moves with the arrow keys before inserting', () async {
      final tester = await _mount(const TuiTextField(value: 'abc'));
      await tester.sendArrowLeft();
      await tester.sendArrowLeft();
      await tester.pump();
      await tester.enterText('X');
      await tester.pump();

      expect(_frame(tester), contains('aXbc'));
    });

    test(
      'backspace deletes before the cursor, delete deletes after it',
      () async {
        final tester = await _mount(const TuiTextField(value: 'abc'));
        await tester.sendArrowLeft();
        await tester.sendArrowLeft();
        await tester.pump();
        await tester.sendBackspace();
        await tester.pump();
        expect(_frame(tester), contains('bc'));

        await tester.sendDelete();
        await tester.pump();
        expect(_frame(tester), contains('c'));
        expect(_frame(tester), isNot(contains('bc')));
      },
    );

    test('shift+arrow selects and typing replaces the selection', () async {
      final tester = await _mount(const TuiTextField(value: 'abcd'));
      await tester.sendArrowLeft();
      await tester.pump();
      await tester.sendKeyEvent(
        const KeyboardEvent(
          logicalKey: LogicalKey.arrowLeft,
          modifiers: ModifierKeys(shift: true),
        ),
      );
      await tester.pump();
      await tester.enterText('X');
      await tester.pump();

      expect(_frame(tester), contains('abXd'));
    });

    test('paste inserts clipboard text at the cursor', () async {
      final tester = await _mount(const TuiTextField(value: 'ab'));
      ClipboardManager.copy('PASTE');
      await tester.sendKeyEvent(
        const KeyboardEvent(
          logicalKey: LogicalKey.keyV,
          modifiers: ModifierKeys(ctrl: true),
        ),
      );
      await tester.pump();

      expect(_frame(tester), contains('abPASTE'));
    });

    test('masking hides the value behind the obscuring character', () async {
      final tester = await _mount(
        const TuiTextField(value: 'secret', masked: true),
      );
      expect(_frame(tester), isNot(contains('secret')));
      expect(_frame(tester), contains('••••••'));
    });

    test('max length stops further input', () async {
      final tester = await _mount(const TuiTextField(maxLength: 3));
      await tester.enterText('abcd');
      await tester.pump();

      expect(_frame(tester), contains('abc'));
      expect(_frame(tester), isNot(contains('abcd')));
    });

    test(
      'an invalid value renders the validator message and blocks submit',
      () async {
        String? submitted;
        final tester = await _mount(
          TuiTextField(
            value: 'ab',
            validator: (value) => value.length < 3 ? 'too short' : null,
            onSubmit: (value) => submitted = value,
          ),
        );
        await tester.sendEnter();
        await tester.pump();

        expect(submitted, isNull);
        expect(_frame(tester), contains('too short'));
      },
    );

    test('a valid value submits', () async {
      String? submitted;
      final tester = await _mount(
        TuiTextField(
          value: 'abc',
          validator: (value) => value.isEmpty ? 'required' : null,
          onSubmit: (value) => submitted = value,
        ),
      );
      await tester.sendEnter();
      await tester.pump();

      expect(submitted, 'abc');
    });

    test('an empty value can fail validation', () async {
      String? submitted;
      final tester = await _mount(
        TuiTextField(
          validator: (value) => value.isEmpty ? 'required' : null,
          onSubmit: (value) => submitted = value,
        ),
      );
      await tester.sendEnter();
      await tester.pump();

      expect(submitted, isNull);
      expect(_frame(tester), contains('required'));
    });

    test('escape reports cancellation', () async {
      var cancelled = false;
      final tester = await _mount(
        TuiTextField(onCancel: () => cancelled = true),
      );
      await tester.sendEscape();
      await tester.pump();

      expect(cancelled, isTrue);
    });

    test(
      'adopting a parent value neither re-fires onChanged nor moves the cursor',
      () async {
        final changes = <String>[];
        final value = _MutableListenable<String>('first');
        final tester = await _mount(
          ValueListenableBuilder<String>(
            valueListenable: value,
            builder: (context, current, child) =>
                TuiTextField(value: current, onChanged: changes.add),
          ),
        );

        await tester.sendArrowLeft();
        await tester.pump();
        changes.clear();

        value.set('second');
        await tester.pump();

        expect(changes, isEmpty);
        // The cursor stayed at offset 4, so the next character lands there.
        await tester.enterText('X');
        await tester.pump();
        expect(_frame(tester), contains('secoXnd'));
      },
    );

    test('a controlled value is adopted when the parent changes it', () async {
      final value = _MutableListenable<String>('first');
      final tester = await _mount(
        ValueListenableBuilder<String>(
          valueListenable: value,
          builder: (context, current, child) => TuiTextField(value: current),
        ),
      );
      expect(_frame(tester), contains('first'));

      value.set('second');
      await tester.pump();

      expect(_frame(tester), contains('second'));
    });
  });
}
