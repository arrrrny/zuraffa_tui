/// Layered, scope-aware key map (issue #19).
///
/// [KeyBindings] remains the canonical nine-action table shared by every
/// Zuraffa TUI. [KeyMap] is the operator-console layer on top of it:
///
///   * [KeyScope]s ([KeyScope.app], a screen such as [KeyScope.board], an
///     overlay such as `Overlay:confirm`) where the most specific active scope
///     wins;
///   * named string actions (`'task.assign'`) so an app registers its own
///     commands without editing the [KeyAction] enum;
///   * prefix sequences (`g` then `t`) resolved within
///     [KeyMap.sequenceTimeout], and digit slots (`1..9`) that buffer the
///     pressed digit into [KeyDispatch.value];
///   * [KeyMap.hints], the active map read back for a key hint bar;
///   * [KeyMap.conflicts], the registration-time report of a key bound twice
///     in one scope.
library;

import 'package:meta/meta.dart';

/// A scope in the layered key map.
///
/// Specificity is ordered app < screen < overlay ([depth]); when several
/// scopes are active the most specific one answers first, and scopes of equal
/// specificity answer most-recently-pushed first.
@immutable
sealed class KeyScope {
  const KeyScope();

  /// The app-wide scope (lowest precedence).
  static const KeyScope app = AppKeyScope();

  /// The board screen scope.
  static const KeyScope board = ScreenKeyScope('Board');

  /// The detail screen scope.
  static const KeyScope detail = ScreenKeyScope('Detail');

  /// The settings screen scope.
  static const KeyScope settings = ScreenKeyScope('Settings');

  /// An overlay scope named [name], e.g. `Overlay:confirm`.
  static KeyScope overlay(String name) => OverlayKeyScope(name);

  /// Human-readable label (`App`, `Board`, `Overlay:confirm`).
  String get label;

  /// Specificity: a larger depth wins when several scopes are active.
  ///
  /// App = 0, screen = 1, overlay = 2.
  int get depth;
}

/// The app-wide scope: lowest precedence.
final class AppKeyScope extends KeyScope {
  const AppKeyScope();

  @override
  String get label => 'App';

  @override
  int get depth => 0;

  @override
  bool operator ==(Object other) => other is AppKeyScope;

  @override
  int get hashCode => Object.hash(AppKeyScope, label);

  @override
  String toString() => label;
}

/// A screen scope (`Board`, `Detail`, `Settings`): beats the app scope,
/// loses to every overlay.
final class ScreenKeyScope extends KeyScope {
  const ScreenKeyScope(this.screen);

  /// The screen's name.
  final String screen;

  @override
  String get label => screen;

  @override
  int get depth => 1;

  @override
  bool operator ==(Object other) =>
      other is ScreenKeyScope && other.screen == screen;

  @override
  int get hashCode => Object.hash(ScreenKeyScope, screen);

  @override
  String toString() => 'Screen:$screen';
}

/// An overlay scope (`Overlay:<name>`): the most specific scope.
final class OverlayKeyScope extends KeyScope {
  const OverlayKeyScope(this.name);

  /// The overlay's name.
  final String name;

  @override
  String get label => 'Overlay:$name';

  @override
  int get depth => 2;

  @override
  bool operator ==(Object other) =>
      other is OverlayKeyScope && other.name == name;

  @override
  int get hashCode => Object.hash(OverlayKeyScope, name);

  @override
  String toString() => label;
}

/// One resolved key press.
@immutable
class KeyDispatch {
  const KeyDispatch({required this.action, required this.sequence, this.value});

  /// The action name that fired, e.g. `'task.assign'`.
  final String action;

  /// The keys actually pressed, e.g. `'a 3'`.
  final String sequence;

  /// The digit buffered by the sequence's digit slot, when it has one.
  final int? value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeyDispatch &&
          other.action == action &&
          other.sequence == sequence &&
          other.value == value;

  @override
  int get hashCode => Object.hash(action, sequence, value);

  @override
  String toString() =>
      'KeyDispatch($action ← $sequence'
      '${value == null ? '' : ', value: $value'})';
}

/// A key bound twice in one scope, reported when the second binding registers.
@immutable
class KeyConflict {
  const KeyConflict({
    required this.scope,
    required this.sequence,
    required this.previousAction,
    required this.action,
  });

  /// The scope the key is bound in twice.
  final KeyScope scope;

  /// The conflicting key sequence.
  final String sequence;

  /// The action the key was bound to first.
  final String previousAction;

  /// The action the key was rebound to.
  final String action;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeyConflict &&
          other.scope == scope &&
          other.sequence == sequence &&
          other.previousAction == previousAction &&
          other.action == action;

  @override
  int get hashCode => Object.hash(scope, sequence, previousAction, action);

  @override
  String toString() =>
      'KeyConflict(${scope.label}: "$sequence" '
      '$previousAction → $action)';
}

/// One effective binding for the key hint bar.
@immutable
class KeyHint {
  const KeyHint({
    required this.scope,
    required this.sequence,
    required this.action,
  });

  /// The most specific scope that binds [sequence].
  final KeyScope scope;

  /// The registered key sequence, e.g. `'g t'` or `'a 1..9'`.
  final String sequence;

  /// The action the sequence triggers.
  final String action;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeyHint &&
          other.scope == scope &&
          other.sequence == sequence &&
          other.action == action;

  @override
  int get hashCode => Object.hash(scope, sequence, action);

  @override
  String toString() => 'KeyHint(${scope.label}: $sequence → $action)';
}

/// A layered key map: per-scope string-action bindings with prefix
/// sequences, digit slots and a live hint query.
///
/// ```dart
/// final map = KeyMap()
///   ..bind(KeyScope.board, 'g t', 'goto.tasks')
///   ..bind(KeyScope.board, 'a 1..9', 'task.assign')
///   ..pushScope(KeyScope.board);
///
/// map.handle('a'); // null — prefix buffered
/// map.handle('3'); // KeyDispatch(task.assign, value: 3)
/// ```
///
/// Resolution rules:
///   1. While the buffered keys can still extend into a longer registered
///      sequence, [handle] waits (`null`) even if a shorter exact match exists;
///      [expire] resolves that exact match when the timeout fires.
///   2. Otherwise an exact match dispatches from the most specific active
///      scope; a key that matches nothing clears the buffer.
class KeyMap {
  KeyMap({this.sequenceTimeout = const Duration(milliseconds: 500)});

  /// The token matching one digit `1`-`9` and buffering it as
  /// [KeyDispatch.value].
  static const String digitSlot = '1..9';

  /// How long a prefix may wait for its next key before it expires.
  final Duration sequenceTimeout;

  final List<KeyScope> _scopes = <KeyScope>[];
  final Map<KeyScope, Map<String, String>> _bindings =
      <KeyScope, Map<String, String>>{};
  final List<KeyConflict> _conflicts = <KeyConflict>[];
  final List<String> _pending = <String>[];

  /// The active scope stack, least to most recently pushed.
  List<KeyScope> get activeScopes => List<KeyScope>.unmodifiable(_scopes);

  /// Every conflict reported so far, in registration order.
  List<KeyConflict> get conflicts => List<KeyConflict>.unmodifiable(_conflicts);

  /// The keys buffered toward a multi-key sequence.
  List<String> get pendingKeys => List<String>.unmodifiable(_pending);

  /// Pushes [scope] onto the active stack.
  ///
  /// A buffered prefix is dropped: it was started against the previous scope
  /// stack, so it must not resolve against the new one.
  void pushScope(KeyScope scope) {
    _pending.clear();
    _scopes.add(scope);
  }

  /// Removes [scope] (or the most recently pushed scope when omitted) from
  /// the active stack. Returns whether something was removed.
  ///
  /// A buffered prefix is dropped when a scope is removed: it was started
  /// against the previous scope stack, so it must not resolve against the new
  /// one.
  bool popScope([KeyScope? scope]) {
    if (_scopes.isEmpty) return false;
    if (scope == null) {
      _scopes.removeLast();
      _pending.clear();
      return true;
    }
    final index = _scopes.lastIndexOf(scope);
    if (index < 0) return false;
    _scopes.removeAt(index);
    _pending.clear();
    return true;
  }

  /// Registers [sequence] in [scope] for [action] and returns the conflicts
  /// this registration introduced.
  ///
  /// [sequence] is space-separated key tokens (`'g t'`, `'a 1..9'`). A token
  /// equal to [digitSlot] matches one digit and buffers it. Binding a key
  /// that [scope] already maps to a different action records a [KeyConflict]
  /// and the newer registration replaces the older one. Re-registering the
  /// same action is idempotent and reports nothing.
  List<KeyConflict> bind(KeyScope scope, String sequence, String action) {
    final normalized = _normalize(sequence);
    if (normalized.isEmpty) {
      throw ArgumentError.value(sequence, 'sequence', 'must not be empty');
    }
    if (action.isEmpty) {
      throw ArgumentError.value(action, 'action', 'must not be empty');
    }
    final table = _bindings.putIfAbsent(scope, () => <String, String>{});
    final previous = table[normalized];
    final conflicts = <KeyConflict>[];
    if (previous != null && previous != action) {
      final conflict = KeyConflict(
        scope: scope,
        sequence: normalized,
        previousAction: previous,
        action: action,
      );
      _conflicts.add(conflict);
      conflicts.add(conflict);
    }
    table[normalized] = action;
    return List<KeyConflict>.unmodifiable(conflicts);
  }

  /// Removes [sequence] from [scope]. Returns whether a binding was removed.
  bool unbind(KeyScope scope, String sequence) =>
      _bindings[scope]?.remove(_normalize(sequence)) != null;

  /// The bindings registered in [scope], sequence to action.
  Map<String, String> bindingsFor(KeyScope scope) =>
      Map<String, String>.unmodifiable(_bindings[scope] ?? const {});

  /// The effective bindings of the active scopes, most specific scope first.
  ///
  /// A sequence bound in several active scopes appears once, carrying the
  /// action the most specific scope registered.
  List<KeyHint> hints() {
    final seen = <String>{};
    final hints = <KeyHint>[];
    for (final scope in _orderedScopes()) {
      final table = _bindings[scope];
      if (table == null) continue;
      for (final entry in table.entries) {
        if (seen.add(entry.key)) {
          hints.add(
            KeyHint(scope: scope, sequence: entry.key, action: entry.value),
          );
        }
      }
    }
    return List<KeyHint>.unmodifiable(hints);
  }

  /// The action [sequence] resolves to under the active scopes, or `null`.
  ///
  /// [sequence] is matched the same way [handle] matches buffered keys, so a
  /// digit-slot pattern answers for a concrete digit: with `'a 1..9'` bound,
  /// `actionFor('a 3')` returns the slot's action.
  String? actionFor(String sequence) {
    final normalized = _normalize(sequence);
    if (normalized.isEmpty) return null;
    final keys = normalized.split(' ');
    for (final scope in _orderedScopes()) {
      final table = _bindings[scope];
      if (table == null) continue;
      for (final entry in table.entries) {
        if (_match(entry.key.split(' '), keys) == _Match.exact) {
          return entry.value;
        }
      }
    }
    return null;
  }

  /// Feeds one key press into the sequence buffer.
  ///
  /// [sinceLastKey] is the time elapsed since the previous key: when it
  /// exceeds [sequenceTimeout] the stale buffer is dropped first. Returns the
  /// dispatch when the press completes a sequence, or `null` while the buffer
  /// is still waiting (a prefix, or an exact match that can still extend).
  KeyDispatch? handle(String key, {Duration sinceLastKey = Duration.zero}) {
    if (sinceLastKey > sequenceTimeout) _pending.clear();
    _pending.add(key);
    final resolution = _resolve();
    if (resolution.extendable) return null;
    _pending.clear();
    return resolution.dispatch;
  }

  /// Resolves the buffered keys when the sequence timeout fires.
  ///
  /// Returns the exact match of the buffered keys (most specific scope
  /// first), or `null` when the buffer was only a dead prefix. Either way the
  /// buffer is cleared afterwards.
  KeyDispatch? expire() {
    if (_pending.isEmpty) return null;
    final resolution = _resolve();
    _pending.clear();
    return resolution.dispatch;
  }

  /// Drops any buffered keys.
  void reset() => _pending.clear();

  ({KeyDispatch? dispatch, bool extendable}) _resolve() {
    KeyDispatch? dispatch;
    var extendable = false;
    for (final scope in _orderedScopes()) {
      final table = _bindings[scope];
      if (table == null) continue;
      for (final entry in table.entries) {
        final pattern = entry.key.split(' ');
        switch (_match(pattern, _pending)) {
          case _Match.none:
            continue;
          case _Match.prefix:
            extendable = true;
          case _Match.exact:
            dispatch ??= KeyDispatch(
              action: entry.value,
              sequence: _pending.join(' '),
              value: _capturedValue(pattern),
            );
        }
      }
    }
    return (dispatch: dispatch, extendable: extendable);
  }

  /// The active scopes deduplicated, most specific first; scopes of equal
  /// specificity keep most-recently-pushed order.
  List<KeyScope> _orderedScopes() {
    final seen = <KeyScope>{};
    final unique = <KeyScope>[];
    for (var i = _scopes.length - 1; i >= 0; i--) {
      if (seen.add(_scopes[i])) unique.add(_scopes[i]);
    }
    final byDepth = <int, List<KeyScope>>{};
    for (final scope in unique) {
      byDepth.putIfAbsent(scope.depth, () => <KeyScope>[]).add(scope);
    }
    final depths = byDepth.keys.toList()..sort((a, b) => b.compareTo(a));
    return <KeyScope>[for (final depth in depths) ...byDepth[depth]!];
  }

  static _Match _match(List<String> pattern, List<String> keys) {
    if (keys.isEmpty || keys.length > pattern.length) return _Match.none;
    for (var i = 0; i < keys.length; i++) {
      if (!_tokenMatches(pattern[i], keys[i])) return _Match.none;
    }
    return keys.length == pattern.length ? _Match.exact : _Match.prefix;
  }

  static bool _tokenMatches(String token, String key) {
    if (token == key) return true;
    if (token != digitSlot || key.length != 1) return false;
    final code = key.codeUnitAt(0);
    return code >= 0x31 && code <= 0x39; // '1'..'9'
  }

  int? _capturedValue(List<String> pattern) {
    int? value;
    for (var i = 0; i < pattern.length && i < _pending.length; i++) {
      if (pattern[i] == digitSlot) value = int.parse(_pending[i]);
    }
    return value;
  }

  static String _normalize(String sequence) => sequence
      .trim()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .join(' ');
}

enum _Match { none, prefix, exact }
