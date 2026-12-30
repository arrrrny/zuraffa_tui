// dart format width=80
part of 'tui_config.dart';

// ignore_for_file: type=lint
final class _ZorphyCopyWithSentinel {
  const _ZorphyCopyWithSentinel();
}

const Object _sentinel = _ZorphyCopyWithSentinel();
bool _zorphyCopyWithIdentical(Object? a, Object? b) {
  return identical(a, b);
}

final class TuiConfig implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const TuiConfig({
    required this.values,
    this.configFile,
    this.helpRequested = false,
  });

  TuiConfig.fromTrusted({
    required Map<String, String> values,
    this.configFile,
    this.helpRequested = false,
  }) : values = Map<String, String>.unmodifiable(values);

  final Map<String, String> values;

  final String? configFile;

  final bool helpRequested;

  static const TuiConfigLenses lenses = TuiConfigLenses();

  static const ZorphyValueDescriptor<TuiConfig> descriptor =
      _TuiConfigDescriptor._();

  static const String valuesPointer = '/values';

  static const String configFilePointer = '/configFile';

  static const String helpRequestedPointer = '/helpRequested';

  TuiConfigCopyWith get copyWith => _TuiConfigCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TuiConfig &&
        ZorphyCollections.equals(this.values, other.values) &&
        this.configFile == other.configFile &&
        this.helpRequested == other.helpRequested;
  }

  @override
  int get hashCode => Object.hashAll([
    ZorphyCollections.hash(values),
    configFile,
    helpRequested,
  ]);

  @override
  String toString() =>
      'TuiConfig(values: ${values}, configFile: ${configFile}, helpRequested: ${helpRequested})';

  static ZorphyBoundaryResult<TuiConfig> fromWire(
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
      return BoundaryErr<TuiConfig>(
        targetType: 'TuiConfig',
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
        if (!<String>{'values', 'configFile', 'helpRequested'}.contains(key)) {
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
    final Object? raw_values = rawMap['values'];
    Map<String, String>? _values;
    final map_values = _boundaryObject(raw_values, valuesPointer, violations);
    if (map_values != null) {
      final decoded_values = <String, String>{};
      for (final entry in map_values.entries) {
        final path_values =
            valuesPointer + '/' + ZorphyPatchWire.pointerToken(entry.key);
        final element_values = _boundaryAs<String>(
          map_values[entry.key],
          path_values,
          violations,
        );
        if (element_values != null) {
          decoded_values[entry.key] = element_values;
        }
      }
      _values = decoded_values;
    }
    final Object? raw_configFile = rawMap['configFile'];
    String? _configFile;
    if (raw_configFile != null) {
      _configFile = _boundaryAs<String>(
        raw_configFile,
        configFilePointer,
        violations,
      );
    }
    final Object? raw_helpRequested = rawMap['helpRequested'];
    bool? _helpRequested;
    if (rawMap.containsKey('helpRequested')) {
      _helpRequested = _boundaryAs<bool>(
        raw_helpRequested,
        helpRequestedPointer,
        violations,
      );
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<TuiConfig>(
        targetType: 'TuiConfig',
        violations: violations,
      );
    }
    return BoundaryOk<TuiConfig>(
      TuiConfig.fromTrusted(
        values: _values!,
        configFile: _configFile,
        helpRequested: rawMap.containsKey('helpRequested')
            ? _helpRequested!
            : _zorphyDefault_helpRequested(),
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding TuiConfig',
      );
    }
    final map = <String, Object?>{};
    map['values'] = this.values;
    final _configFile = this.configFile;
    if (_configFile != null) {
      map['configFile'] = _configFile;
    }
    map['helpRequested'] = this.helpRequested;
    return map;
  }

  static bool _zorphyDefault_helpRequested() {
    return false;
  }

  static ZorphyBoundaryResult<TuiConfig> fromJson(Map<String, dynamic> json) {
    return TuiConfig.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [TuiConfig].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<TuiConfig, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      valuesPointer => ZorphyLens<TuiConfig, Object?>(
        path: valuesPointer,
        get: (root) => root.values,
        set: (root, value) =>
            root.copyWith(values: value as Map<String, String>),
      ),
      configFilePointer => ZorphyLens<TuiConfig, Object?>(
        path: configFilePointer,
        get: (root) => root.configFile,
        set: (root, value) => root.copyWith(configFile: value as String?),
      ),
      helpRequestedPointer => ZorphyLens<TuiConfig, Object?>(
        path: helpRequestedPointer,
        get: (root) => root.helpRequested,
        set: (root, value) => root.copyWith(helpRequested: value as bool),
      ),
      _ => null,
    };
  }
}

abstract interface class TuiConfigCopyWith {
  TuiConfig call({
    Map<String, String>? values,
    Object? configFile = _sentinel,
    bool? helpRequested,
  });
}

final class _TuiConfigCopyWith implements TuiConfigCopyWith {
  const _TuiConfigCopyWith(this._value);

  final TuiConfig _value;

  @override
  TuiConfig call({
    Object? values,
    Object? configFile = _sentinel,
    Object? helpRequested,
  }) {
    _value;
    return TuiConfig.fromTrusted(
      values: values == null ? _value.values : values as Map<String, String>,
      configFile: _zorphyCopyWithIdentical(configFile, _sentinel)
          ? _value.configFile
          : configFile as String?,
      helpRequested: helpRequested == null
          ? _value.helpRequested
          : helpRequested as bool,
    );
  }
}

class TuiConfigMockData {
  TuiConfigMockData._();

  static TuiConfig single({int seed = 0, int depth = 0}) {
    return TuiConfig.fromTrusted(
      values: {'values-${seed}': 'values-${seed}'},
      configFile: 'configfile-${seed}',
      helpRequested: (seed + 21) % 2 == 0,
    );
  }

  static TuiConfig? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<TuiConfig> list({int count = 10}) {
    return List<TuiConfig>.generate(count, (index) => single(seed: index));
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

/// Typed lenses over [TuiConfig] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `TuiConfig.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class TuiConfigLenses {
  const TuiConfigLenses();

  ZorphyLens<TuiConfig, Map<String, String>> get values =>
      const ZorphyLens<TuiConfig, Map<String, String>>(
        path: TuiConfig.valuesPointer,
        get: _getValues,
        set: _setValues,
      );

  static Map<String, String> _getValues(TuiConfig root) => root.values;

  static TuiConfig _setValues(TuiConfig root, Map<String, String> value) =>
      root.copyWith(values: value);

  ZorphyLens<TuiConfig, String?> get configFile =>
      const ZorphyLens<TuiConfig, String?>(
        path: TuiConfig.configFilePointer,
        get: _getConfigFile,
        set: _setConfigFile,
      );

  static String? _getConfigFile(TuiConfig root) => root.configFile;

  static TuiConfig _setConfigFile(TuiConfig root, String? value) =>
      root.copyWith(configFile: value);

  ZorphyLens<TuiConfig, bool> get helpRequested =>
      const ZorphyLens<TuiConfig, bool>(
        path: TuiConfig.helpRequestedPointer,
        get: _getHelpRequested,
        set: _setHelpRequested,
      );

  static bool _getHelpRequested(TuiConfig root) => root.helpRequested;

  static TuiConfig _setHelpRequested(TuiConfig root, bool value) =>
      root.copyWith(helpRequested: value);
}

/// Typed field descriptors over [TuiConfig] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `TuiConfigFields.all`.
abstract final class TuiConfigFields {
  static const ZorphyField<TuiConfig, Map<String, String>> values =
      ZorphyField<TuiConfig, Map<String, String>>(
        name: 'values',
        jsonKey: 'values',
        pointer: TuiConfig.valuesPointer,
        get: _getValues,
        set: _setValues,
      );

  static const ZorphyField<TuiConfig, String?> configFile =
      ZorphyField<TuiConfig, String?>(
        name: 'configFile',
        jsonKey: 'configFile',
        pointer: TuiConfig.configFilePointer,
        get: _getConfigFile,
        set: _setConfigFile,
      );

  static const ZorphyField<TuiConfig, bool> helpRequested =
      ZorphyField<TuiConfig, bool>(
        name: 'helpRequested',
        jsonKey: 'helpRequested',
        pointer: TuiConfig.helpRequestedPointer,
        get: _getHelpRequested,
        set: _setHelpRequested,
      );

  static final List<ZorphyField<TuiConfig, Object?>> all = List.unmodifiable([
    values.asObject,
    configFile.asObject,
    helpRequested.asObject,
  ]);

  static Map<String, String> _getValues(TuiConfig root) => root.values;

  static TuiConfig _setValues(TuiConfig root, Map<String, String> value) =>
      root.copyWith(values: value);

  static String? _getConfigFile(TuiConfig root) => root.configFile;

  static TuiConfig _setConfigFile(TuiConfig root, String? value) =>
      root.copyWith(configFile: value);

  static bool _getHelpRequested(TuiConfig root) => root.helpRequested;

  static TuiConfig _setHelpRequested(TuiConfig root, bool value) =>
      root.copyWith(helpRequested: value);
}

/// The reflection-free value descriptor for [TuiConfig] (arrrrny/zorphy#1167).
final class _TuiConfigDescriptor implements ZorphyValueDescriptor<TuiConfig> {
  const _TuiConfigDescriptor._();

  String get typeName {
    return 'TuiConfig';
  }

  List<Field<TuiConfig, Object?>> get fields {
    return [
      Field<TuiConfig, Object?>(
        'values',
        (entity) => entity.values,
        (entity, value) =>
            entity.copyWith(values: value as Map<String, String>),
      ),
      Field<TuiConfig, Object?>(
        'configFile',
        (entity) => entity.configFile,
        (entity, value) => entity.copyWith(configFile: value as String?),
      ),
      Field<TuiConfig, Object?>(
        'helpRequested',
        (entity) => entity.helpRequested,
        (entity, value) => entity.copyWith(helpRequested: value as bool),
      ),
    ];
  }

  Map<String, Object?> toWire(TuiConfig entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<TuiConfig> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return TuiConfig.fromWire(raw, mode: mode);
  }

  Field<TuiConfig, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}
