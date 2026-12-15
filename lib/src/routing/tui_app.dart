/// The app shell of a Zuraffa TUI: route table, navigation stack, shared
/// session state and the overlay host (issue #16).
library;

import 'package:nocterm/nocterm.dart' as nocterm;

import '../config/tui_config.dart';
import '../core/component.dart';
import '../core/stateful_screen.dart';
import 'tui_route.dart';
import 'tui_session.dart';

export 'tui_route.dart';

/// Where an overlay entry lives on the navigation stack.
enum TuiOverlayScope {
  /// Belongs to the app: survives route pushes and pops.
  app,

  /// Belongs to the route that opened it: removed when that route is popped.
  route,
}

/// The default screen of the shell's [TuiRouteRequest.home] route.
///
/// An app overrides it with [TuiApp.home] or a `home` entry in the route
/// table.
class HomeRoute extends Screen {
  const HomeRoute({
    super.key,
    this.title = 'Zuraffa TUI',
    this.routes = const <String>[],
  });

  /// Heading rendered at the top of the home screen.
  final String title;

  /// Route names the shell can navigate to, listed under the heading.
  final List<String> routes;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Column(
      children: [
        nocterm.Text(title),
        const nocterm.Text('Home'),
        if (routes.isNotEmpty) const nocterm.Text('Routes:'),
        for (final route in routes) nocterm.Text('  $route'),
        const nocterm.Text('Escape/q: back'),
      ],
    );
  }
}

class _RouteFrame {
  const _RouteFrame({required this.id, required this.request, this.builder});

  final int id;
  final TuiRouteRequest request;
  final TuiScreenBuilder? builder;
}

class _UnknownRouteScreen extends Screen {
  const _UnknownRouteScreen(this.path);

  final String path;

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
      nocterm.Text('Unknown route: $path');
}

/// The app shell: a route table, a navigation stack, the shared session state
/// and an overlay host.
///
/// The caller registers one screen builder per route name and hands the shell
/// an optional state object it owns. Every screen is mounted under a
/// [TuiSessionScope] carrying that state and the router, and the shell hosts
/// the overlays screens insert.
///
/// ```dart
/// final app = TuiApp(
///   state: BoardState(),
///   routes: {
///     'tasks': (request) => TasksScreen(id: request.argument),
///     'lanes': (_) => const LanesScreen(),
///   },
/// );
/// await ZuraffaTui.run(app);
/// ```
///
/// Escape and `q` are the back keys: they pop the stack, and at the root they
/// invoke [onExitAtRoot] (nothing by default).
class TuiApp extends StatefulScreen {
  const TuiApp({
    super.key,
    this.routes = const <String, TuiScreenBuilder>{},
    this.initialRoute,
    this.state,
    this.home,
    this.onExitAtRoot,
  });

  /// The route table: route name to screen builder.
  final Map<String, TuiScreenBuilder> routes;

  /// Route opened at startup, e.g. `tasks/123` for a deep link.
  ///
  /// Home is always beneath it, so back returns home. An unknown route falls
  /// back to home.
  final String? initialRoute;

  /// The caller-owned shared state injected into every screen.
  final Object? state;

  /// Overrides the default [HomeRoute] screen.
  final Screen? home;

  /// Invoked by Escape/`q` when the stack cannot pop any further.
  final void Function()? onExitAtRoot;

  /// Builds the shell with the deep-link route resolved from [config].
  factory TuiApp.fromConfig(
    TuiConfig config, {
    nocterm.Key? key,
    Map<String, TuiScreenBuilder> routes = const <String, TuiScreenBuilder>{},
    Object? state,
    Screen? home,
    void Function()? onExitAtRoot,
  }) {
    return TuiApp(
      key: key,
      routes: routes,
      initialRoute: config.route,
      state: state,
      home: home,
      onExitAtRoot: onExitAtRoot,
    );
  }

  /// A copy of this shell opening [route] instead of [initialRoute].
  TuiApp withInitialRoute(String route) => TuiApp(
    key: key,
    routes: routes,
    initialRoute: route,
    state: state,
    home: home,
    onExitAtRoot: onExitAtRoot,
  );

  @override
  TuiAppState createState() => TuiAppState();
}

/// The state of a [TuiApp]: owns the navigation stack, the session scope and
/// the overlay entries.
class TuiAppState extends TuiScreenState<TuiApp> {
  final List<_RouteFrame> _stack = <_RouteFrame>[];
  final Map<int, List<nocterm.OverlayEntry>> _routeOverlays =
      <int, List<nocterm.OverlayEntry>>{};
  final nocterm.GlobalKey<nocterm.OverlayState> _overlayKey =
      nocterm.GlobalKey<nocterm.OverlayState>();
  late final nocterm.OverlayEntry _baseEntry = nocterm.OverlayEntry(
    builder: _buildBase,
  );
  int _nextFrameId = 0;

  @override
  void initState() {
    super.initState();
    _stack.add(_homeFrame());
    final initial = component.initialRoute?.trim();
    if (initial != null && initial.isNotEmpty) {
      final frame = _resolve(initial);
      if (frame != null && frame.request.name != TuiRouteRequest.home) {
        _stack.add(frame);
      }
    }
  }

  /// The navigation stack, oldest first (home is always first).
  List<TuiRouteRequest> get stack =>
      List<TuiRouteRequest>.unmodifiable(_stack.map((frame) => frame.request));

  /// The route currently on screen.
  TuiRouteRequest get current => _stack.last.request;

  /// Whether there is a route beneath the current one.
  bool get canPop => _stack.length > 1;

  /// Pushes [route] (e.g. `tasks/123`) on top of the stack.
  ///
  /// Throws [ArgumentError] when no route in the table matches.
  void push(String route) {
    final frame = _resolve(route);
    if (frame == null) {
      throw ArgumentError.value(
        route,
        'route',
        'No route registered for "$route" '
            '(known: ${component.routes.keys.join(', ')})',
      );
    }
    setState(() => _stack.add(frame));
    _baseEntry.markNeedsBuild();
  }

  /// Pops the current route, removing its route-scoped overlays.
  ///
  /// Returns `false` at the root (nothing to pop).
  bool pop() {
    if (!canPop) return false;
    final frame = _stack.removeLast();
    _removeRouteOverlays(frame.id);
    setState(() {});
    _baseEntry.markNeedsBuild();
    return true;
  }

  /// Replaces the current route in place: the back stack is unchanged above
  /// it.
  ///
  /// Throws [ArgumentError] when no route in the table matches.
  void replace(String route) {
    final frame = _resolve(route);
    if (frame == null) {
      throw ArgumentError.value(
        route,
        'route',
        'No route registered for "$route" '
            '(known: ${component.routes.keys.join(', ')})',
      );
    }
    final replaced = _stack.removeLast();
    _removeRouteOverlays(replaced.id);
    _stack.add(frame);
    setState(() {});
    _baseEntry.markNeedsBuild();
  }

  /// Inserts an overlay above the current screen.
  ///
  /// [TuiOverlayScope.app] entries (the default) survive navigation;
  /// [TuiOverlayScope.route] entries are removed when the route that opened
  /// them is popped or replaced.
  nocterm.OverlayEntry showOverlay(
    nocterm.ComponentBuilder builder, {
    TuiOverlayScope scope = TuiOverlayScope.app,
  }) {
    final overlay = _overlayKey.currentState;
    if (overlay == null) {
      throw StateError(
        'TuiAppState.showOverlay: the overlay host is not mounted yet.',
      );
    }
    final entry = nocterm.OverlayEntry(builder: builder);
    if (scope == TuiOverlayScope.route) {
      (_routeOverlays[_stack.last.id] ??= <nocterm.OverlayEntry>[]).add(entry);
    }
    overlay.insert(entry);
    return entry;
  }

  /// Removes an entry inserted by [showOverlay].
  void hideOverlay(nocterm.OverlayEntry entry) {
    entry.remove();
    for (final entries in _routeOverlays.values) {
      entries.remove(entry);
    }
  }

  /// Back action: Escape and `q` pop, or leave through [TuiApp.onExitAtRoot]
  /// at the root.
  @override
  void onKey(nocterm.KeyboardEvent event) {
    final isBack =
        event.logicalKey == nocterm.LogicalKey.escape ||
        event.logicalKey == nocterm.LogicalKey.keyQ ||
        event.character == 'q';
    if (!isBack) return;
    if (canPop) {
      pop();
      return;
    }
    component.onExitAtRoot?.call();
  }

  @override
  nocterm.Component buildScreen(nocterm.BuildContext context) {
    return nocterm.Overlay(key: _overlayKey, initialEntries: [_baseEntry]);
  }

  nocterm.Component _buildBase(nocterm.BuildContext context) {
    return TuiSessionScope(
      app: this,
      state: component.state,
      child: _screenFor(_stack.last),
    );
  }

  Screen _screenFor(_RouteFrame frame) {
    final builder = frame.builder;
    if (builder != null) return builder(frame.request);
    if (frame.request.name == TuiRouteRequest.home) {
      return component.home ??
          HomeRoute(routes: component.routes.keys.toList(growable: false));
    }
    return _UnknownRouteScreen(frame.request.path);
  }

  _RouteFrame _homeFrame() => _RouteFrame(
    id: _nextFrameId++,
    request: TuiRouteRequest.homeRequest,
    builder: component.routes[TuiRouteRequest.home],
  );

  _RouteFrame? _resolve(String route) {
    final request = TuiRouteRequest.parse(route);
    for (var length = request.segments.length; length > 0; length--) {
      final name = request.segments.take(length).join('/');
      final builder = component.routes[name];
      if (builder != null) {
        return _RouteFrame(
          id: _nextFrameId++,
          request: request.resolve(name, length),
          builder: builder,
        );
      }
    }
    return null;
  }

  void _removeRouteOverlays(int frameId) {
    final entries = _routeOverlays.remove(frameId);
    if (entries == null) return;
    for (final entry in entries) {
      entry.remove();
    }
  }
}
