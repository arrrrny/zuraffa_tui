/// Typed onion middleware for the TUI router (ZFC-005, issue #57).
///
/// Every navigation mutation of a [TuiAppState] enters as one typed
/// [TuiRouteIntent] and runs through a [ZfaPipeline], so cross-cutting
/// concerns (cooperative cancellation via
/// [ZfaContext.throwIfCancelled], telemetry, logging) are middleware layers
/// instead of inline code in the router.
library;

import 'package:meta/meta.dart';
import 'package:zuraffa_core/runtime.dart';

import 'tui_route.dart';

/// One navigation request entering the router pipeline.
@immutable
sealed class TuiRouteIntent {
  const TuiRouteIntent();
}

/// Push [route] on top of the navigation stack.
final class TuiRoutePush extends TuiRouteIntent {
  /// Requests a push of [route], e.g. `tasks/123`.
  const TuiRoutePush(this.route);

  /// The route path to push.
  final String route;

  @override
  bool operator ==(Object other) =>
      other is TuiRoutePush && other.route == route;

  @override
  int get hashCode => Object.hash(TuiRoutePush, route);

  @override
  String toString() => 'TuiRoutePush($route)';
}

/// Pop the current route off the navigation stack.
final class TuiRoutePop extends TuiRouteIntent {
  /// Requests a pop.
  const TuiRoutePop();

  @override
  bool operator ==(Object other) => other is TuiRoutePop;

  @override
  int get hashCode => (TuiRoutePop).hashCode;

  @override
  String toString() => 'TuiRoutePop()';
}

/// Replace the current route in place with [route].
final class TuiRouteReplace extends TuiRouteIntent {
  /// Requests a replace with [route], e.g. `tasks/123`.
  const TuiRouteReplace(this.route);

  /// The route path that replaces the current one.
  final String route;

  @override
  bool operator ==(Object other) =>
      other is TuiRouteReplace && other.route == route;

  @override
  int get hashCode => Object.hash(TuiRouteReplace, route);

  @override
  String toString() => 'TuiRouteReplace($route)';
}

/// What one applied intent did to the router.
@immutable
class TuiRouteOutcome {
  /// Records whether the intent changed the stack and where it left it.
  const TuiRouteOutcome({required this.changed, required this.current});

  /// Whether the intent actually moved the navigation stack.
  final bool changed;

  /// The route on top of the stack after the intent.
  final TuiRouteRequest current;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiRouteOutcome &&
          other.changed == changed &&
          other.current == current;

  @override
  int get hashCode => Object.hash(changed, current);

  @override
  String toString() => 'TuiRouteOutcome(changed: $changed, current: $current)';
}

/// Applies one intent to the router and reports the outcome.
///
/// Must run synchronously: the shell's synchronous navigation methods read
/// the outcome right after dispatching.
typedef TuiRouteApply =
    Result<TuiRouteOutcome, AppFailure> Function(
      TuiRouteIntent intent,
      ZfaContext context,
    );

/// Runs every navigation intent through a typed middleware onion.
///
/// The middleware order is fixed at construction (outermost first):
/// cooperative cancellation, then telemetry. The [apply] handler is the
/// innermost step, so a cancelled context never reaches the router.
class TuiRoutePipeline {
  /// Creates a router pipeline over [apply] under [context].
  ///
  /// [onEvent] receives `start` / `ok` / `error` for each pass, e.g. to log
  /// the navigation to the session's `TuiLog`.
  TuiRoutePipeline({
    required TuiRouteApply apply,
    ZfaContext? context,
    void Function(String event, ZfaContext context)? onEvent,
  }) : _apply = apply,
       _context = context?.child() ?? ZfaContext.root(),
       _pipeline = ZfaPipeline<TuiRouteIntent, TuiRouteOutcome>(
         middlewares: <ZfaMiddleware<TuiRouteIntent, TuiRouteOutcome>>[
           _RouteCancellationMiddleware(),
           TelemetryMiddleware<TuiRouteIntent, TuiRouteOutcome>(
             name: 'tui.router',
             onEvent: onEvent,
           ),
         ],
       );

  final TuiRouteApply _apply;
  final ZfaContext _context;
  final ZfaPipeline<TuiRouteIntent, TuiRouteOutcome> _pipeline;

  /// The context every navigation runs under.
  ZfaContext get context => _context;

  /// Dispatches one intent through the onion.
  Future<Result<TuiRouteOutcome, AppFailure>> dispatch(
    TuiRouteIntent intent,
  ) => _pipeline.run(
    intent,
    _context,
    handler: (intent, context) async => _apply(intent, context),
  );
}

/// The cooperative-cancellation checkpoint as a router middleware layer.
final class _RouteCancellationMiddleware
    implements ZfaMiddleware<TuiRouteIntent, TuiRouteOutcome> {
  @override
  Future<Result<TuiRouteOutcome, AppFailure>> intercept(
    TuiRouteIntent input,
    ZfaContext context,
    ZfaNext<TuiRouteIntent, TuiRouteOutcome> next,
  ) {
    context.throwIfCancelled();
    return next(input, context);
  }
}
