import 'package:test/test.dart';
import 'package:zuraffa_tui/src/input/key_map.dart';

void main() {
  group('KeyMap (issue #19)', () {
    group('scope precedence', () {
      test('overlay beats screen beats app', () {
        final map = KeyMap()
          ..bind(KeyScope.app, 'x', 'app.x')
          ..bind(KeyScope.board, 'x', 'board.x')
          ..bind(KeyScope.overlay('confirm'), 'x', 'overlay.x');

        map.pushScope(KeyScope.app);
        expect(map.handle('x')?.action, 'app.x');

        map.pushScope(KeyScope.board);
        expect(map.handle('x')?.action, 'board.x');

        map.pushScope(KeyScope.overlay('confirm'));
        expect(map.handle('x')?.action, 'overlay.x');

        map.popScope();
        expect(map.handle('x')?.action, 'board.x');
      });

      test('the most recently pushed scope wins at equal specificity', () {
        final map = KeyMap()
          ..bind(KeyScope.overlay('a'), 'x', 'a.x')
          ..bind(KeyScope.overlay('b'), 'x', 'b.x');
        map.pushScope(KeyScope.overlay('a'));
        map.pushScope(KeyScope.overlay('b'));
        expect(map.handle('x')?.action, 'b.x');
      });

      test('inactive scopes never answer', () {
        final map = KeyMap()..bind(KeyScope.board, 'x', 'board.x');
        map.pushScope(KeyScope.app);
        expect(map.handle('x'), isNull);
      });
    });

    group('multi-key sequences with a timeout', () {
      test('resolves a two-key sequence', () {
        final map = KeyMap()..bind(KeyScope.board, 'g t', 'goto.tasks');
        map.pushScope(KeyScope.board);

        expect(map.handle('g'), isNull, reason: 'g is a pending prefix');
        expect(map.pendingKeys, ['g']);

        final dispatch = map.handle('t');
        expect(dispatch?.action, 'goto.tasks');
        expect(dispatch?.sequence, 'g t');
        expect(map.pendingKeys, isEmpty);
      });

      test('a key arriving after the timeout resets the buffer', () {
        final map = KeyMap(sequenceTimeout: const Duration(milliseconds: 200))
          ..bind(KeyScope.board, 'g t', 'goto.tasks');
        map.pushScope(KeyScope.board);

        expect(map.handle('g'), isNull);
        expect(
          map.handle('t', sinceLastKey: const Duration(milliseconds: 500)),
          isNull,
          reason: 'the g prefix expired, so t alone matches nothing',
        );
        expect(map.pendingKeys, isEmpty);
      });

      test('expire resolves an exact match after the timeout', () {
        final map = KeyMap()
          ..bind(KeyScope.app, 'g', 'goto')
          ..bind(KeyScope.app, 'g t', 'goto.tasks');
        map.pushScope(KeyScope.app);

        expect(map.handle('g'), isNull, reason: 'g may still extend to g t');
        expect(map.expire()?.action, 'goto');
        expect(map.pendingKeys, isEmpty);
      });

      test('expire drops a dead prefix', () {
        final map = KeyMap()..bind(KeyScope.app, 'g t', 'goto.tasks');
        map.pushScope(KeyScope.app);

        expect(map.handle('g'), isNull);
        expect(map.expire(), isNull);
        expect(map.pendingKeys, isEmpty);
      });

      test('an unmatched key clears the buffer', () {
        final map = KeyMap()..bind(KeyScope.app, 'g t', 'goto.tasks');
        map.pushScope(KeyScope.app);

        expect(map.handle('g'), isNull);
        expect(map.handle('z'), isNull);
        expect(map.pendingKeys, isEmpty);
      });

      test('whitespace in a registered sequence is normalized', () {
        final map = KeyMap()..bind(KeyScope.app, '  g   t ', 'goto.tasks');
        map.pushScope(KeyScope.app);

        expect(map.handle('g'), isNull);
        expect(map.handle('t')?.action, 'goto.tasks');
      });
    });

    group('digit prefixes', () {
      test('buffers a digit after a prefix and dispatches its value', () {
        final map = KeyMap()..bind(KeyScope.board, 'a 1..9', 'task.assign');
        map.pushScope(KeyScope.board);

        expect(map.handle('a'), isNull);
        final dispatch = map.handle('3');
        expect(dispatch?.action, 'task.assign');
        expect(dispatch?.value, 3);
        expect(dispatch?.sequence, 'a 3');
      });

      test('a bare digit sequence dispatches the buffered lane', () {
        final map = KeyMap()..bind(KeyScope.board, '1..9', 'lane.select');
        map.pushScope(KeyScope.board);

        expect(map.handle('4')?.action, 'lane.select');
        expect(map.handle('4')?.value, 4);
      });

      test('0 is not a digit prefix', () {
        final map = KeyMap()..bind(KeyScope.board, '1..9', 'lane.select');
        map.pushScope(KeyScope.board);

        expect(map.handle('0'), isNull);
        expect(map.pendingKeys, isEmpty);
      });

      test('the digit buffer obeys the sequence timeout', () {
        final map = KeyMap(sequenceTimeout: const Duration(milliseconds: 200))
          ..bind(KeyScope.board, 'a 1..9', 'task.assign');
        map.pushScope(KeyScope.board);

        expect(map.handle('a'), isNull);
        expect(
          map.handle('3', sinceLastKey: const Duration(milliseconds: 500)),
          isNull,
        );
      });
    });

    group('conflict report', () {
      test('a key bound twice in one scope is reported at registration', () {
        final map = KeyMap();
        expect(map.bind(KeyScope.app, 'x', 'first'), isEmpty);

        final conflicts = map.bind(KeyScope.app, 'x', 'second');
        expect(conflicts, hasLength(1));
        expect(conflicts.single.sequence, 'x');
        expect(conflicts.single.scope, KeyScope.app);
        expect(conflicts.single.previousAction, 'first');
        expect(conflicts.single.action, 'second');
        expect(map.conflicts, hasLength(1));
      });

      test('the same key in different scopes is not a conflict', () {
        final map = KeyMap()
          ..bind(KeyScope.app, 'x', 'app.x')
          ..bind(KeyScope.board, 'x', 'board.x');
        expect(map.conflicts, isEmpty);
      });

      test('re-registering the same action is not a conflict', () {
        final map = KeyMap()
          ..bind(KeyScope.app, 'x', 'same')
          ..bind(KeyScope.app, 'x', 'same');
        expect(map.conflicts, isEmpty);
      });
    });

    group('queryable active key map', () {
      test('hints list what works, most specific scope first', () {
        final map = KeyMap()
          ..bind(KeyScope.app, 'q', 'app.quit')
          ..bind(KeyScope.board, 'x', 'board.select')
          ..bind(KeyScope.overlay('help'), 'g h', 'help.home')
          ..bind(KeyScope.overlay('help'), 'x', 'help.close');

        map.pushScope(KeyScope.app);
        expect(map.hints().map((h) => h.sequence), ['q']);

        map.pushScope(KeyScope.board);
        expect(map.hints().map((h) => h.sequence), ['x', 'q']);

        map.pushScope(KeyScope.overlay('help'));
        final hints = map.hints();
        expect(hints.first.scope, KeyScope.overlay('help'));
        expect(
          hints.where((h) => h.sequence == 'x'),
          hasLength(1),
          reason: 'the overlay shadowing of x must collapse to one hint',
        );
        expect(hints.firstWhere((h) => h.sequence == 'x').action, 'help.close');
        expect(hints.map((h) => h.sequence), ['g h', 'x', 'q']);
      });

      test('actionFor resolves a full sequence by precedence', () {
        final map = KeyMap()
          ..bind(KeyScope.app, 'g t', 'app.goto')
          ..bind(KeyScope.board, 'g t', 'board.goto');
        map.pushScope(KeyScope.app);
        expect(map.actionFor('g t'), 'app.goto');
        map.pushScope(KeyScope.board);
        expect(map.actionFor('g t'), 'board.goto');
      });

      test('actionFor resolves a digit-slot sequence', () {
        final map = KeyMap()..bind(KeyScope.board, 'a 1..9', 'task.assign');
        map.pushScope(KeyScope.board);
        expect(map.actionFor('a 3'), 'task.assign');
        expect(map.actionFor('a 0'), isNull, reason: '0 is not a digit slot');
      });
    });

    group('binding maintenance', () {
      test('unbind removes a normalized binding and reports it', () {
        final map = KeyMap()..bind(KeyScope.app, 'g t', 'goto.tasks');
        expect(map.bindingsFor(KeyScope.app), {'g t': 'goto.tasks'});
        expect(map.unbind(KeyScope.app, '  g   t '), isTrue);
        expect(map.bindingsFor(KeyScope.app), isEmpty);
        expect(map.unbind(KeyScope.app, 'g t'), isFalse);
      });

      test('bindingsFor is empty for a scope with no bindings', () {
        final map = KeyMap();
        expect(map.bindingsFor(KeyScope.board), isEmpty);
      });

      test('bindingsFor is an unmodifiable view', () {
        final map = KeyMap()..bind(KeyScope.app, 'x', 'app.x');
        expect(
          () => map.bindingsFor(KeyScope.app)['y'] = 'app.y',
          throwsUnsupportedError,
        );
      });

      test('reset drops the buffered keys', () {
        final map = KeyMap()..bind(KeyScope.app, 'g t', 'goto.tasks');
        map.pushScope(KeyScope.app);
        expect(map.handle('g'), isNull);
        expect(map.pendingKeys, ['g']);
        map.reset();
        expect(map.pendingKeys, isEmpty);
      });

      test('activeScopes lists the pushed scopes in order', () {
        final map = KeyMap();
        map.pushScope(KeyScope.app);
        map.pushScope(KeyScope.board);
        expect(map.activeScopes, [KeyScope.app, KeyScope.board]);
      });

      test('activeScopes is an unmodifiable view', () {
        final map = KeyMap()..pushScope(KeyScope.app);
        expect(
          () => map.activeScopes.add(KeyScope.board),
          throwsUnsupportedError,
        );
      });
    });

    group('scope stack', () {
      test('popScope removes the named scope', () {
        final map = KeyMap();
        map.pushScope(KeyScope.app);
        map.pushScope(KeyScope.board);
        expect(map.popScope(KeyScope.app), isTrue);
        expect(map.activeScopes, [KeyScope.board]);
      });

      test('popping an empty stack is a no-op', () {
        final map = KeyMap();
        expect(map.popScope(), isFalse);
        expect(map.activeScopes, isEmpty);
      });

      test('popping a scope drops the buffered prefix', () {
        final map = KeyMap()..bind(KeyScope.board, 'g t', 'board.goto');
        map.pushScope(KeyScope.board);
        expect(map.handle('g'), isNull);
        expect(map.pendingKeys, ['g']);

        expect(map.popScope(), isTrue);
        expect(map.pendingKeys, isEmpty);
        expect(map.handle('t'), isNull);
      });

      test('pushing a scope drops the buffered prefix', () {
        final map = KeyMap()..bind(KeyScope.app, 'g t', 'app.goto');
        map.pushScope(KeyScope.app);
        expect(map.handle('g'), isNull);
        expect(map.pendingKeys, ['g']);

        map.pushScope(KeyScope.board);
        expect(map.pendingKeys, isEmpty);
      });
    });
  });
}
