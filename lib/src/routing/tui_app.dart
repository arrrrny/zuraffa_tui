/// The app shell of a Zuraffa TUI: route table, navigation stack, shared
/// session state and the overlay host (issue #16).
library;

import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_core/runtime.dart';

import '../command/command_registry.dart';
import '../config/tui_config.dart';
import '../core/component.dart';
import '../core/stateful_screen.dart';
import '../runtime/zuraffa_tui.dart';
import 'tui_route.dart';
import 'tui_route_pipeline.dart';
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
/// invoke [onExitAtRoot] (nothing by default) — unless a write is in flight in
/// [commands], in which case the quit is refused and [onExitBlocked] runs
/// instead (issue #15).
class TuiApp extends StatefulScreen {
  const TuiApp({
    super.key,
    this.routes = const <String, TuiScreenBuilder>{},
    this.initialRoute,
    this.state,
    this.home,
    this.onExitAtRoot,
    this.commands,
    this.onExitBlocked,
    this.context,
  });

  /// The ambient v8 context the router pipeline runs under.
  ///
  /// Pass the session context (the one `ZuraffaTui.run` hands its root) so
  /// the router inherits its cancellation tree and its `TuiLog` metadata.
  /// When omitted the shell mints a fresh root context.
  final ZfaContext? context;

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
  final nocterm.Component? home;

  /// Invoked by Escape/`q` when the stack cannot pop any further.
  final void Function()? onExitAtRoot;

  /// The pending-command registry (issue #15).
  ///
  /// When a write is in flight here, Escape/`q` at the root refuses to quit:
  /// [onExitAtRoot] is not called and [onExitBlocked] is.
  final TuiCommandRegistry? commands;

  /// Invoked when a quit was refused because [commands] still has a write in
  /// flight. Use it to show a flash or an overlay; nothing happens by default.
  final void Function()? onExitBlocked;

  /// Builds the shell with the deep-link route resolved from [config].
  factory TuiApp.fromConfig(
    TuiConfig config, {
    nocterm.Key? key,
    Map<String, TuiScreenBuilder> routes = const <String, TuiScreenBuilder>{},
    Object? state,
    nocterm.Component? home,
    void Function()? onExitAtRoot,
    TuiCommandRegistry? commands,
    void Function()? onExitBlocked,
    ZfaContext? context,
  }) {
    return TuiApp(
      key: key,
      routes: routes,
      initialRoute: config.route,
      state: state,
      home: home,
      onExitAtRoot: onExitAtRoot,
      commands: commands,
      onExitBlocked: onExitBlocked,
      context: context,
    );
  }

  /// A copy of this shell opening [route] instead of [initialRoute].
  ///
  /// The copy is a plain [TuiApp]; a subclass that must survive a `--route`
  /// deep link overrides this method to return its own type.
  TuiApp withInitialRoute(String route) => TuiApp(
    key: key,
    routes: routes,
    initialRoute: route,
    state: state,
    home: home,
    onExitAtRoot: onExitAtRoot,
    commands: commands,
    onExitBlocked: onExitBlocked,
    context: context,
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
  final Set<int> _visibleRouteOverlays = <int>{};
  final nocterm.GlobalKey<nocterm.OverlayState> _overlayKey =
      nocterm.GlobalKey<nocterm.OverlayState>();
  late final nocterm.OverlayEntry _baseEntry = nocterm.OverlayEntry(
    builder: _buildBase,
  );
  int _nextFrameId = 0;
  Object? _session;
  int _sessionRevision = 0;

  @override
  void initState() {
    super.initState();
    _session = component.state;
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

  /// The shared session state currently published to every screen.
  Object? get session => _session;

  /// Publishes [state] as the shared session state and rebuilds every screen
  /// that reads it.
  ///
  /// Pass the same instance after mutating it to publish the mutation: the
  /// scope notifies dependents through a revision counter, so identity alone
  /// does not decide whether screens rebuild.
  void updateSession(Object? state) {
    _session = state;
    _sessionRevision += 1;
    setState(() {});
    _baseEntry.markNeedsBuild();
  }

  /// Whether there is a route beneath the current one.
  bool get canPop => _stack.length > 1;

  /// The router pipeline: every navigation mutation is one typed intent
  /// through the middleware onion (issue #57).
  late final TuiRoutePipeline _routePipeline = TuiRoutePipeline(
    apply: _applyRoute,
    context: component.context,
    onEvent: (event, context) => context.tuiLog?.debug('tui.router: $event'),
  );

  /// The outcome of the last dispatched intent.
  ///
  /// The [TuiRouteApply] handler runs synchronously inside
  /// [TuiRoutePipeline.dispatch], so the synchronous navigation methods read
  /// the outcome as soon as the dispatch call returns.
  TuiRouteOutcome? _lastOutcome;

  /// Dispatches [intent] through the router pipeline.
  void _navigate(TuiRouteIntent intent) {
    _lastOutcome = null;
    unawaited(_routePipeline.dispatch(intent));
  }

  /// Applies [intent] to the navigation stack (the pipeline's innermost step).
  ///
  /// Runs synchronously: the public navigation methods depend on it.
  Result<TuiRouteOutcome, AppFailure> _applyRoute(
    TuiRouteIntent intent,
    ZfaContext context,
  ) {
    final result = _applyIntent(intent, context);
    _lastOutcome = result.valueOrNull;
    return result;
  }

  Result<TuiRouteOutcome, AppFailure> _applyIntent(
    TuiRouteIntent intent,
    ZfaContext context,
  ) {
    switch (intent) {
      case TuiRoutePush(:final route):
        final frame = _resolve(route);
        if (frame == null) {
          return Err<TuiRouteOutcome, AppFailure>(
            AppFailure.notFound(message: 'No route registered for "$route"'),
          );
        }
        _hideRouteOverlays(_stack.last.id);
        setState(() => _stack.add(frame));
        _baseEntry.markNeedsBuild();
        return Ok<TuiRouteOutcome, AppFailure>(
          TuiRouteOutcome(changed: true, current: frame.request),
        );
      case TuiRoutePop():
        if (!canPop) {
          return Ok<TuiRouteOutcome, AppFailure>(
            TuiRouteOutcome(changed: false, current: current),
          );
        }
        final frame = _stack.removeLast();
        _removeRouteOverlays(frame.id);
        setState(() {});
        _showRouteOverlays(_stack.last.id);
        _baseEntry.markNeedsBuild();
        return Ok<TuiRouteOutcome, AppFailure>(
          TuiRouteOutcome(changed: true, current: current),
        );
      case TuiRouteReplace(:final route):
        final frame = _resolve(route);
        if (frame == null) {
          return Err<TuiRouteOutcome, AppFailure>(
            AppFailure.notFound(message: 'No route registered for "$route"'),
          );
        }
        final replaced = _stack.removeLast();
        _removeRouteOverlays(replaced.id);
        _stack.add(frame);
        setState(() {});
        _showRouteOverlays(_stack.last.id);
        _baseEntry.markNeedsBuild();
        return Ok<TuiRouteOutcome, AppFailure>(
          TuiRouteOutcome(changed: true, current: frame.request),
        );
    }
  }

  void _requireRoute(String route) {
    if (_resolve(route) != null) return;
    throw ArgumentError.value(
      route,
      'route',
      'No route registered for "$route" '
          '(known: ${component.routes.keys.join(', ')})',
    );
  }

  /// Pushes [route] (e.g. `tasks/123`) on top of the stack.
  ///
  /// Throws [ArgumentError] when no route in the table matches.
  void push(String route) {
    _requireRoute(route);
    _navigate(TuiRoutePush(route));
  }

  /// Pops the current route, removing its route-scoped overlays.
  ///
  /// Returns `false` at the root (nothing to pop).
  bool pop() {
    _navigate(const TuiRoutePop());
    return _lastOutcome?.changed ?? false;
  }

  /// Replaces the current route in place: the back stack is unchanged above
  /// it.
  ///
  /// Throws [ArgumentError] when no route in the table matches.
  void replace(String route) {
    _requireRoute(route);
    _navigate(TuiRouteReplace(route));
  }

  /// Inserts an overlay above the current screen.
  ///
  /// [TuiOverlayScope.app] entries (the default) survive navigation;
  /// [TuiOverlayScope.route] entries belong to the route that opened them:
  /// they are hidden while another route is on top, re-shown when that route
  /// returns to the top, and removed when it is popped or replaced.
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
      final frameId = _stack.last.id;
      (_routeOverlays[frameId] ??= <nocterm.OverlayEntry>[]).add(entry);
      _visibleRouteOverlays.add(frameId);
    }
    overlay.insert(entry);
    return entry;
  }

  /// Removes an entry inserted by [showOverlay].
  void hideOverlay(nocterm.OverlayEntry entry) {
    entry.remove();
    for (final frameId in _routeOverlays.keys.toList()) {
      final entries = _routeOverlays[frameId]!;
      entries.remove(entry);
      if (entries.isEmpty) {
        _routeOverlays.remove(frameId);
        _visibleRouteOverlays.remove(frameId);
      }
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
    final commands = component.commands;
    if (commands != null && commands.hasPending) {
      component.onExitBlocked?.call();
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
      state: _session,
      revision: _sessionRevision,
      child: _screenFor(_stack.last),
    );
  }

  nocterm.Component _screenFor(_RouteFrame frame) {
    final builder = frame.builder;
    if (builder != null) return builder(frame.request);
    return component.home ??
        HomeRoute(routes: component.routes.keys.toList(growable: false));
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
    _visibleRouteOverlays.remove(frameId);
    final entries = _routeOverlays.remove(frameId);
    if (entries == null) return;
    for (final entry in entries) {
      entry.remove();
    }
  }

  void _hideRouteOverlays(int frameId) {
    if (!_visibleRouteOverlays.remove(frameId)) return;
    final entries = _routeOverlays[frameId];
    if (entries == null) return;
    for (final entry in entries) {
      entry.remove();
    }
  }

  void _showRouteOverlays(int frameId) {
    final entries = _routeOverlays[frameId];
    if (entries == null || entries.isEmpty) return;
    final overlay = _overlayKey.currentState;
    if (overlay == null) return;
    if (!_visibleRouteOverlays.add(frameId)) return;
    for (final entry in entries) {
      overlay.insert(entry);
    }
  }
}
