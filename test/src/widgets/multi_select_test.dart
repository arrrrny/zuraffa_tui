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

void main() {
  group('MultiSelect', () {
    test('renders every item with check markers', () async {
      final tester = await _mount(
        const MultiSelect<String>(items: ['alpha', 'beta']),
      );
      final text = tester.terminalState.getText();
      expect(text, contains('> [ ] alpha'));
      expect(text, contains('[ ] beta'));
    });

    test(
      'arrows move the pointer and space toggles the current item',
      () async {
        Set<String>? committed;
        final tester = await _mount(
          MultiSelect<String>(
            items: const ['alpha', 'beta', 'gamma'],
            onCommit: (selected) => committed = selected,
          ),
        );
        await tester.sendArrowDown();
        await tester.sendKey(LogicalKey.space);
        await tester.pump();
        expect(tester.terminalState.getText(), contains('> [x] beta'));

        await tester.sendEnter();
        await tester.pump();
        expect(committed, {'beta'});
      },
    );

    test('a selects all and a again clears the selection', () async {
      Set<String>? committed;
      final tester = await _mount(
        MultiSelect<String>(
          items: const ['alpha', 'beta'],
          onCommit: (selected) => committed = selected,
        ),
      );
      await tester.sendKey(LogicalKey.keyA);
      await tester.pump();
      expect(tester.terminalState.getText(), contains('[x] alpha'));
      expect(tester.terminalState.getText(), contains('[x] beta'));

      await tester.sendKey(LogicalKey.keyA);
      await tester.pump();
      expect(tester.terminalState.getText(), contains('[ ] alpha'));

      await tester.sendEnter();
      await tester.pump();
      expect(committed, isEmpty);
    });

    test(
      'ctrl+a toggles all instead of typing into the search query',
      () async {
        final tester = await _mount(
          const MultiSelect<String>(
            items: ['alpha', 'beta'],
            searchEnabled: true,
          ),
        );
        await tester.sendKeyEvent(
          const KeyboardEvent(
            logicalKey: LogicalKey.keyA,
            character: 'a',
            modifiers: ModifierKeys(ctrl: true),
          ),
        );
        await tester.pump();

        final text = tester.terminalState.getText();
        expect(text, contains('Search: '));
        expect(text, isNot(contains('Search: a')));
        expect(text, contains('[x] alpha'));
        expect(text, contains('[x] beta'));
      },
    );

    test('enter commits the exact set', () async {
      Set<String>? committed;
      final tester = await _mount(
        MultiSelect<String>(
          items: const ['alpha', 'beta', 'gamma'],
          initialSelected: const {'gamma'},
          onCommit: (selected) => committed = selected,
        ),
      );
      await tester.sendKey(LogicalKey.space);
      await tester.sendEnter();
      await tester.pump();

      expect(committed, {'gamma', 'alpha'});
    });

    test('escape cancels without writing the working set', () async {
      Set<String>? committed;
      var cancelled = false;
      final tester = await _mount(
        MultiSelect<String>(
          items: const ['alpha', 'beta'],
          onCommit: (selected) => committed = selected,
          onCancel: () => cancelled = true,
        ),
      );
      await tester.sendKey(LogicalKey.space);
      await tester.pump();
      expect(tester.terminalState.getText(), contains('[x] alpha'));

      await tester.sendEscape();
      await tester.pump();
      expect(cancelled, isTrue);
      expect(committed, isNull);
    });

    test(
      'incremental search filters items and backspace restores them',
      () async {
        Set<String>? committed;
        final tester = await _mount(
          MultiSelect<String>(
            items: const ['alpha', 'beta', 'gamma'],
            searchEnabled: true,
            onCommit: (selected) => committed = selected,
          ),
        );
        await tester.enterText('ga');
        await tester.pump();
        expect(tester.terminalState.getText(), contains('gamma'));
        expect(tester.terminalState.getText(), isNot(contains('alpha')));
        expect(tester.terminalState.getText(), contains('Search: ga'));

        await tester.sendKey(LogicalKey.space);
        await tester.sendEnter();
        await tester.pump();
        expect(committed, {'gamma'});

        await tester.sendBackspace();
        await tester.sendBackspace();
        await tester.pump();
        expect(tester.terminalState.getText(), contains('alpha'));
      },
    );

    test('an empty item list commits an empty set without crashing', () async {
      Set<String>? committed;
      final tester = await _mount(
        MultiSelect<String>(
          items: const [],
          onCommit: (selected) => committed = selected,
        ),
      );
      await tester.sendArrowDown();
      await tester.sendKey(LogicalKey.space);
      await tester.sendEnter();
      await tester.pump();

      expect(committed, isEmpty);
    });
  });
}
