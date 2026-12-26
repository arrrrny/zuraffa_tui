import 'package:test/test.dart';
import 'package:zuraffa_tui/src/routing/tui_route.dart';

void main() {
  group('TuiRouteRequest', () {
    test('parse ignores leading and trailing slashes', () {
      final request = TuiRouteRequest.parse('/tasks/123/');

      expect(request.name, 'tasks');
      expect(request.segments, ['tasks', '123']);
      expect(request.argument, '123');
      expect(request.path, 'tasks/123');
    });

    test('an empty path is the home request', () {
      expect(TuiRouteRequest.parse(''), TuiRouteRequest.homeRequest);
      expect(TuiRouteRequest.parse('/'), TuiRouteRequest.homeRequest);
    });

    test('resolve binds the longest matched prefix', () {
      final request = TuiRouteRequest.parse('tasks/123/edit');

      final prefix = request.resolve('tasks', 1);
      expect(prefix.name, 'tasks');
      expect(prefix.argument, '123/edit');
      expect(prefix.path, 'tasks/123/edit');

      final longer = request.resolve('tasks/123', 2);
      expect(longer.name, 'tasks/123');
      expect(longer.argument, 'edit');
    });

    test('equality is by name, argument and segments', () {
      expect(
        TuiRouteRequest.parse('tasks/1'),
        TuiRouteRequest.parse('tasks/1'),
      );
      expect(
        TuiRouteRequest.parse('tasks/1'),
        isNot(TuiRouteRequest.parse('tasks/2')),
      );
      expect(
        TuiRouteRequest.parse('tasks/1').hashCode,
        TuiRouteRequest.parse('tasks/1').hashCode,
      );
    });

    test(
      'the public constructor copies segments into an unmodifiable list',
      () {
        final segments = ['tasks', '1'];
        final request = TuiRouteRequest(name: 'tasks', segments: segments);

        segments.add('2');
        expect(request.segments, ['tasks', '1']);
        expect(() => request.segments.add('3'), throwsUnsupportedError);
      },
    );
  });
}
