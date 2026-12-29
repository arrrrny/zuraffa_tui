/// Shared assertion helpers and result model for the `zuraffa_tui` example
/// verification runner and headless test suite.
library;

/// Outcome of a single requirement check.
enum ReqStatus {
  /// Passed all assertions with zero workarounds.
  pass,

  /// Passed with a tracked workaround referencing a filed GitHub issue.
  workaround,

  /// Blocked on an upstream issue that cannot be worked around safely.
  blocked,
}

/// Result produced by running one `REQ-XX` check.
class ReqResult {
  const ReqResult({
    required this.id,
    required this.title,
    this.status = ReqStatus.pass,
    this.detail,
    this.issueRef,
  });

  /// Requirement identifier (e.g. `REQ-01`).
  final String id;

  /// Human-readable requirement title.
  final String title;

  /// Outcome status.
  final ReqStatus status;

  /// Optional short detail note.
  final String? detail;

  /// Optional issue reference when [status] is not [ReqStatus.pass].
  final String? issueRef;

  /// Formats one summary line matching the `package-example-build` contract.
  String format() {
    final tag = switch (status) {
      ReqStatus.pass => 'PASS',
      ReqStatus.workaround => 'WORKAROUND ${issueRef ?? ''}'.trim(),
      ReqStatus.blocked => 'BLOCKED ${issueRef ?? ''}'.trim(),
    };
    final suffix = detail == null || detail!.isEmpty ? '' : ' — $detail';
    return '[$tag] $id: $title$suffix';
  }
}

/// Throws [StateError] when [condition] is `false`.
void check(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

/// Throws [StateError] when [actual] does not equal [expected].
///
/// Lists, sets, and maps compare structurally so assertions can spell out
/// expected collections inline.
void checkEquals<T>(T actual, T expected, String label) {
  if (!_deepEquals(actual, expected)) {
    throw StateError(
      'Assertion failed ($label): expected <$expected>, got <$actual>',
    );
  }
}

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Set && b is Set) {
    if (a.length != b.length) return false;
    for (final item in a) {
      if (!b.any((other) => _deepEquals(item, other))) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!_deepEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  return a == b;
}

/// Throws [StateError] when [action] does not throw an exception of type [T].
T checkThrows<T extends Object>(void Function() action, String label) {
  try {
    action();
  } on T catch (error) {
    return error;
  } on Object catch (error) {
    throw StateError(
      'Assertion failed ($label): expected $T, got ${error.runtimeType}: $error',
    );
  }
  throw StateError('Assertion failed ($label): expected $T, nothing thrown');
}

/// Async counterpart of [checkThrows].
Future<T> checkThrowsAsync<T extends Object>(
  Future<Object?> Function() action,
  String label,
) async {
  try {
    await action();
  } on T catch (error) {
    return error;
  } on Object catch (error) {
    throw StateError(
      'Assertion failed ($label): expected $T, got ${error.runtimeType}: $error',
    );
  }
  throw StateError('Assertion failed ($label): expected $T, nothing thrown');
}
