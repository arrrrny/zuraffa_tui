import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/input/key_map.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// A page with mutable state, so a test can prove whether the pager kept its
/// state object alive across a tab switch or rebuilt it from scratch.
class _CounterPage extends nocterm.StatefulComponent {
  const _CounterPage({super.key});

  @override
  nocterm.State<_CounterPage> createState() => CounterPageState();
}

class CounterPageState extends nocterm.State<_CounterPage> {
  int count = 0;

  void increment() => setState(() => count++);

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
      nocterm.Text('counter:$count');
}

/// Delivers one character key exactly as the runtime does: the logical key
/// plus the character payload, followed by a frame.
Future<void> _press(nocterm.NoctermTester tester, String key) async {
  final logical =
      nocterm.LogicalKey.fromCharacter(key) ??
      nocterm.LogicalKey(key.runes.first, 'char($key)');
  await tester.sendKeyEvent(
    nocterm.KeyboardEvent(logicalKey: logical, character: key),
  );
  await tester.pump();
}

Future<nocterm.NoctermTester> _tester() async {
  final tester = await nocterm.NoctermTester.create(
    size: const nocterm.Size(40, 10),
  );
  addTearDown(tester.dispose);
  return tester;
}

void main() {
  group('TabBar (issue #10)', () {
    test('names every tab and marks the active one', () async {
      final tester = await _tester();

      await tester.pumpComponent(
        const TabBar(labels: ['Lanes', 'Schedule', 'Machines'], activeIndex: 1),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('Lanes'));
      expect(text, contains('[Schedule]'));
      expect(text, contains('Machines'));
      expect(text, isNot(contains('[Lanes]')));
    });

    test('shows digit slots when showDigits is set', () async {
      final tester = await _tester();

      await tester.pumpComponent(
        const TabBar(
          labels: ['Lanes', 'Schedule'],
          activeIndex: 0,
          showDigits: true,
        ),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('[1:Lanes]'));
      expect(text, contains('2:Schedule'));
    });

    test('renders an empty strip for an empty tab list', () async {
      final tester = await _tester();

      await tester.pumpComponent(const TabBar(labels: [], activeIndex: 0));
      await tester.pump();

      expect(tester.terminalState.getText().trim(), isEmpty);
    });
  });

  group('TabView (issue #10)', () {
    test('builds only the active page', () async {
      final tester = await _tester();
      final built = <String>[];

      await tester.pumpComponent(
        TabView(
          pages: [
            TabPage(
              label: 'A',
              builder: () {
                built.add('A');
                return const nocterm.Text('page-a');
              },
            ),
            TabPage(
              label: 'B',
              builder: () {
                built.add('B');
                return const nocterm.Text('page-b');
              },
            ),
            TabPage(
              label: 'C',
              builder: () {
                built.add('C');
                return const nocterm.Text('page-c');
              },
            ),
          ],
        ),
      );
      await tester.pump();

      expect(built, ['A']);
      expect(tester.terminalState.getText(), contains('page-a'));
      expect(tester.terminalState.getText(), isNot(contains('page-b')));

      await _press(tester, ']');
      expect(built, ['A', 'B']);
      expect(tester.terminalState.getText(), contains('page-b'));
      expect(tester.terminalState.getText(), isNot(contains('page-a')));
      expect(tester.terminalState.getText(), isNot(contains('page-c')));
    });

    test(
      'wraps forward from the last tab and backward from the first',
      () async {
        final tester = await _tester();

        await tester.pumpComponent(
          TabView(
            pages: [
              TabPage(label: 'A', builder: () => const nocterm.Text('page-a')),
              TabPage(label: 'B', builder: () => const nocterm.Text('page-b')),
              TabPage(label: 'C', builder: () => const nocterm.Text('page-c')),
            ],
          ),
        );
        await tester.pump();
        expect(tester.terminalState.getText(), contains('[A]'));

        // Backward from the first wraps to the last.
        await _press(tester, '[');
        expect(tester.terminalState.getText(), contains('[C]'));
        expect(tester.terminalState.getText(), contains('page-c'));

        // Forward from the last wraps to the first.
        await _press(tester, ']');
        expect(tester.terminalState.getText(), contains('[A]'));
        expect(tester.terminalState.getText(), contains('page-a'));
      },
    );

    test('digit keys jump to a tab only when showDigits is set', () async {
      final tester = await _tester();

      await tester.pumpComponent(
        TabView(
          showDigits: true,
          pages: [
            TabPage(label: 'A', builder: () => const nocterm.Text('page-a')),
            TabPage(label: 'B', builder: () => const nocterm.Text('page-b')),
            TabPage(label: 'C', builder: () => const nocterm.Text('page-c')),
          ],
        ),
      );
      await tester.pump();

      await _press(tester, '3');
      expect(tester.terminalState.getText(), contains('[3:C]'));
      expect(tester.terminalState.getText(), contains('page-c'));

      // A digit with no matching tab is ignored.
      await _press(tester, '9');
      expect(tester.terminalState.getText(), contains('[3:C]'));
    });

    test('digits are left to the page when showDigits is off', () async {
      final tester = await _tester();

      await tester.pumpComponent(
        TabView(
          pages: [
            TabPage(label: 'A', builder: () => const nocterm.Text('page-a')),
            TabPage(label: 'B', builder: () => const nocterm.Text('page-b')),
          ],
        ),
      );
      await tester.pump();

      await _press(tester, '2');
      expect(tester.terminalState.getText(), contains('[A]'));
      expect(tester.terminalState.getText(), contains('page-a'));
    });

    test('discards a page\'s state on switch by default', () async {
      final tester = await _tester();
      final counterKey = nocterm.GlobalKey<CounterPageState>();

      await tester.pumpComponent(
        TabView(
          initialIndex: 1,
          pages: [
            TabPage(label: 'A', builder: () => const nocterm.Text('page-a')),
            TabPage(
              label: 'B',
              builder: () => _CounterPage(key: counterKey),
            ),
            TabPage(label: 'C', builder: () => const nocterm.Text('page-c')),
          ],
        ),
      );
      await tester.pump();

      final first = counterKey.currentState!;
      first.increment();
      await tester.pump();
      expect(tester.terminalState.getText(), contains('counter:1'));

      await _press(tester, ']');
      expect(tester.terminalState.getText(), isNot(contains('counter:1')));
      await _press(tester, '[');

      expect(counterKey.currentState, isNot(same(first)));
      expect(tester.terminalState.getText(), contains('counter:0'));
    });

    test(
      'keeps a page\'s state across switches when keepAlive is set',
      () async {
        final tester = await _tester();
        final counterKey = nocterm.GlobalKey<CounterPageState>();
        final built = <String>[];

        await tester.pumpComponent(
          TabView(
            initialIndex: 1,
            keepAlive: true,
            pages: [
              TabPage(
                label: 'A',
                builder: () {
                  built.add('A');
                  return const nocterm.Text('page-a');
                },
              ),
              TabPage(
                label: 'B',
                builder: () {
                  built.add('B');
                  return _CounterPage(key: counterKey);
                },
              ),
              TabPage(
                label: 'C',
                builder: () {
                  built.add('C');
                  return const nocterm.Text('page-c');
                },
              ),
            ],
          ),
        );
        await tester.pump();

        final first = counterKey.currentState!;
        first.increment();
        await tester.pump();
        expect(tester.terminalState.getText(), contains('counter:1'));

        // Away: the page is kept alive but not painted.
        await _press(tester, ']');
        expect(tester.terminalState.getText(), contains('page-c'));
        expect(tester.terminalState.getText(), isNot(contains('counter:1')));

        // Back: same state object, same counter.
        await _press(tester, '[');
        expect(counterKey.currentState, same(first));
        expect(tester.terminalState.getText(), contains('counter:1'));

        // Kept pages rebuild from their builder every frame: the content is
        // fresh while the keyed element preserves the state.
        expect(built.toSet(), {'B', 'C'});
      },
    );

    test(
      'renders the active page\'s key hints and swaps them on switch',
      () async {
        final tester = await _tester();

        await tester.pumpComponent(
          TabView(
            pages: [
              const TabPage(
                label: 'A',
                hints: [
                  KeyHint(
                    scope: KeyScope.board,
                    sequence: 'j',
                    action: 'move.down',
                  ),
                ],
                builder: _hintPageA,
              ),
              const TabPage(
                label: 'B',
                hints: [
                  KeyHint(
                    scope: KeyScope.board,
                    sequence: 'k',
                    action: 'move.up',
                  ),
                ],
                builder: _hintPageB,
              ),
            ],
          ),
        );
        await tester.pump();

        expect(tester.terminalState.getText(), contains('j move.down'));
        expect(tester.terminalState.getText(), isNot(contains('k move.up')));

        await _press(tester, ']');
        expect(tester.terminalState.getText(), contains('k move.up'));
        expect(tester.terminalState.getText(), isNot(contains('j move.down')));
      },
    );

    test('a page\'s own keys are handled before the pager\'s', () async {
      final tester = await _tester();

      await tester.pumpComponent(
        TabView(
          pages: [
            TabPage(label: 'A', builder: () => const _KeyPage()),
            TabPage(label: 'B', builder: () => const nocterm.Text('page-b')),
          ],
        ),
      );
      await tester.pump();

      // The page's Focusable consumed 'x' …
      await _press(tester, 'x');
      expect(tester.terminalState.getText(), contains('page-x'));
      // … while ']' bubbles up to the pager.
      await _press(tester, ']');
      expect(tester.terminalState.getText(), contains('page-b'));
    });

    test('ignores pager keys when focused is false', () async {
      final tester = await _tester();

      await tester.pumpComponent(
        TabView(
          focused: false,
          showDigits: true,
          pages: [
            TabPage(label: 'A', builder: () => const nocterm.Text('page-a')),
            TabPage(label: 'B', builder: () => const nocterm.Text('page-b')),
            TabPage(label: 'C', builder: () => const nocterm.Text('page-c')),
          ],
        ),
      );
      await tester.pump();

      await _press(tester, ']');
      await _press(tester, '3');
      expect(tester.terminalState.getText(), contains('[1:A]'));
      expect(tester.terminalState.getText(), contains('page-a'));
      expect(tester.terminalState.getText(), isNot(contains('page-b')));
    });

    test('reports every change through onChanged', () async {
      final tester = await _tester();
      final seen = <int>[];

      await tester.pumpComponent(
        TabView(
          onChanged: seen.add,
          pages: [
            TabPage(label: 'A', builder: () => const nocterm.Text('page-a')),
            TabPage(label: 'B', builder: () => const nocterm.Text('page-b')),
            TabPage(label: 'C', builder: () => const nocterm.Text('page-c')),
          ],
        ),
      );
      await tester.pump();

      await _press(tester, ']');
      await _press(tester, ']');
      // The wrap from the last tab back to the first is a change too.
      await _press(tester, ']');
      expect(seen, [1, 2, 0]);
    });

    test('renders nothing for an empty page list and ignores keys', () async {
      final tester = await _tester();

      await tester.pumpComponent(const TabView(pages: []));
      await tester.pump();
      expect(tester.terminalState.getText().trim(), isEmpty);

      await _press(tester, ']');
      expect(tester.terminalState.getText().trim(), isEmpty);
    });

    test('a kept page rebuilds with updated props', () async {
      final tester = await _tester();
      final hostKey = nocterm.GlobalKey<_HostState>();
      var value = 'v1';

      await tester.pumpComponent(
        _Host(
          key: hostKey,
          buildChild: (_) => TabView(
            keepAlive: true,
            pages: [
              TabPage(label: 'A', builder: () => nocterm.Text('A-$value')),
              TabPage(label: 'B', builder: () => const nocterm.Text('page-b')),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(tester.terminalState.getText(), contains('A-v1'));

      // Visit B so A is kept while inactive, then update A's prop.
      await _press(tester, ']');
      value = 'v2';
      hostKey.currentState!.refresh();
      await tester.pump();
      expect(tester.terminalState.getText(), contains('page-b'));

      await _press(tester, '[');
      expect(tester.terminalState.getText(), contains('A-v2'));
      expect(tester.terminalState.getText(), isNot(contains('A-v1')));
    });

    test('a kept page follows its page across a reorder', () async {
      final tester = await _tester();
      final hostKey = nocterm.GlobalKey<_HostState>();
      final counterKey = nocterm.GlobalKey<CounterPageState>();
      var pages = <TabPage>[
        const TabPage(
          key: nocterm.ValueKey<String>('a'),
          label: 'A',
          builder: _textPageA,
        ),
        TabPage(
          key: const nocterm.ValueKey<String>('b'),
          label: 'B',
          builder: () => _CounterPage(key: counterKey),
        ),
      ];

      await tester.pumpComponent(
        _Host(
          key: hostKey,
          buildChild: (_) =>
              TabView(initialIndex: 1, keepAlive: true, pages: pages),
        ),
      );
      await tester.pump();

      final counter = counterKey.currentState!;
      counter.increment();
      await tester.pump();
      expect(tester.terminalState.getText(), contains('counter:1'));

      // Reorder: index 1 is now page A, and page B (with its state) moves to
      // index 0 instead of being rendered under A's tab.
      pages = [pages[1], pages[0]];
      hostKey.currentState!.refresh();
      await tester.pump();
      expect(tester.terminalState.getText(), contains('page-a'));
      expect(tester.terminalState.getText(), isNot(contains('counter:1')));

      await _press(tester, '[');
      expect(counterKey.currentState, same(counter));
      expect(tester.terminalState.getText(), contains('counter:1'));
    });
  });
}

nocterm.Component _textPageA() => const nocterm.Text('page-a');

/// A host whose props a test can change, so a [TabView] below it is updated
/// in place (`pumpComponent` remounts the root, discarding its state).
class _Host extends nocterm.StatefulComponent {
  const _Host({super.key, required this.buildChild});

  final nocterm.Component Function(_HostState state) buildChild;

  @override
  nocterm.State<_Host> createState() => _HostState();
}

class _HostState extends nocterm.State<_Host> {
  void refresh() => setState(() {});

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
      component.buildChild(this);
}

nocterm.Component _hintPageA() => const nocterm.Text('page-a');
nocterm.Component _hintPageB() => const nocterm.Text('page-b');

/// A page that owns the `x` key through its own [nocterm.Focusable].
class _KeyPage extends nocterm.StatefulComponent {
  const _KeyPage();

  @override
  nocterm.State<_KeyPage> createState() => _KeyPageState();
}

class _KeyPageState extends nocterm.State<_KeyPage> {
  bool _hit = false;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Focusable(
      focused: true,
      onKeyEvent: (event) {
        if (event.character == 'x') {
          setState(() => _hit = true);
          return true;
        }
        return false;
      },
      child: nocterm.Text(_hit ? 'page-x' : 'page-a'),
    );
  }
}
