import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// A tree node with value equality so the test can reason about identity the
/// way a real caller's entity would.
class _Node {
  const _Node(this.label, [this.children = const <_Node>[], this.detail]);

  final String label;
  final List<_Node> children;
  final String? detail;

  @override
  bool operator ==(Object other) => other is _Node && other.label == label;

  @override
  int get hashCode => label.hashCode;

  @override
  String toString() => label;
}

/// Whether [text] has a row whose trimmed content is exactly [label].
bool _hasRow(String text, String label) =>
    text.split('\n').any((line) => line.trim() == label);

/// Whether [text] has a cursor row (starting with `>`) containing [label].
bool _hasSelectedRow(String text, String label) => text
    .split('\n')
    .any((line) => line.startsWith('>') && line.contains(label));

Future<nocterm.NoctermTester> _pump(
  nocterm.Component tree, {
  nocterm.Size size = const nocterm.Size(40, 10),
}) async {
  final tester = await nocterm.NoctermTester.create(size: size);
  addTearDown(tester.dispose);
  await tester.pumpComponent(tree);
  await tester.pump();
  return tester;
}

void main() {
  group('TreeView (issue #14 — dependency / family navigation)', () {
    test('renders nested rows and hides children of collapsed nodes', () async {
      const tree = _Node('a', [_Node('a1'), _Node('a2')]);
      const other = _Node('b');
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [tree, other],
          labelOf: (node) => node.label,
          childrenOf: (node) => node.children,
          initiallyExpanded: {tree},
        ),
      );

      var text = tester.terminalState.getText();
      expect(text, contains('▾ a'));
      expect(text, contains('a1'));
      expect(text, contains('a2'));
      expect(_hasRow(text, 'b'), isTrue);

      // Collapse the expanded root with the left arrow.
      await tester.sendArrowLeft();
      await tester.pump();

      text = tester.terminalState.getText();
      expect(text, contains('▸ a'));
      expect(text, isNot(contains('a1')));
      expect(text, isNot(contains('a2')));
    });

    test('only visible rows are navigable', () async {
      const tree = _Node('a', [_Node('a1')]);
      const other = _Node('b');
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [tree, other],
          labelOf: (node) => node.label,
          childrenOf: (node) => node.children,
        ),
      );

      // The cursor starts on `a`; `a1` is hidden while `a` is collapsed, so
      // one down press lands on `b` instead of the invisible child.
      await tester.sendArrowDown();
      await tester.pump();
      expect(_hasSelectedRow(tester.terminalState.getText(), 'b'), isTrue);

      // Walking back up never reaches the hidden child either.
      await tester.sendArrowUp();
      await tester.pump();
      await tester.sendArrowUp();
      await tester.pump();
      expect(_hasSelectedRow(tester.terminalState.getText(), 'a'), isTrue);
    });

    test(
      'expanding shows children and keeps the cursor on the toggled node',
      () async {
        const tree = _Node('a', [_Node('a1'), _Node('a2')]);
        const other = _Node('b');
        final tester = await _pump(
          TreeView<_Node>(
            roots: const [tree, other],
            labelOf: (node) => node.label,
            childrenOf: (node) => node.children,
          ),
        );

        await tester.sendArrowRight();
        await tester.pump();

        var text = tester.terminalState.getText();
        expect(text, contains('> ▾ a'));
        expect(text, contains('a1'));

        // Walk into the children, then collapse: the cursor must return to the
        // toggled node, not stay on the now-hidden child.
        await tester.sendArrowDown();
        await tester.pump();
        expect(_hasSelectedRow(tester.terminalState.getText(), 'a1'), isTrue);

        await tester.sendArrowLeft();
        await tester.pump();
        await tester.sendArrowLeft();
        await tester.pump();

        text = tester.terminalState.getText();
        expect(text, contains('> ▸ a'));
        expect(text, isNot(contains('a1')));
      },
    );

    test('enter activates the selected node', () async {
      const tree = _Node('a', [_Node('a1')]);
      final activated = <_Node>[];
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [tree],
          labelOf: (node) => node.label,
          childrenOf: (node) => node.children,
          initiallyExpanded: {tree},
          onActivate: activated.add,
        ),
      );

      await tester.sendEnter();
      await tester.pump();
      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendEnter();
      await tester.pump();

      expect(activated, const [tree, _Node('a1')]);
    });

    test('lazy children load once and show a loading marker', () async {
      const root = _Node('root');
      const child = _Node('child');
      final completer = Completer<List<_Node>>();
      var calls = 0;

      final tester = await _pump(
        TreeView<_Node>(
          roots: const [root],
          labelOf: (node) => node.label,
          lazyChildrenOf: (node) {
            calls++;
            return completer.future;
          },
        ),
      );

      await tester.sendArrowRight();
      await tester.pump();

      var text = tester.terminalState.getText();
      expect(calls, 1);
      expect(text, contains('loading'));

      completer.complete(const [child]);
      await tester.pump();
      await tester.pump();

      text = tester.terminalState.getText();
      expect(text, contains('child'));
      expect(text, isNot(contains('loading')));

      // Collapse and re-expand: the loaded children are reused, not refetched.
      await tester.sendArrowLeft();
      await tester.pump();
      await tester.sendArrowRight();
      await tester.pump();

      text = tester.terminalState.getText();
      expect(calls, 1);
      expect(text, contains('child'));
    });

    test('renders the trailing detail and status badge', () async {
      const tree = _Node('a', [], '12 deps');
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [tree],
          labelOf: (node) => node.label,
          detailOf: (node) => node.detail,
          statusOf: (node) => TreeStatus.locked,
        ),
      );

      final text = tester.terminalState.getText();
      expect(text, contains('a'));
      expect(text, contains('12 deps'));
      expect(text, contains('locked'));
    });

    test('virtualizes over visible rows', () async {
      final roots = List<_Node>.generate(60, (i) => _Node('node-$i'));
      final tester = await _pump(
        TreeView<_Node>(roots: roots, labelOf: (node) => node.label),
        size: const nocterm.Size(40, 6),
      );

      // A far row outside the viewport is not built (lazy ListView).
      expect(tester.terminalState.getText(), isNot(contains('node-59')));

      for (var i = 0; i < 59; i++) {
        await tester.sendArrowDown();
        await tester.pump();
      }

      // Navigating to it built the row and kept the cursor visible.
      expect(
        _hasSelectedRow(tester.terminalState.getText(), 'node-59'),
        isTrue,
      );
    });

    test('renders a cyclic graph without overflowing the stack', () async {
      const a = _Node('a');
      const b = _Node('b');
      final graph = <_Node, List<_Node>>{
        a: const [b],
        b: const [a],
      };
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [a],
          labelOf: (node) => node.label,
          childrenOf: (node) => graph[node] ?? const [],
          initiallyExpanded: {a, b},
        ),
      );

      final text = tester.terminalState.getText();
      expect(text, contains('▾ a'));
      expect(text, contains('▾ b'));
    });

    test('a failed lazy load retries on the next expand', () async {
      const root = _Node('root');
      const child = _Node('child');
      var calls = 0;
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [root],
          labelOf: (node) => node.label,
          lazyChildrenOf: (node) {
            calls++;
            if (calls == 1) return Future<List<_Node>>.error(StateError('x'));
            return Future<List<_Node>>.value(const [child]);
          },
        ),
      );

      await tester.sendArrowRight();
      await tester.pump();
      await tester.pump();

      var text = tester.terminalState.getText();
      expect(calls, 1);
      expect(text, contains('▸ root'));
      expect(text, isNot(contains('loading')));

      await tester.sendArrowRight();
      await tester.pump();
      await tester.pump();

      text = tester.terminalState.getText();
      expect(calls, 2);
      expect(text, contains('▾ root'));
      expect(text, contains('child'));
    });

    test('a synchronous throw from the loader clears the marker', () async {
      const root = _Node('root');
      const child = _Node('child');
      var calls = 0;
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [root],
          labelOf: (node) => node.label,
          lazyChildrenOf: (node) {
            calls++;
            if (calls == 1) throw StateError('sync');
            return Future<List<_Node>>.value(const [child]);
          },
        ),
      );

      await tester.sendArrowRight();
      await tester.pump();
      await tester.pump();

      var text = tester.terminalState.getText();
      expect(text, isNot(contains('loading')));
      expect(text, contains('▸ root'));

      await tester.sendArrowRight();
      await tester.pump();
      await tester.pump();

      text = tester.terminalState.getText();
      expect(calls, 2);
      expect(text, contains('child'));
    });

    test('reports expansion changes', () async {
      const tree = _Node('a', [_Node('a1')]);
      final changes = <(String, bool)>[];
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [tree],
          labelOf: (node) => node.label,
          childrenOf: (node) => node.children,
          onExpansionChanged: (node, expanded) =>
              changes.add((node.label, expanded)),
        ),
      );

      await tester.sendArrowRight();
      await tester.pump();
      await tester.sendArrowLeft();
      await tester.pump();

      expect(changes, [('a', true), ('a', false)]);
    });

    test('ignores keys when it does not own focus', () async {
      const tree = _Node('a', [_Node('a1')]);
      final tester = await _pump(
        TreeView<_Node>(
          roots: const [tree],
          labelOf: (node) => node.label,
          childrenOf: (node) => node.children,
          focused: false,
        ),
      );

      await tester.sendArrowRight();
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('▸ a'));
      expect(text, isNot(contains('a1')));
    });

    test('renders nothing for empty roots', () async {
      final tester = await _pump(
        TreeView<_Node>(roots: const [], labelOf: (node) => node.label),
      );

      expect(tester.terminalState.getText().trim(), isEmpty);
    });
  });
}
