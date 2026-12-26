import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/config/tui_config.dart';
import 'package:zuraffa_tui/src/core/component.dart';
import 'package:zuraffa_tui/src/core/stateful_screen.dart';
import 'package:zuraffa_tui/src/routing/tui_app.dart';
import 'package:zuraffa_tui/src/routing/tui_session.dart';

import '../../helpers/tui_harness.dart';

/// The caller-owned shared state object the app injects into every screen.
class _AppState {
  _AppState(this.user);

  String user;
}

/// A screen with no behaviour of its own: renders one label.
class _LabelScreen extends Screen {
  const _LabelScreen(this.label);

  final String label;

  @override
  nocterm.Component build(nocterm.BuildContext context) => nocterm.Text(label);
}

/// Reads the session scope and renders the shared state it carries.
class _SessionEchoScreen extends Screen {
  const _SessionEchoScreen(this.label, this.onSession);

  final String label;
  final void Function(TuiSessionScope session)? onSession;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final session = TuiSessionScope.of(context);
    onSession?.call(session);
    final state = session.state as _AppState;
    return nocterm.Text('$label user=${state.user}');
  }
}

/// A stateful route target: the shell's route table accepts any component.
class _StatefulLabelScreen extends StatefulScreen {
  const _StatefulLabelScreen();

  @override
  TuiScreenState createState() => _StatefulLabelScreenState();
}

class _StatefulLabelScreenState extends TuiScreenState<_StatefulLabelScreen> {
  @override
  nocterm.Component buildScreen(nocterm.BuildContext context) =>
      const nocterm.Text('stateful-screen');
}

Map<String, TuiScreenBuilder> _routes() => {
  'tasks': (request) => _LabelScreen(
    'tasks-screen${request.argument == null ? '' : ':${request.argument}'}',
  ),
  'detail': (_) => const _LabelScreen('detail-screen'),
  'settings': (_) => const _LabelScreen('settings-screen'),
};

void main() {
  group('TuiApp route stack (issue #16)', () {
    test('push, pop and replace maintain the back stack', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final key = nocterm.GlobalKey<TuiAppState>();

      await harness.mount(TuiApp(key: key, routes: _routes()));
      await harness.pumpAndSettle();
      final app = key.currentState!;

      expect(app.canPop, isFalse);
      expect(app.current.path, 'home');
      expect(harness.lastFrameText, contains('Home'));

      app.push('tasks');
      await harness.pumpAndSettle();
      expect(app.stack.map((request) => request.path).toList(), [
        'home',
        'tasks',
      ]);
      expect(harness.lastFrameText, contains('tasks-screen'));
      expect(harness.lastFrameText, isNot(contains('Home')));

      app.push('detail');
      await harness.pumpAndSettle();
      expect(app.stack.map((request) => request.path).toList(), [
        'home',
        'tasks',
        'detail',
      ]);
      expect(harness.lastFrameText, contains('detail-screen'));

      expect(app.pop(), isTrue);
      await harness.pumpAndSettle();
      expect(app.stack.map((request) => request.path).toList(), [
        'home',
        'tasks',
      ]);
      expect(harness.lastFrameText, contains('tasks-screen'));

      app.replace('settings');
      await harness.pumpAndSettle();
      expect(app.stack.map((request) => request.path).toList(), [
        'home',
        'settings',
      ]);
      expect(harness.lastFrameText, contains('settings-screen'));

      expect(app.pop(), isTrue);
      await harness.pumpAndSettle();
      expect(app.canPop, isFalse);
      expect(harness.lastFrameText, contains('Home'));
      expect(app.pop(), isFalse);
    });

    test('shared app state is visible on every screen', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final key = nocterm.GlobalKey<TuiAppState>();
      final state = _AppState('ada');
      final seen = <TuiSessionScope>[];

      await harness.mount(
        TuiApp(
          key: key,
          state: state,
          routes: {
            'tasks': (_) =>
                _SessionEchoScreen('tasks', (session) => seen.add(session)),
            'detail': (_) =>
                _SessionEchoScreen('detail', (session) => seen.add(session)),
          },
        ),
      );
      await harness.pumpAndSettle();
      final app = key.currentState!;

      app.push('tasks');
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('tasks user=ada'));

      app.push('detail');
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('detail user=ada'));

      expect(seen, isNotEmpty);
      for (final session in seen) {
        expect(identical(session.state, state), isTrue);
        expect(identical(session.app, app), isTrue);
      }
    });

    test(
      'deep-link entry opens the named route with home beneath it',
      () async {
        final harness = TuiHarness(size: const nocterm.Size(40, 8));
        addTearDown(harness.dispose);
        final key = nocterm.GlobalKey<TuiAppState>();

        await harness.mount(
          TuiApp(key: key, initialRoute: 'tasks/123', routes: _routes()),
        );
        await harness.pumpAndSettle();
        final app = key.currentState!;

        expect(app.current.name, 'tasks');
        expect(app.current.argument, '123');
        expect(app.current.path, 'tasks/123');
        expect(app.stack.map((request) => request.name).toList(), [
          'home',
          'tasks',
        ]);
        expect(harness.lastFrameText, contains('tasks-screen:123'));

        expect(app.pop(), isTrue);
        await harness.pumpAndSettle();
        expect(harness.lastFrameText, contains('Home'));
      },
    );

    test('an unknown deep link falls back to the home route', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final key = nocterm.GlobalKey<TuiAppState>();

      await harness.mount(
        TuiApp(key: key, initialRoute: 'nowhere/1', routes: _routes()),
      );
      await harness.pumpAndSettle();

      expect(key.currentState!.stack, hasLength(1));
      expect(key.currentState!.current.path, 'home');
    });

    test(
      'the --route config flag deep-links through TuiApp.fromConfig',
      () async {
        final config = TuiConfigAccess.load(
          args: ['--route', 'tasks/123'],
          environment: const {},
        );
        expect(config.route, 'tasks/123');

        final harness = TuiHarness(size: const nocterm.Size(40, 8));
        addTearDown(harness.dispose);
        final key = nocterm.GlobalKey<TuiAppState>();

        await harness.mount(
          TuiApp.fromConfig(config, key: key, routes: _routes()),
        );
        await harness.pumpAndSettle();

        expect(key.currentState!.current.path, 'tasks/123');
        expect(harness.lastFrameText, contains('tasks-screen:123'));
      },
    );

    test('overlays are app-scoped by default and route-scoped overlays pop '
        'with their route', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final key = nocterm.GlobalKey<TuiAppState>();

      await harness.mount(TuiApp(key: key, routes: _routes()));
      await harness.pumpAndSettle();
      final app = key.currentState!;

      final appEntry = app.showOverlay(
        (context) => nocterm.Positioned(
          left: 0,
          top: 2,
          child: nocterm.Text('app-overlay'),
        ),
      );
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('app-overlay'));

      app.push('tasks');
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('tasks-screen'));
      expect(harness.lastFrameText, contains('app-overlay'));

      app.showOverlay(
        (context) => nocterm.Positioned(
          left: 0,
          top: 3,
          child: nocterm.Text('route-overlay'),
        ),
        scope: TuiOverlayScope.route,
      );
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('route-overlay'));

      expect(app.pop(), isTrue);
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('Home'));
      expect(harness.lastFrameText, isNot(contains('route-overlay')));
      expect(harness.lastFrameText, contains('app-overlay'));

      app.hideOverlay(appEntry);
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, isNot(contains('app-overlay')));
    });

    test('a stateful screen is a valid route target', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final key = nocterm.GlobalKey<TuiAppState>();

      await harness.mount(
        TuiApp(
          key: key,
          routes: {'counter': (_) => const _StatefulLabelScreen()},
        ),
      );
      await harness.pumpAndSettle();

      key.currentState!.push('counter');
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('stateful-screen'));
    });

    test(
      'route-scoped overlays hide under a pushed route and return on pop',
      () async {
        final harness = TuiHarness(size: const nocterm.Size(40, 8));
        addTearDown(harness.dispose);
        final key = nocterm.GlobalKey<TuiAppState>();

        await harness.mount(TuiApp(key: key, routes: _routes()));
        await harness.pumpAndSettle();
        final app = key.currentState!;

        app.push('tasks');
        await harness.pumpAndSettle();
        app.showOverlay(
          (context) => nocterm.Positioned(
            left: 0,
            top: 3,
            child: nocterm.Text('route-overlay'),
          ),
          scope: TuiOverlayScope.route,
        );
        await harness.pumpAndSettle();
        expect(harness.lastFrameText, contains('route-overlay'));

        app.push('detail');
        await harness.pumpAndSettle();
        expect(harness.lastFrameText, contains('detail-screen'));
        expect(harness.lastFrameText, isNot(contains('route-overlay')));

        app.pop();
        await harness.pumpAndSettle();
        expect(harness.lastFrameText, contains('tasks-screen'));
        expect(harness.lastFrameText, contains('route-overlay'));
      },
    );

    test('replace removes the replaced route overlays for good', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final key = nocterm.GlobalKey<TuiAppState>();

      await harness.mount(TuiApp(key: key, routes: _routes()));
      await harness.pumpAndSettle();
      final app = key.currentState!;

      app.push('tasks');
      await harness.pumpAndSettle();
      app.showOverlay(
        (context) => nocterm.Positioned(
          left: 0,
          top: 3,
          child: nocterm.Text('route-overlay'),
        ),
        scope: TuiOverlayScope.route,
      );
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('route-overlay'));

      app.replace('settings');
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('settings-screen'));
      expect(harness.lastFrameText, isNot(contains('route-overlay')));

      app.pop();
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('Home'));
      expect(harness.lastFrameText, isNot(contains('route-overlay')));
    });

    test(
      'hideOverlay drops a route-scoped entry so it never returns',
      () async {
        final harness = TuiHarness(size: const nocterm.Size(40, 8));
        addTearDown(harness.dispose);
        final key = nocterm.GlobalKey<TuiAppState>();

        await harness.mount(TuiApp(key: key, routes: _routes()));
        await harness.pumpAndSettle();
        final app = key.currentState!;

        app.push('tasks');
        await harness.pumpAndSettle();
        final entry = app.showOverlay(
          (context) => nocterm.Positioned(
            left: 0,
            top: 3,
            child: nocterm.Text('route-overlay'),
          ),
          scope: TuiOverlayScope.route,
        );
        await harness.pumpAndSettle();
        expect(harness.lastFrameText, contains('route-overlay'));

        app.hideOverlay(entry);
        await harness.pumpAndSettle();
        expect(harness.lastFrameText, isNot(contains('route-overlay')));

        app.push('detail');
        await harness.pumpAndSettle();
        app.pop();
        await harness.pumpAndSettle();
        expect(harness.lastFrameText, isNot(contains('route-overlay')));
      },
    );

    test('updateSession rebuilds screens on a mutated state', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 8));
      addTearDown(harness.dispose);
      final key = nocterm.GlobalKey<TuiAppState>();
      final state = _AppState('ada');

      await harness.mount(
        TuiApp(
          key: key,
          state: state,
          routes: {'tasks': (_) => const _SessionEchoScreen('tasks', null)},
        ),
      );
      await harness.pumpAndSettle();
      final app = key.currentState!;

      app.push('tasks');
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('tasks user=ada'));

      state.user = 'bob';
      app.updateSession(state);
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('tasks user=bob'));
    });

    test(
      'Escape and q pop, and at the root they invoke the exit action',
      () async {
        var exits = 0;
        final harness = TuiHarness(size: const nocterm.Size(40, 8));
        addTearDown(harness.dispose);
        final key = nocterm.GlobalKey<TuiAppState>();

        await harness.mount(
          TuiApp(key: key, routes: _routes(), onExitAtRoot: () => exits++),
        );
        await harness.pumpAndSettle();
        final app = key.currentState!;

        app.push('tasks');
        await harness.pumpAndSettle();
        await harness.press('escape');
        expect(app.current.path, 'home');
        expect(exits, 0);

        app.push('tasks');
        await harness.pumpAndSettle();
        await harness.press(nocterm.LogicalKey.fromCharacter('q')!);
        expect(app.current.path, 'home');
        expect(exits, 0);

        await harness.press(nocterm.LogicalKey.fromCharacter('q')!);
        expect(exits, 1);
      },
    );
  });
}
