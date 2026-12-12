import 'dart:isolate';

/// Resolves the absolute root directory of [package] through the isolate's
/// package-resolution table.
///
/// CWD-independent and safe under `dart test` (where [Platform.script] is a
/// pre-compiled `.dill` in a temp dir). Throws [StateError] when the package
/// cannot be resolved.
Future<String> findPackageRoot(String package) async {
  final uri = await Isolate.resolvePackageUri(
    Uri.parse('package:$package/$package.dart'),
  );
  if (uri == null || uri.scheme != 'file') {
    throw StateError('Cannot resolve package:$package (got $uri)');
  }
  // <root>/lib/<package>.dart → <root>
  final libDir = uri.toFilePath().split('/lib/').first;
  return libDir;
}
