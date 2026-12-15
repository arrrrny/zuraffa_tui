import 'package:test/test.dart';
import 'package:zuraffa_tui/src/input/context_key_hints.dart';
import 'package:zuraffa_tui/src/input/key_map.dart';
import 'package:zuraffa_tui/src/widgets/key_hint_bar.dart';

void main() {
  group('ContextKeyHints', () {
    test('lists overlay bindings first and lets them shadow the screen', () {
      const hints = ContextKeyHints(
        screen: {'j': 'task.next', 'q': 'app.quit'},
        overlay: {'q': 'menu.close', 'enter': 'menu.choose'},
        labels: {
          'task.next': 'next',
          'app.quit': 'quit',
          'menu.close': 'close',
          'menu.choose': 'choose',
        },
      );

      expect(
        hints.entries().map((entry) => '${entry.keys}:${entry.label}'),
        <String>['q:close', 'enter:choose', 'j:next'],
      );
    });

    test('falls back to the action name when it has no label', () {
      const hints = ContextKeyHints(screen: {'x': 'custom.action'}, labels: {});

      expect(hints.entries().single.label, 'custom.action');
    });

    test('keeps the screen order when no overlay is active', () {
      const hints = ContextKeyHints(
        screen: {'g t': 'goto.tasks', 'a 1..9': 'task.assign'},
        labels: {'goto.tasks': 'tasks', 'task.assign': 'assign'},
      );

      expect(hints.entries().map((entry) => entry.keys), <String>[
        'g t',
        'a 1..9',
      ]);
    });

    test('returns an unmodifiable list', () {
      const hints = ContextKeyHints(screen: {'q': 'quit'});
      expect(
        () => hints.entries().add(const KeyHintEntry('x', 'x')),
        throwsUnsupportedError,
      );
    });

    test('follows KeyMap precedence when push order disagrees', () {
      final map = KeyMap()
        ..bind(KeyScope.board, 'j', 'task.next')
        ..bind(KeyScope.app, 'j', 'app.next')
        ..pushScope(KeyScope.board)
        ..pushScope(KeyScope.app);

      final hints = ContextKeyHints.fromKeyMap(map);

      expect(map.actionFor('j'), 'task.next');
      expect(hints.screen.keys, <String>['j']);
      expect(hints.screen['j'], 'task.next');
    });

    test('builds from a live KeyMap with the overlay layer first', () {
      final map = KeyMap()
        ..bind(KeyScope.board, 'j', 'task.next')
        ..bind(KeyScope.overlay('menu'), 'enter', 'menu.choose')
        ..pushScope(KeyScope.board)
        ..pushScope(KeyScope.overlay('menu'));

      final hints = ContextKeyHints.fromKeyMap(
        map,
        labels: {'task.next': 'next', 'menu.choose': 'choose'},
      );

      expect(hints.overlay.keys, <String>['enter']);
      expect(hints.screen.keys, <String>['j']);
      expect(
        hints.entries().map((entry) => '${entry.keys}:${entry.label}'),
        <String>['enter:choose', 'j:next'],
      );
    });
  });

  group('KeyHintEntry', () {
    test('is a value type', () {
      expect(
        const KeyHintEntry('a', 'assign'),
        const KeyHintEntry('a', 'assign'),
      );
      expect(
        const KeyHintEntry('a', 'assign'),
        isNot(const KeyHintEntry('a', 'add')),
      );
      expect(
        const KeyHintEntry('a', 'assign').hashCode,
        const KeyHintEntry('a', 'assign').hashCode,
      );
    });
  });
}
