import 'package:test/test.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/routing/tui_route.dart';
import 'package:zuraffa_tui/src/routing/tui_route_pipeline.dart';

void main() {
  TuiRouteOutcome outcome() => TuiRouteOutcome(
    changed: true,
    current: TuiRouteRequest.homeRequest,
  );

  group('TuiRoutePipeline', () {
    test('applies the intent through the onion and reports telemetry', () async {
      final events = <String>[];
      final applied = <TuiRouteIntent>[];
      final pipeline = TuiRoutePipeline(
        apply: (intent, context) {
          applied.add(intent);
          return Ok<TuiRouteOutcome, AppFailure>(outcome());
        },
        onEvent: (event, context) => events.add(event),
      );

      final result = await pipeline.dispatch(const TuiRoutePush('tasks/1'));

      expect(result.isOk, isTrue);
      expect(result.valueOrNull, outcome());
      expect(applied, [const TuiRoutePush('tasks/1')]);
      expect(events, ['start', 'ok']);
    });

    test('a cancelled context never reaches the router', () async {
      var applied = 0;
      final pipeline = TuiRoutePipeline(
        apply: (intent, context) {
          applied++;
          return Ok<TuiRouteOutcome, AppFailure>(outcome());
        },
      );
      pipeline.context.cancellation.cancel('operator quit');

      final result = await pipeline.dispatch(const TuiRoutePop());

      expect(result.isErr, isTrue);
      expect(result.errorOrNull, isA<CancelledFailure>());
      expect(applied, 0, reason: 'the cancellation checkpoint short-circuits');
    });

    test('a failure from the handler is reported as error telemetry', () async {
      final events = <String>[];
      final pipeline = TuiRoutePipeline(
        apply: (intent, context) =>
            Err<TuiRouteOutcome, AppFailure>(
              AppFailure.notFound(message: 'nope'),
            ),
        onEvent: (event, context) => events.add(event),
      );

      final result = await pipeline.dispatch(const TuiRoutePush('missing'));

      expect(result.isErr, isTrue);
      expect(result.errorOrNull, isA<NotFoundFailure>());
      expect(events, ['start', 'error']);
    });
  });
}
