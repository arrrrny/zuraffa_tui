// dart format width=80
part of 'key_bindings.dart';

// ignore_for_file: type=lint
final class KeyBinding implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const KeyBinding({required this.action, required this.keys});

  KeyBinding.fromTrusted({required this.action, required Set<String> keys})
    : keys = Set<String>.unmodifiable(keys);

  final KeyAction action;

  final Set<String> keys;

  static const KeyBindingLenses lenses = KeyBindingLenses();

  static const ZorphyValueDescriptor<KeyBinding> descriptor =
      _KeyBindingDescriptor._();

  static const String actionPointer = '/action';

  static const String keysPointer = '/keys';

  KeyBindingCopyWith get copyWith => _KeyBindingCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is KeyBinding &&
        this.action == other.action &&
        ZorphyCollections.equals(this.keys, other.keys);
  }

  @override
  int get hashCode => Object.hashAll([action, ZorphyCollections.hash(keys)]);

  @override
  String toString() => 'KeyBinding(action: ${action}, keys: ${keys})';

  static ZorphyBoundaryResult<KeyBinding> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
    int depth = 0,
    int maxDepth = 64,
  }) {
    final violations = <FieldViolation>[];
    var rawMap = raw;
    final persistedVersion = rawMap['schemaVersion'] ?? 1;
    if (persistedVersion is! int) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion > 1) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int <= 1',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion < 1) {
      rawMap = rawMap;
    }
    if (rawMap.containsKey('schemaVersion')) {
      rawMap = Map<String, Object?>.of(rawMap)..remove('schemaVersion');
    }
    if (depth > maxDepth) {
      return BoundaryErr<KeyBinding>(
        targetType: 'KeyBinding',
        violations: <FieldViolation>[
          FieldViolation(
            path: '',
            expected: 'depth <= $maxDepth',
            actual: 'depth $depth',
            code: 'max_depth_exceeded',
          ),
        ],
      );
    }
    if (mode == ZorphyWireMode.strict) {
      for (final key in rawMap.keys) {
        if (!<String>{'action', 'keys'}.contains(key)) {
          violations.add(
            FieldViolation(
              path: '/${ZorphyPatchWire.pointerToken(key)}',
              expected: 'a declared field',
              actual: 'unknown key',
              code: 'unknown_field',
            ),
          );
        }
      }
    }
    final Object? raw_action = rawMap['action'];
    final KeyAction? _action = ZorphyPatchWire.enumByName<KeyAction>(
      KeyAction.values,
      raw_action,
      actionPointer,
      violations,
    );
    final Object? raw_keys = rawMap['keys'];
    Set<String>? _keys;
    final list_keys = _boundaryList(raw_keys, keysPointer, violations);
    if (list_keys != null) {
      final decoded_keys = <String>{};
      for (var i = 0; i < list_keys.length; i++) {
        final path_keys = keysPointer + '[$i]';
        final element_keys = _boundaryAs<String>(
          list_keys[i],
          path_keys,
          violations,
        );
        if (element_keys != null) {
          _boundarySetAdd(
            decoded_keys,
            element_keys,
            path_keys,
            violations,
            mode == ZorphyWireMode.strict,
          );
        }
      }
      _keys = decoded_keys;
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<KeyBinding>(
        targetType: 'KeyBinding',
        violations: violations,
      );
    }
    return BoundaryOk<KeyBinding>(
      KeyBinding.fromTrusted(action: _action!, keys: _keys!),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding KeyBinding',
      );
    }
    final map = <String, Object?>{};
    map['action'] = this.action.name;
    map['keys'] = (List<Object?>.of(this.keys, growable: false)..sort());
    return map;
  }

  static ZorphyBoundaryResult<KeyBinding> fromJson(Map<String, dynamic> json) {
    return KeyBinding.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [KeyBinding].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<KeyBinding, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      actionPointer => ZorphyLens<KeyBinding, Object?>(
        path: actionPointer,
        get: (root) => root.action,
        set: (root, value) => root.copyWith(action: value as KeyAction),
      ),
      keysPointer => ZorphyLens<KeyBinding, Object?>(
        path: keysPointer,
        get: (root) => root.keys,
        set: (root, value) => root.copyWith(keys: value as Set<String>),
      ),
      _ => null,
    };
  }
}

abstract interface class KeyBindingCopyWith {
  KeyBinding call({KeyAction? action, Set<String>? keys});
}

final class _KeyBindingCopyWith implements KeyBindingCopyWith {
  const _KeyBindingCopyWith(this._value);

  final KeyBinding _value;

  @override
  KeyBinding call({Object? action, Object? keys}) {
    _value;
    return KeyBinding.fromTrusted(
      action: action == null ? _value.action : action as KeyAction,
      keys: keys == null ? _value.keys : keys as Set<String>,
    );
  }
}

class KeyBindingMockData {
  KeyBindingMockData._();

  static KeyBinding single({int seed = 0, int depth = 0}) {
    return KeyBinding.fromTrusted(
      action: KeyAction.values[seed % KeyAction.values.length],
      keys: {'keys-${seed}'},
    );
  }

  static KeyBinding? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<KeyBinding> list({int count = 10}) {
    return List<KeyBinding>.generate(count, (index) => single(seed: index));
  }
}

final class KeyBindings implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const KeyBindings({required this.bindings});

  KeyBindings.fromTrusted({required List<KeyBinding> bindings})
    : bindings = List<KeyBinding>.unmodifiable(bindings);

  final List<KeyBinding> bindings;

  static const KeyBindingsLenses lenses = KeyBindingsLenses();

  static const ZorphyValueDescriptor<KeyBindings> descriptor =
      _KeyBindingsDescriptor._();

  static const String bindingsPointer = '/bindings';

  KeyBindingsCopyWith get copyWith => _KeyBindingsCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is KeyBindings &&
        ZorphyCollections.equals(this.bindings, other.bindings);
  }

  @override
  int get hashCode => Object.hashAll([ZorphyCollections.hash(bindings)]);

  @override
  String toString() => 'KeyBindings(bindings: ${bindings})';

  static ZorphyBoundaryResult<KeyBindings> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
    int depth = 0,
    int maxDepth = 64,
  }) {
    final violations = <FieldViolation>[];
    var rawMap = raw;
    final persistedVersion = rawMap['schemaVersion'] ?? 1;
    if (persistedVersion is! int) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion > 1) {
      violations.add(
        FieldViolation(
          path: '/schemaVersion',
          expected: 'int <= 1',
          actual: _boundaryDescribe(persistedVersion),
        ),
      );
    } else if (persistedVersion < 1) {
      rawMap = rawMap;
    }
    if (rawMap.containsKey('schemaVersion')) {
      rawMap = Map<String, Object?>.of(rawMap)..remove('schemaVersion');
    }
    if (depth > maxDepth) {
      return BoundaryErr<KeyBindings>(
        targetType: 'KeyBindings',
        violations: <FieldViolation>[
          FieldViolation(
            path: '',
            expected: 'depth <= $maxDepth',
            actual: 'depth $depth',
            code: 'max_depth_exceeded',
          ),
        ],
      );
    }
    if (mode == ZorphyWireMode.strict) {
      for (final key in rawMap.keys) {
        if (!<String>{'bindings'}.contains(key)) {
          violations.add(
            FieldViolation(
              path: '/${ZorphyPatchWire.pointerToken(key)}',
              expected: 'a declared field',
              actual: 'unknown key',
              code: 'unknown_field',
            ),
          );
        }
      }
    }
    final Object? raw_bindings = rawMap['bindings'];
    List<KeyBinding>? _bindings;
    final list_bindings = _boundaryList(
      raw_bindings,
      bindingsPointer,
      violations,
    );
    if (list_bindings != null) {
      final decoded_bindings = <KeyBinding>[];
      for (var i = 0; i < list_bindings.length; i++) {
        final path_bindings = bindingsPointer + '[$i]';
        final element_bindings = _boundaryObject(
          list_bindings[i],
          path_bindings,
          violations,
        );
        if (element_bindings != null) {
          KeyBinding.fromWire(
            element_bindings,
            mode: mode,
            depth: depth + 1,
            maxDepth: maxDepth,
          ).fold(
            (value) => decoded_bindings.add(value),
            (error) => violations.addAll(
              _boundaryPrefix(error.violations, path_bindings),
            ),
          );
        }
      }
      _bindings = decoded_bindings;
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<KeyBindings>(
        targetType: 'KeyBindings',
        violations: violations,
      );
    }
    return BoundaryOk<KeyBindings>(
      KeyBindings.fromTrusted(bindings: _bindings!),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding KeyBindings',
      );
    }
    final map = <String, Object?>{};
    map['bindings'] = this.bindings
        .map((e) => e.toWire(depth: depth + 1, maxDepth: maxDepth))
        .toList();
    return map;
  }

  static ZorphyBoundaryResult<KeyBindings> fromJson(Map<String, dynamic> json) {
    return KeyBindings.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [KeyBindings].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<KeyBindings, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      bindingsPointer => ZorphyLens<KeyBindings, Object?>(
        path: bindingsPointer,
        get: (root) => root.bindings,
        set: (root, value) =>
            root.copyWith(bindings: value as List<KeyBinding>),
      ),
      _ => null,
    };
  }
}

abstract interface class KeyBindingsCopyWith {
  KeyBindings call({List<KeyBinding>? bindings});
}

final class _KeyBindingsCopyWith implements KeyBindingsCopyWith {
  const _KeyBindingsCopyWith(this._value);

  final KeyBindings _value;

  @override
  KeyBindings call({Object? bindings}) {
    _value;
    return KeyBindings.fromTrusted(
      bindings: bindings == null
          ? _value.bindings
          : bindings as List<KeyBinding>,
    );
  }
}

class KeyBindingsMockData {
  KeyBindingsMockData._();

  static KeyBindings single({int seed = 0, int depth = 0}) {
    if (depth > 8) {
      throw UnsupportedError(
        'KeyBindingsMockData cannot seed a cyclic contract graph: the nested chain is deeper than 8 levels',
      );
    }
    return KeyBindings.fromTrusted(
      bindings: [?KeyBindingMockData.maybeSingle(seed: seed, depth: depth + 1)],
    );
  }

  static KeyBindings? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<KeyBindings> list({int count = 10}) {
    return List<KeyBindings>.generate(count, (index) => single(seed: index));
  }
}

String _boundaryDescribe(Object? value) {
  if (value == null) {
    return 'null';
  }
  final text = value.toString();
  final clipped = text.length > 60 ? '${text.substring(0, 60)}…' : text;
  return '${value.runtimeType} ("$clipped")';
}

List<FieldViolation> _boundaryPrefix(
  List<FieldViolation> violations,
  String path,
) {
  return violations
      .map(
        (violation) => FieldViolation(
          path: path + violation.path,
          expected: violation.expected,
          actual: violation.actual,
          code: violation.code,
        ),
      )
      .toList();
}

T? _boundaryAs<T>(Object? value, String path, List<FieldViolation> violations) {
  if (value is T) {
    return value;
  }
  violations.add(
    FieldViolation(
      path: path,
      expected: '$T',
      actual: _boundaryDescribe(value),
    ),
  );
  return null;
}

Map<String, Object?>? _boundaryObject(
  Object? value,
  String path,
  List<FieldViolation> violations,
) {
  if (value is Map<String, Object?>) {
    return value;
  }
  violations.add(
    FieldViolation(
      path: path,
      expected: 'Map<String, Object?>',
      actual: _boundaryDescribe(value),
    ),
  );
  return null;
}

List<Object?>? _boundaryList(
  Object? value,
  String path,
  List<FieldViolation> violations,
) {
  if (value is List<Object?>) {
    return value;
  }
  if (value is List) {
    return List<Object?>.of(value);
  }
  violations.add(
    FieldViolation(
      path: path,
      expected: 'List<Object?>',
      actual: _boundaryDescribe(value),
    ),
  );
  return null;
}

void _boundarySetAdd<T>(
  Set<T> target,
  T value,
  String path,
  List<FieldViolation> violations,
  bool strict,
) {
  if (target.add(value)) {
    return;
  }
  if (!strict) {
    return;
  }
  violations.add(
    FieldViolation(
      path: path,
      expected: 'unique Set<T> element',
      actual: _boundaryDescribe(value),
      code: 'duplicateElement',
    ),
  );
}

/// Typed lenses over [KeyBinding] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `KeyBinding.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class KeyBindingLenses {
  const KeyBindingLenses();

  ZorphyLens<KeyBinding, KeyAction> get action =>
      const ZorphyLens<KeyBinding, KeyAction>(
        path: KeyBinding.actionPointer,
        get: _getAction,
        set: _setAction,
      );

  static KeyAction _getAction(KeyBinding root) => root.action;

  static KeyBinding _setAction(KeyBinding root, KeyAction value) =>
      root.copyWith(action: value);

  ZorphyLens<KeyBinding, Set<String>> get keys =>
      const ZorphyLens<KeyBinding, Set<String>>(
        path: KeyBinding.keysPointer,
        get: _getKeys,
        set: _setKeys,
      );

  static Set<String> _getKeys(KeyBinding root) => root.keys;

  static KeyBinding _setKeys(KeyBinding root, Set<String> value) =>
      root.copyWith(keys: value);
}

/// Typed lenses over [KeyBindings] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `KeyBindings.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class KeyBindingsLenses {
  const KeyBindingsLenses();

  ZorphyLens<KeyBindings, List<KeyBinding>> get bindings =>
      const ZorphyLens<KeyBindings, List<KeyBinding>>(
        path: KeyBindings.bindingsPointer,
        get: _getBindings,
        set: _setBindings,
      );

  static List<KeyBinding> _getBindings(KeyBindings root) => root.bindings;

  static KeyBindings _setBindings(KeyBindings root, List<KeyBinding> value) =>
      root.copyWith(bindings: value);
}

/// Typed field descriptors over [KeyBinding] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `KeyBindingFields.all`.
abstract final class KeyBindingFields {
  static const ZorphyField<KeyBinding, KeyAction> action =
      ZorphyField<KeyBinding, KeyAction>(
        name: 'action',
        jsonKey: 'action',
        pointer: KeyBinding.actionPointer,
        get: _getAction,
        set: _setAction,
      );

  static const ZorphyField<KeyBinding, Set<String>> keys =
      ZorphyField<KeyBinding, Set<String>>(
        name: 'keys',
        jsonKey: 'keys',
        pointer: KeyBinding.keysPointer,
        get: _getKeys,
        set: _setKeys,
      );

  static final List<ZorphyField<KeyBinding, Object?>> all = List.unmodifiable([
    action.asObject,
    keys.asObject,
  ]);

  static KeyAction _getAction(KeyBinding root) => root.action;

  static KeyBinding _setAction(KeyBinding root, KeyAction value) =>
      root.copyWith(action: value);

  static Set<String> _getKeys(KeyBinding root) => root.keys;

  static KeyBinding _setKeys(KeyBinding root, Set<String> value) =>
      root.copyWith(keys: value);
}

/// Typed field descriptors over [KeyBindings] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `KeyBindingsFields.all`.
abstract final class KeyBindingsFields {
  static const ZorphyField<KeyBindings, List<KeyBinding>> bindings =
      ZorphyField<KeyBindings, List<KeyBinding>>(
        name: 'bindings',
        jsonKey: 'bindings',
        pointer: KeyBindings.bindingsPointer,
        get: _getBindings,
        set: _setBindings,
      );

  static final List<ZorphyField<KeyBindings, Object?>> all = List.unmodifiable([
    bindings.asObject,
  ]);

  static List<KeyBinding> _getBindings(KeyBindings root) => root.bindings;

  static KeyBindings _setBindings(KeyBindings root, List<KeyBinding> value) =>
      root.copyWith(bindings: value);
}

/// The reflection-free value descriptor for [KeyBinding] (arrrrny/zorphy#1167).
final class _KeyBindingDescriptor implements ZorphyValueDescriptor<KeyBinding> {
  const _KeyBindingDescriptor._();

  String get typeName {
    return 'KeyBinding';
  }

  List<Field<KeyBinding, Object?>> get fields {
    return [
      Field<KeyBinding, Object?>(
        'action',
        (entity) => entity.action,
        (entity, value) => entity.copyWith(action: value as KeyAction),
      ),
      Field<KeyBinding, Object?>(
        'keys',
        (entity) => entity.keys,
        (entity, value) => entity.copyWith(keys: value as Set<String>),
      ),
    ];
  }

  Map<String, Object?> toWire(KeyBinding entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<KeyBinding> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return KeyBinding.fromWire(raw, mode: mode);
  }

  Field<KeyBinding, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}

/// The reflection-free value descriptor for [KeyBindings] (arrrrny/zorphy#1167).
final class _KeyBindingsDescriptor
    implements ZorphyValueDescriptor<KeyBindings> {
  const _KeyBindingsDescriptor._();

  String get typeName {
    return 'KeyBindings';
  }

  List<Field<KeyBindings, Object?>> get fields {
    return [
      Field<KeyBindings, Object?>(
        'bindings',
        (entity) => entity.bindings,
        (entity, value) => entity.copyWith(bindings: value as List<KeyBinding>),
      ),
    ];
  }

  Map<String, Object?> toWire(KeyBindings entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<KeyBindings> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return KeyBindings.fromWire(raw, mode: mode);
  }

  Field<KeyBindings, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}
