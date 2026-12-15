/// Route vocabulary for the [TuiApp] shell (issue #16).
library;

import 'package:meta/meta.dart';

import '../core/component.dart';

/// Builds the screen for one resolved route request.
typedef TuiScreenBuilder = Screen Function(TuiRouteRequest request);

/// One navigation target: the matched route name plus the full path.
///
/// A route path is `/`-separated: `tasks/123` is the `tasks` route with the
/// argument `123`. The router matches the longest registered prefix, so a
/// table entry `tasks` handles `tasks/123`, while an entry `tasks/123` would
/// win over it for that exact path.
@immutable
class TuiRouteRequest {
  const TuiRouteRequest({
    required this.name,
    required this.segments,
    this.argument,
  });

  /// The route name of the shell's default home screen.
  static const String home = 'home';

  /// The request for the default home screen.
  static const TuiRouteRequest homeRequest = TuiRouteRequest(
    name: home,
    segments: [home],
  );

  /// The route name the route table matched, e.g. `tasks`.
  final String name;

  /// Every path segment of the request, e.g. `['tasks', '123']`.
  final List<String> segments;

  /// The path remainder after [name], e.g. `123` for `tasks/123`.
  final String? argument;

  /// The full path: [segments] joined with `/`.
  String get path => segments.join('/');

  /// Parses a route path such as `tasks/123`.
  ///
  /// Empty segments (a leading or trailing `/`) are ignored; an empty path is
  /// the [home] route. [name] is the first segment until the router resolves a
  /// longer registered prefix.
  factory TuiRouteRequest.parse(String route) {
    final segments = route
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
    if (segments.isEmpty) return homeRequest;
    return TuiRouteRequest(
      name: segments.first,
      segments: List.unmodifiable(segments),
      argument: segments.length > 1 ? segments.skip(1).join('/') : null,
    );
  }

  /// This request resolved against [matchedName], which covered the first
  /// [matchedSegments] segments.
  TuiRouteRequest resolve(String matchedName, int matchedSegments) {
    if (matchedSegments >= segments.length) {
      return TuiRouteRequest(name: matchedName, segments: segments);
    }
    return TuiRouteRequest(
      name: matchedName,
      segments: segments,
      argument: segments.skip(matchedSegments).join('/'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TuiRouteRequest &&
          name == other.name &&
          argument == other.argument &&
          _listEquals(segments, other.segments);

  @override
  int get hashCode => Object.hash(name, argument, Object.hashAll(segments));

  @override
  String toString() =>
      'TuiRouteRequest($path → $name${argument == null ? '' : '/$argument'})';
}

bool _listEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var index = 0; index < a.length; index++) {
    if (a[index] != b[index]) return false;
  }
  return true;
}
