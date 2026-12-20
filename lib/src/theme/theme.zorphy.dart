// dart format width=80
part of 'theme.dart';

// ignore_for_file: type=lint
final class TuiColor implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const TuiColor({
    required this.fg,
    required this.bg,
    this.bold = false,
    this.italic = false,
    this.dim = false,
    this.reverse = false,
  });

  const TuiColor.fromTrusted({
    required this.fg,
    required this.bg,
    this.bold = false,
    this.italic = false,
    this.dim = false,
    this.reverse = false,
  });

  final String fg;

  final String bg;

  final bool bold;

  final bool italic;

  final bool dim;

  final bool reverse;

  static const TuiColorLenses lenses = TuiColorLenses();

  static const ZorphyValueDescriptor<TuiColor> descriptor =
      _TuiColorDescriptor._();

  static const String fgPointer = '/fg';

  static const String bgPointer = '/bg';

  static const String boldPointer = '/bold';

  static const String italicPointer = '/italic';

  static const String dimPointer = '/dim';

  static const String reversePointer = '/reverse';

  TuiColorCopyWith get copyWith => _TuiColorCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TuiColor &&
        this.fg == other.fg &&
        this.bg == other.bg &&
        this.bold == other.bold &&
        this.italic == other.italic &&
        this.dim == other.dim &&
        this.reverse == other.reverse;
  }

  @override
  int get hashCode => Object.hashAll([fg, bg, bold, italic, dim, reverse]);

  @override
  String toString() =>
      'TuiColor(fg: ${fg}, bg: ${bg}, bold: ${bold}, italic: ${italic}, dim: ${dim}, reverse: ${reverse})';

  static ZorphyBoundaryResult<TuiColor> fromWire(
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
      return BoundaryErr<TuiColor>(
        targetType: 'TuiColor',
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
        if (!<String>{
          'fg',
          'bg',
          'bold',
          'italic',
          'dim',
          'reverse',
        }.contains(key)) {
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
    final Object? raw_fg = rawMap['fg'];
    final String? _fg = _boundaryAs<String>(raw_fg, fgPointer, violations);
    final Object? raw_bg = rawMap['bg'];
    final String? _bg = _boundaryAs<String>(raw_bg, bgPointer, violations);
    final Object? raw_bold = rawMap['bold'];
    bool? _bold;
    if (rawMap.containsKey('bold')) {
      _bold = _boundaryAs<bool>(raw_bold, boldPointer, violations);
    }
    final Object? raw_italic = rawMap['italic'];
    bool? _italic;
    if (rawMap.containsKey('italic')) {
      _italic = _boundaryAs<bool>(raw_italic, italicPointer, violations);
    }
    final Object? raw_dim = rawMap['dim'];
    bool? _dim;
    if (rawMap.containsKey('dim')) {
      _dim = _boundaryAs<bool>(raw_dim, dimPointer, violations);
    }
    final Object? raw_reverse = rawMap['reverse'];
    bool? _reverse;
    if (rawMap.containsKey('reverse')) {
      _reverse = _boundaryAs<bool>(raw_reverse, reversePointer, violations);
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<TuiColor>(
        targetType: 'TuiColor',
        violations: violations,
      );
    }
    return BoundaryOk<TuiColor>(
      TuiColor.fromTrusted(
        fg: _fg!,
        bg: _bg!,
        bold: rawMap.containsKey('bold') ? _bold! : _zorphyDefault_bold(),
        italic: rawMap.containsKey('italic')
            ? _italic!
            : _zorphyDefault_italic(),
        dim: rawMap.containsKey('dim') ? _dim! : _zorphyDefault_dim(),
        reverse: rawMap.containsKey('reverse')
            ? _reverse!
            : _zorphyDefault_reverse(),
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding TuiColor',
      );
    }
    final map = <String, Object?>{};
    map['fg'] = this.fg;
    map['bg'] = this.bg;
    map['bold'] = this.bold;
    map['italic'] = this.italic;
    map['dim'] = this.dim;
    map['reverse'] = this.reverse;
    return map;
  }

  static bool _zorphyDefault_bold() {
    return false;
  }

  static bool _zorphyDefault_italic() {
    return false;
  }

  static bool _zorphyDefault_dim() {
    return false;
  }

  static bool _zorphyDefault_reverse() {
    return false;
  }

  static ZorphyBoundaryResult<TuiColor> fromJson(Map<String, dynamic> json) {
    return TuiColor.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [TuiColor].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<TuiColor, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      fgPointer => ZorphyLens<TuiColor, Object?>(
        path: fgPointer,
        get: (root) => root.fg,
        set: (root, value) => root.copyWith(fg: value as String),
      ),
      bgPointer => ZorphyLens<TuiColor, Object?>(
        path: bgPointer,
        get: (root) => root.bg,
        set: (root, value) => root.copyWith(bg: value as String),
      ),
      boldPointer => ZorphyLens<TuiColor, Object?>(
        path: boldPointer,
        get: (root) => root.bold,
        set: (root, value) => root.copyWith(bold: value as bool),
      ),
      italicPointer => ZorphyLens<TuiColor, Object?>(
        path: italicPointer,
        get: (root) => root.italic,
        set: (root, value) => root.copyWith(italic: value as bool),
      ),
      dimPointer => ZorphyLens<TuiColor, Object?>(
        path: dimPointer,
        get: (root) => root.dim,
        set: (root, value) => root.copyWith(dim: value as bool),
      ),
      reversePointer => ZorphyLens<TuiColor, Object?>(
        path: reversePointer,
        get: (root) => root.reverse,
        set: (root, value) => root.copyWith(reverse: value as bool),
      ),
      _ => null,
    };
  }
}

abstract interface class TuiColorCopyWith {
  TuiColor call({
    String? fg,
    String? bg,
    bool? bold,
    bool? italic,
    bool? dim,
    bool? reverse,
  });
}

final class _TuiColorCopyWith implements TuiColorCopyWith {
  const _TuiColorCopyWith(this._value);

  final TuiColor _value;

  @override
  TuiColor call({
    Object? fg,
    Object? bg,
    Object? bold,
    Object? italic,
    Object? dim,
    Object? reverse,
  }) {
    _value;
    return TuiColor.fromTrusted(
      fg: fg == null ? _value.fg : fg as String,
      bg: bg == null ? _value.bg : bg as String,
      bold: bold == null ? _value.bold : bold as bool,
      italic: italic == null ? _value.italic : italic as bool,
      dim: dim == null ? _value.dim : dim as bool,
      reverse: reverse == null ? _value.reverse : reverse as bool,
    );
  }
}

class TuiColorMockData {
  TuiColorMockData._();

  static TuiColor single({int seed = 0, int depth = 0}) {
    return TuiColor.fromTrusted(
      fg: 'fg-${seed}',
      bg: 'bg-${seed}',
      bold: (seed + 637) % 2 == 0,
      italic: seed.isEven,
      dim: seed.isEven,
      reverse: seed.isEven,
    );
  }

  static TuiColor? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<TuiColor> list({int count = 10}) {
    return List<TuiColor>.generate(count, (index) => single(seed: index));
  }
}

final class TuiEmphasis implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const TuiEmphasis({
    required this.high,
    required this.medium,
    required this.low,
    required this.muted,
  });

  const TuiEmphasis.fromTrusted({
    required this.high,
    required this.medium,
    required this.low,
    required this.muted,
  });

  final TuiColor high;

  final TuiColor medium;

  final TuiColor low;

  final TuiColor muted;

  static const TuiEmphasisLenses lenses = TuiEmphasisLenses();

  static const ZorphyValueDescriptor<TuiEmphasis> descriptor =
      _TuiEmphasisDescriptor._();

  static const String highPointer = '/high';

  static const String mediumPointer = '/medium';

  static const String lowPointer = '/low';

  static const String mutedPointer = '/muted';

  TuiEmphasisCopyWith get copyWith => _TuiEmphasisCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TuiEmphasis &&
        this.high == other.high &&
        this.medium == other.medium &&
        this.low == other.low &&
        this.muted == other.muted;
  }

  @override
  int get hashCode => Object.hashAll([high, medium, low, muted]);

  @override
  String toString() =>
      'TuiEmphasis(high: ${high}, medium: ${medium}, low: ${low}, muted: ${muted})';

  static ZorphyBoundaryResult<TuiEmphasis> fromWire(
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
      return BoundaryErr<TuiEmphasis>(
        targetType: 'TuiEmphasis',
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
        if (!<String>{'high', 'medium', 'low', 'muted'}.contains(key)) {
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
    final Object? raw_high = rawMap['high'];
    TuiColor? _high;
    final map_high = _boundaryObject(raw_high, highPointer, violations);
    if (map_high != null) {
      TuiColor.fromWire(
        map_high,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _high = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, highPointer)),
      );
    }
    final Object? raw_medium = rawMap['medium'];
    TuiColor? _medium;
    final map_medium = _boundaryObject(raw_medium, mediumPointer, violations);
    if (map_medium != null) {
      TuiColor.fromWire(
        map_medium,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _medium = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, mediumPointer)),
      );
    }
    final Object? raw_low = rawMap['low'];
    TuiColor? _low;
    final map_low = _boundaryObject(raw_low, lowPointer, violations);
    if (map_low != null) {
      TuiColor.fromWire(
        map_low,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _low = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, lowPointer)),
      );
    }
    final Object? raw_muted = rawMap['muted'];
    TuiColor? _muted;
    final map_muted = _boundaryObject(raw_muted, mutedPointer, violations);
    if (map_muted != null) {
      TuiColor.fromWire(
        map_muted,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _muted = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, mutedPointer)),
      );
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<TuiEmphasis>(
        targetType: 'TuiEmphasis',
        violations: violations,
      );
    }
    return BoundaryOk<TuiEmphasis>(
      TuiEmphasis.fromTrusted(
        high: _high!,
        medium: _medium!,
        low: _low!,
        muted: _muted!,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding TuiEmphasis',
      );
    }
    final map = <String, Object?>{};
    map['high'] = this.high.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['medium'] = this.medium.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['low'] = this.low.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['muted'] = this.muted.toWire(depth: depth + 1, maxDepth: maxDepth);
    return map;
  }

  static ZorphyBoundaryResult<TuiEmphasis> fromJson(Map<String, dynamic> json) {
    return TuiEmphasis.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [TuiEmphasis].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<TuiEmphasis, Object?>? resolvePath(String pointer) {
    final separator = pointer.indexOf('/', 1);
    if (separator > 0) {
      final remainder = pointer.substring(separator);
      if (pointer.startsWith('/high/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiEmphasis, TuiColor>(
          path: highPointer,
          get: (root) => root.high,
          set: (root, value) => root.copyWith(high: value),
        ).then(nested);
      }
      if (pointer.startsWith('/medium/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiEmphasis, TuiColor>(
          path: mediumPointer,
          get: (root) => root.medium,
          set: (root, value) => root.copyWith(medium: value),
        ).then(nested);
      }
      if (pointer.startsWith('/low/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiEmphasis, TuiColor>(
          path: lowPointer,
          get: (root) => root.low,
          set: (root, value) => root.copyWith(low: value),
        ).then(nested);
      }
      if (pointer.startsWith('/muted/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiEmphasis, TuiColor>(
          path: mutedPointer,
          get: (root) => root.muted,
          set: (root, value) => root.copyWith(muted: value),
        ).then(nested);
      }
    }
    return switch (pointer) {
      highPointer => ZorphyLens<TuiEmphasis, Object?>(
        path: highPointer,
        get: (root) => root.high,
        set: (root, value) => root.copyWith(high: value as TuiColor),
      ),
      mediumPointer => ZorphyLens<TuiEmphasis, Object?>(
        path: mediumPointer,
        get: (root) => root.medium,
        set: (root, value) => root.copyWith(medium: value as TuiColor),
      ),
      lowPointer => ZorphyLens<TuiEmphasis, Object?>(
        path: lowPointer,
        get: (root) => root.low,
        set: (root, value) => root.copyWith(low: value as TuiColor),
      ),
      mutedPointer => ZorphyLens<TuiEmphasis, Object?>(
        path: mutedPointer,
        get: (root) => root.muted,
        set: (root, value) => root.copyWith(muted: value as TuiColor),
      ),
      _ => null,
    };
  }
}

abstract interface class TuiEmphasisCopyWith {
  TuiEmphasis call({
    TuiColor? high,
    TuiColor? medium,
    TuiColor? low,
    TuiColor? muted,
  });
}

final class _TuiEmphasisCopyWith implements TuiEmphasisCopyWith {
  const _TuiEmphasisCopyWith(this._value);

  final TuiEmphasis _value;

  @override
  TuiEmphasis call({Object? high, Object? medium, Object? low, Object? muted}) {
    _value;
    return TuiEmphasis.fromTrusted(
      high: high == null ? _value.high : high as TuiColor,
      medium: medium == null ? _value.medium : medium as TuiColor,
      low: low == null ? _value.low : low as TuiColor,
      muted: muted == null ? _value.muted : muted as TuiColor,
    );
  }
}

class TuiEmphasisMockData {
  TuiEmphasisMockData._();

  static TuiEmphasis single({int seed = 0, int depth = 0}) {
    if (depth > 8) {
      throw UnsupportedError(
        'TuiEmphasisMockData cannot seed a cyclic contract graph: the nested chain is deeper than 8 levels',
      );
    }
    return TuiEmphasis.fromTrusted(
      high: TuiColorMockData.single(seed: seed, depth: depth + 1),
      medium: TuiColorMockData.single(seed: seed, depth: depth + 1),
      low: TuiColorMockData.single(seed: seed, depth: depth + 1),
      muted: TuiColorMockData.single(seed: seed, depth: depth + 1),
    );
  }

  static TuiEmphasis? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<TuiEmphasis> list({int count = 10}) {
    return List<TuiEmphasis>.generate(count, (index) => single(seed: index));
  }
}

final class TuiSpacing implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const TuiSpacing({
    required this.xxs,
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
  });

  const TuiSpacing.fromTrusted({
    required this.xxs,
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
  });

  final int xxs;

  final int xs;

  final int sm;

  final int md;

  final int lg;

  final int xl;

  static const TuiSpacingLenses lenses = TuiSpacingLenses();

  static const ZorphyValueDescriptor<TuiSpacing> descriptor =
      _TuiSpacingDescriptor._();

  static const String xxsPointer = '/xxs';

  static const String xsPointer = '/xs';

  static const String smPointer = '/sm';

  static const String mdPointer = '/md';

  static const String lgPointer = '/lg';

  static const String xlPointer = '/xl';

  TuiSpacingCopyWith get copyWith => _TuiSpacingCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TuiSpacing &&
        this.xxs == other.xxs &&
        this.xs == other.xs &&
        this.sm == other.sm &&
        this.md == other.md &&
        this.lg == other.lg &&
        this.xl == other.xl;
  }

  @override
  int get hashCode => Object.hashAll([xxs, xs, sm, md, lg, xl]);

  @override
  String toString() =>
      'TuiSpacing(xxs: ${xxs}, xs: ${xs}, sm: ${sm}, md: ${md}, lg: ${lg}, xl: ${xl})';

  static ZorphyBoundaryResult<TuiSpacing> fromWire(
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
      return BoundaryErr<TuiSpacing>(
        targetType: 'TuiSpacing',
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
        if (!<String>{'xxs', 'xs', 'sm', 'md', 'lg', 'xl'}.contains(key)) {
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
    final Object? raw_xxs = rawMap['xxs'];
    final int? _xxs = _boundaryAs<int>(raw_xxs, xxsPointer, violations);
    final Object? raw_xs = rawMap['xs'];
    final int? _xs = _boundaryAs<int>(raw_xs, xsPointer, violations);
    final Object? raw_sm = rawMap['sm'];
    final int? _sm = _boundaryAs<int>(raw_sm, smPointer, violations);
    final Object? raw_md = rawMap['md'];
    final int? _md = _boundaryAs<int>(raw_md, mdPointer, violations);
    final Object? raw_lg = rawMap['lg'];
    final int? _lg = _boundaryAs<int>(raw_lg, lgPointer, violations);
    final Object? raw_xl = rawMap['xl'];
    final int? _xl = _boundaryAs<int>(raw_xl, xlPointer, violations);
    if (violations.isNotEmpty) {
      return BoundaryErr<TuiSpacing>(
        targetType: 'TuiSpacing',
        violations: violations,
      );
    }
    return BoundaryOk<TuiSpacing>(
      TuiSpacing.fromTrusted(
        xxs: _xxs!,
        xs: _xs!,
        sm: _sm!,
        md: _md!,
        lg: _lg!,
        xl: _xl!,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding TuiSpacing',
      );
    }
    final map = <String, Object?>{};
    map['xxs'] = this.xxs;
    map['xs'] = this.xs;
    map['sm'] = this.sm;
    map['md'] = this.md;
    map['lg'] = this.lg;
    map['xl'] = this.xl;
    return map;
  }

  static ZorphyBoundaryResult<TuiSpacing> fromJson(Map<String, dynamic> json) {
    return TuiSpacing.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [TuiSpacing].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<TuiSpacing, Object?>? resolvePath(String pointer) {
    return switch (pointer) {
      xxsPointer => ZorphyLens<TuiSpacing, Object?>(
        path: xxsPointer,
        get: (root) => root.xxs,
        set: (root, value) => root.copyWith(xxs: value as int),
      ),
      xsPointer => ZorphyLens<TuiSpacing, Object?>(
        path: xsPointer,
        get: (root) => root.xs,
        set: (root, value) => root.copyWith(xs: value as int),
      ),
      smPointer => ZorphyLens<TuiSpacing, Object?>(
        path: smPointer,
        get: (root) => root.sm,
        set: (root, value) => root.copyWith(sm: value as int),
      ),
      mdPointer => ZorphyLens<TuiSpacing, Object?>(
        path: mdPointer,
        get: (root) => root.md,
        set: (root, value) => root.copyWith(md: value as int),
      ),
      lgPointer => ZorphyLens<TuiSpacing, Object?>(
        path: lgPointer,
        get: (root) => root.lg,
        set: (root, value) => root.copyWith(lg: value as int),
      ),
      xlPointer => ZorphyLens<TuiSpacing, Object?>(
        path: xlPointer,
        get: (root) => root.xl,
        set: (root, value) => root.copyWith(xl: value as int),
      ),
      _ => null,
    };
  }
}

abstract interface class TuiSpacingCopyWith {
  TuiSpacing call({int? xxs, int? xs, int? sm, int? md, int? lg, int? xl});
}

final class _TuiSpacingCopyWith implements TuiSpacingCopyWith {
  const _TuiSpacingCopyWith(this._value);

  final TuiSpacing _value;

  @override
  TuiSpacing call({
    Object? xxs,
    Object? xs,
    Object? sm,
    Object? md,
    Object? lg,
    Object? xl,
  }) {
    _value;
    return TuiSpacing.fromTrusted(
      xxs: xxs == null ? _value.xxs : xxs as int,
      xs: xs == null ? _value.xs : xs as int,
      sm: sm == null ? _value.sm : sm as int,
      md: md == null ? _value.md : md as int,
      lg: lg == null ? _value.lg : lg as int,
      xl: xl == null ? _value.xl : xl as int,
    );
  }
}

class TuiSpacingMockData {
  TuiSpacingMockData._();

  static TuiSpacing single({int seed = 0, int depth = 0}) {
    return TuiSpacing.fromTrusted(
      xxs: seed % 97 + 155,
      xs: seed % 97 + 835,
      sm: seed % 97 + 674,
      md: seed % 97 + 479,
      lg: seed % 97 + 451,
      xl: seed % 97 + 828,
    );
  }

  static TuiSpacing? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<TuiSpacing> list({int count = 10}) {
    return List<TuiSpacing>.generate(count, (index) => single(seed: index));
  }
}

final class TuiStatusColors
    implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const TuiStatusColors({
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
  });

  const TuiStatusColors.fromTrusted({
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
  });

  final TuiColor success;

  final TuiColor warning;

  final TuiColor error;

  final TuiColor info;

  static const TuiStatusColorsLenses lenses = TuiStatusColorsLenses();

  static const ZorphyValueDescriptor<TuiStatusColors> descriptor =
      _TuiStatusColorsDescriptor._();

  static const String successPointer = '/success';

  static const String warningPointer = '/warning';

  static const String errorPointer = '/error';

  static const String infoPointer = '/info';

  TuiStatusColorsCopyWith get copyWith => _TuiStatusColorsCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TuiStatusColors &&
        this.success == other.success &&
        this.warning == other.warning &&
        this.error == other.error &&
        this.info == other.info;
  }

  @override
  int get hashCode => Object.hashAll([success, warning, error, info]);

  @override
  String toString() =>
      'TuiStatusColors(success: ${success}, warning: ${warning}, error: ${error}, info: ${info})';

  static ZorphyBoundaryResult<TuiStatusColors> fromWire(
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
      return BoundaryErr<TuiStatusColors>(
        targetType: 'TuiStatusColors',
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
        if (!<String>{'success', 'warning', 'error', 'info'}.contains(key)) {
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
    final Object? raw_success = rawMap['success'];
    TuiColor? _success;
    final map_success = _boundaryObject(
      raw_success,
      successPointer,
      violations,
    );
    if (map_success != null) {
      TuiColor.fromWire(
        map_success,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _success = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, successPointer),
        ),
      );
    }
    final Object? raw_warning = rawMap['warning'];
    TuiColor? _warning;
    final map_warning = _boundaryObject(
      raw_warning,
      warningPointer,
      violations,
    );
    if (map_warning != null) {
      TuiColor.fromWire(
        map_warning,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _warning = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, warningPointer),
        ),
      );
    }
    final Object? raw_error = rawMap['error'];
    TuiColor? _error;
    final map_error = _boundaryObject(raw_error, errorPointer, violations);
    if (map_error != null) {
      TuiColor.fromWire(
        map_error,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _error = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, errorPointer)),
      );
    }
    final Object? raw_info = rawMap['info'];
    TuiColor? _info;
    final map_info = _boundaryObject(raw_info, infoPointer, violations);
    if (map_info != null) {
      TuiColor.fromWire(
        map_info,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _info = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, infoPointer)),
      );
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<TuiStatusColors>(
        targetType: 'TuiStatusColors',
        violations: violations,
      );
    }
    return BoundaryOk<TuiStatusColors>(
      TuiStatusColors.fromTrusted(
        success: _success!,
        warning: _warning!,
        error: _error!,
        info: _info!,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding TuiStatusColors',
      );
    }
    final map = <String, Object?>{};
    map['success'] = this.success.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['warning'] = this.warning.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['error'] = this.error.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['info'] = this.info.toWire(depth: depth + 1, maxDepth: maxDepth);
    return map;
  }

  static ZorphyBoundaryResult<TuiStatusColors> fromJson(
    Map<String, dynamic> json,
  ) {
    return TuiStatusColors.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [TuiStatusColors].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<TuiStatusColors, Object?>? resolvePath(String pointer) {
    final separator = pointer.indexOf('/', 1);
    if (separator > 0) {
      final remainder = pointer.substring(separator);
      if (pointer.startsWith('/success/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiStatusColors, TuiColor>(
          path: successPointer,
          get: (root) => root.success,
          set: (root, value) => root.copyWith(success: value),
        ).then(nested);
      }
      if (pointer.startsWith('/warning/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiStatusColors, TuiColor>(
          path: warningPointer,
          get: (root) => root.warning,
          set: (root, value) => root.copyWith(warning: value),
        ).then(nested);
      }
      if (pointer.startsWith('/error/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiStatusColors, TuiColor>(
          path: errorPointer,
          get: (root) => root.error,
          set: (root, value) => root.copyWith(error: value),
        ).then(nested);
      }
      if (pointer.startsWith('/info/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<TuiStatusColors, TuiColor>(
          path: infoPointer,
          get: (root) => root.info,
          set: (root, value) => root.copyWith(info: value),
        ).then(nested);
      }
    }
    return switch (pointer) {
      successPointer => ZorphyLens<TuiStatusColors, Object?>(
        path: successPointer,
        get: (root) => root.success,
        set: (root, value) => root.copyWith(success: value as TuiColor),
      ),
      warningPointer => ZorphyLens<TuiStatusColors, Object?>(
        path: warningPointer,
        get: (root) => root.warning,
        set: (root, value) => root.copyWith(warning: value as TuiColor),
      ),
      errorPointer => ZorphyLens<TuiStatusColors, Object?>(
        path: errorPointer,
        get: (root) => root.error,
        set: (root, value) => root.copyWith(error: value as TuiColor),
      ),
      infoPointer => ZorphyLens<TuiStatusColors, Object?>(
        path: infoPointer,
        get: (root) => root.info,
        set: (root, value) => root.copyWith(info: value as TuiColor),
      ),
      _ => null,
    };
  }
}

abstract interface class TuiStatusColorsCopyWith {
  TuiStatusColors call({
    TuiColor? success,
    TuiColor? warning,
    TuiColor? error,
    TuiColor? info,
  });
}

final class _TuiStatusColorsCopyWith implements TuiStatusColorsCopyWith {
  const _TuiStatusColorsCopyWith(this._value);

  final TuiStatusColors _value;

  @override
  TuiStatusColors call({
    Object? success,
    Object? warning,
    Object? error,
    Object? info,
  }) {
    _value;
    return TuiStatusColors.fromTrusted(
      success: success == null ? _value.success : success as TuiColor,
      warning: warning == null ? _value.warning : warning as TuiColor,
      error: error == null ? _value.error : error as TuiColor,
      info: info == null ? _value.info : info as TuiColor,
    );
  }
}

class TuiStatusColorsMockData {
  TuiStatusColorsMockData._();

  static TuiStatusColors single({int seed = 0, int depth = 0}) {
    if (depth > 8) {
      throw UnsupportedError(
        'TuiStatusColorsMockData cannot seed a cyclic contract graph: the nested chain is deeper than 8 levels',
      );
    }
    return TuiStatusColors.fromTrusted(
      success: TuiColorMockData.single(seed: seed, depth: depth + 1),
      warning: TuiColorMockData.single(seed: seed, depth: depth + 1),
      error: TuiColorMockData.single(seed: seed, depth: depth + 1),
      info: TuiColorMockData.single(seed: seed, depth: depth + 1),
    );
  }

  static TuiStatusColors? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<TuiStatusColors> list({int count = 10}) {
    return List<TuiStatusColors>.generate(
      count,
      (index) => single(seed: index),
    );
  }
}

final class ZuraffaTuiTheme
    implements ZorphyValueBase, ZorphyBoundedWireEncodable {
  /// Mirrors the spec constructor, so a caller can build this value
  /// where a constant is required — an annotation, a `const` default.
  ///
  /// The parameters are FIELD FORMALS: no collection field is copied, so
  /// a mutable collection handed here becomes this value's contents.
  /// Pass an immutable collection, or use [fromTrusted], which snapshots
  /// every collection it is handed.
  const ZuraffaTuiTheme({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.background,
    required this.emphasis,
    required this.spacing,
    required this.status,
  });

  const ZuraffaTuiTheme.fromTrusted({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.background,
    required this.emphasis,
    required this.spacing,
    required this.status,
  });

  final TuiColor primary;

  final TuiColor secondary;

  final TuiColor accent;

  final TuiColor background;

  final TuiEmphasis emphasis;

  final TuiSpacing spacing;

  final TuiStatusColors status;

  static const ZuraffaTuiThemeLenses lenses = ZuraffaTuiThemeLenses();

  static const ZorphyValueDescriptor<ZuraffaTuiTheme> descriptor =
      _ZuraffaTuiThemeDescriptor._();

  static const String primaryPointer = '/primary';

  static const String secondaryPointer = '/secondary';

  static const String accentPointer = '/accent';

  static const String backgroundPointer = '/background';

  static const String emphasisPointer = '/emphasis';

  static const String spacingPointer = '/spacing';

  static const String statusPointer = '/status';

  ZuraffaTuiThemeCopyWith get copyWith => _ZuraffaTuiThemeCopyWith(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ZuraffaTuiTheme &&
        this.primary == other.primary &&
        this.secondary == other.secondary &&
        this.accent == other.accent &&
        this.background == other.background &&
        this.emphasis == other.emphasis &&
        this.spacing == other.spacing &&
        this.status == other.status;
  }

  @override
  int get hashCode => Object.hashAll([
    primary,
    secondary,
    accent,
    background,
    emphasis,
    spacing,
    status,
  ]);

  @override
  String toString() =>
      'ZuraffaTuiTheme(primary: ${primary}, secondary: ${secondary}, accent: ${accent}, background: ${background}, emphasis: ${emphasis}, spacing: ${spacing}, status: ${status})';

  static ZorphyBoundaryResult<ZuraffaTuiTheme> fromWire(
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
      return BoundaryErr<ZuraffaTuiTheme>(
        targetType: 'ZuraffaTuiTheme',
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
        if (!<String>{
          'primary',
          'secondary',
          'accent',
          'background',
          'emphasis',
          'spacing',
          'status',
        }.contains(key)) {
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
    final Object? raw_primary = rawMap['primary'];
    TuiColor? _primary;
    final map_primary = _boundaryObject(
      raw_primary,
      primaryPointer,
      violations,
    );
    if (map_primary != null) {
      TuiColor.fromWire(
        map_primary,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _primary = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, primaryPointer),
        ),
      );
    }
    final Object? raw_secondary = rawMap['secondary'];
    TuiColor? _secondary;
    final map_secondary = _boundaryObject(
      raw_secondary,
      secondaryPointer,
      violations,
    );
    if (map_secondary != null) {
      TuiColor.fromWire(
        map_secondary,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _secondary = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, secondaryPointer),
        ),
      );
    }
    final Object? raw_accent = rawMap['accent'];
    TuiColor? _accent;
    final map_accent = _boundaryObject(raw_accent, accentPointer, violations);
    if (map_accent != null) {
      TuiColor.fromWire(
        map_accent,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _accent = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, accentPointer)),
      );
    }
    final Object? raw_background = rawMap['background'];
    TuiColor? _background;
    final map_background = _boundaryObject(
      raw_background,
      backgroundPointer,
      violations,
    );
    if (map_background != null) {
      TuiColor.fromWire(
        map_background,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _background = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, backgroundPointer),
        ),
      );
    }
    final Object? raw_emphasis = rawMap['emphasis'];
    TuiEmphasis? _emphasis;
    final map_emphasis = _boundaryObject(
      raw_emphasis,
      emphasisPointer,
      violations,
    );
    if (map_emphasis != null) {
      TuiEmphasis.fromWire(
        map_emphasis,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _emphasis = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, emphasisPointer),
        ),
      );
    }
    final Object? raw_spacing = rawMap['spacing'];
    TuiSpacing? _spacing;
    final map_spacing = _boundaryObject(
      raw_spacing,
      spacingPointer,
      violations,
    );
    if (map_spacing != null) {
      TuiSpacing.fromWire(
        map_spacing,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _spacing = value;
        },
        (error) => violations.addAll(
          _boundaryPrefix(error.violations, spacingPointer),
        ),
      );
    }
    final Object? raw_status = rawMap['status'];
    TuiStatusColors? _status;
    final map_status = _boundaryObject(raw_status, statusPointer, violations);
    if (map_status != null) {
      TuiStatusColors.fromWire(
        map_status,
        mode: mode,
        depth: depth + 1,
        maxDepth: maxDepth,
      ).fold(
        (value) {
          _status = value;
        },
        (error) =>
            violations.addAll(_boundaryPrefix(error.violations, statusPointer)),
      );
    }
    if (violations.isNotEmpty) {
      return BoundaryErr<ZuraffaTuiTheme>(
        targetType: 'ZuraffaTuiTheme',
        violations: violations,
      );
    }
    return BoundaryOk<ZuraffaTuiTheme>(
      ZuraffaTuiTheme.fromTrusted(
        primary: _primary!,
        secondary: _secondary!,
        accent: _accent!,
        background: _background!,
        emphasis: _emphasis!,
        spacing: _spacing!,
        status: _status!,
      ),
    );
  }

  Map<String, Object?> toWire({int depth = 0, int maxDepth = 64}) {
    if (depth > maxDepth) {
      throw StateError(
        'max_depth_exceeded: depth $depth > maxDepth $maxDepth while encoding ZuraffaTuiTheme',
      );
    }
    final map = <String, Object?>{};
    map['primary'] = this.primary.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['secondary'] = this.secondary.toWire(
      depth: depth + 1,
      maxDepth: maxDepth,
    );
    map['accent'] = this.accent.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['background'] = this.background.toWire(
      depth: depth + 1,
      maxDepth: maxDepth,
    );
    map['emphasis'] = this.emphasis.toWire(
      depth: depth + 1,
      maxDepth: maxDepth,
    );
    map['spacing'] = this.spacing.toWire(depth: depth + 1, maxDepth: maxDepth);
    map['status'] = this.status.toWire(depth: depth + 1, maxDepth: maxDepth);
    return map;
  }

  static ZorphyBoundaryResult<ZuraffaTuiTheme> fromJson(
    Map<String, dynamic> json,
  ) {
    return ZuraffaTuiTheme.fromWire(json);
  }

  Map<String, dynamic> toJson() {
    return toWire();
  }

  /// Resolves a JSON Pointer into a [ZorphyLens] over [ZuraffaTuiTheme].
  ///
  /// One switch step per segment, so a pointer costs O(depth)
  /// — no regex, no mirrors, no reflective lookup.
  ///
  /// A pointer this node does not carry answers `null`.
  static ZorphyLens<ZuraffaTuiTheme, Object?>? resolvePath(String pointer) {
    final separator = pointer.indexOf('/', 1);
    if (separator > 0) {
      final remainder = pointer.substring(separator);
      if (pointer.startsWith('/primary/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<ZuraffaTuiTheme, TuiColor>(
          path: primaryPointer,
          get: (root) => root.primary,
          set: (root, value) => root.copyWith(primary: value),
        ).then(nested);
      }
      if (pointer.startsWith('/secondary/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<ZuraffaTuiTheme, TuiColor>(
          path: secondaryPointer,
          get: (root) => root.secondary,
          set: (root, value) => root.copyWith(secondary: value),
        ).then(nested);
      }
      if (pointer.startsWith('/accent/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<ZuraffaTuiTheme, TuiColor>(
          path: accentPointer,
          get: (root) => root.accent,
          set: (root, value) => root.copyWith(accent: value),
        ).then(nested);
      }
      if (pointer.startsWith('/background/')) {
        final nested = TuiColor.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<ZuraffaTuiTheme, TuiColor>(
          path: backgroundPointer,
          get: (root) => root.background,
          set: (root, value) => root.copyWith(background: value),
        ).then(nested);
      }
      if (pointer.startsWith('/emphasis/')) {
        final nested = TuiEmphasis.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<ZuraffaTuiTheme, TuiEmphasis>(
          path: emphasisPointer,
          get: (root) => root.emphasis,
          set: (root, value) => root.copyWith(emphasis: value),
        ).then(nested);
      }
      if (pointer.startsWith('/spacing/')) {
        final nested = TuiSpacing.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<ZuraffaTuiTheme, TuiSpacing>(
          path: spacingPointer,
          get: (root) => root.spacing,
          set: (root, value) => root.copyWith(spacing: value),
        ).then(nested);
      }
      if (pointer.startsWith('/status/')) {
        final nested = TuiStatusColors.resolvePath(remainder);
        if (nested == null) return null;
        return ZorphyLens<ZuraffaTuiTheme, TuiStatusColors>(
          path: statusPointer,
          get: (root) => root.status,
          set: (root, value) => root.copyWith(status: value),
        ).then(nested);
      }
    }
    return switch (pointer) {
      primaryPointer => ZorphyLens<ZuraffaTuiTheme, Object?>(
        path: primaryPointer,
        get: (root) => root.primary,
        set: (root, value) => root.copyWith(primary: value as TuiColor),
      ),
      secondaryPointer => ZorphyLens<ZuraffaTuiTheme, Object?>(
        path: secondaryPointer,
        get: (root) => root.secondary,
        set: (root, value) => root.copyWith(secondary: value as TuiColor),
      ),
      accentPointer => ZorphyLens<ZuraffaTuiTheme, Object?>(
        path: accentPointer,
        get: (root) => root.accent,
        set: (root, value) => root.copyWith(accent: value as TuiColor),
      ),
      backgroundPointer => ZorphyLens<ZuraffaTuiTheme, Object?>(
        path: backgroundPointer,
        get: (root) => root.background,
        set: (root, value) => root.copyWith(background: value as TuiColor),
      ),
      emphasisPointer => ZorphyLens<ZuraffaTuiTheme, Object?>(
        path: emphasisPointer,
        get: (root) => root.emphasis,
        set: (root, value) => root.copyWith(emphasis: value as TuiEmphasis),
      ),
      spacingPointer => ZorphyLens<ZuraffaTuiTheme, Object?>(
        path: spacingPointer,
        get: (root) => root.spacing,
        set: (root, value) => root.copyWith(spacing: value as TuiSpacing),
      ),
      statusPointer => ZorphyLens<ZuraffaTuiTheme, Object?>(
        path: statusPointer,
        get: (root) => root.status,
        set: (root, value) => root.copyWith(status: value as TuiStatusColors),
      ),
      _ => null,
    };
  }
}

abstract interface class ZuraffaTuiThemeCopyWith {
  ZuraffaTuiTheme call({
    TuiColor? primary,
    TuiColor? secondary,
    TuiColor? accent,
    TuiColor? background,
    TuiEmphasis? emphasis,
    TuiSpacing? spacing,
    TuiStatusColors? status,
  });
}

final class _ZuraffaTuiThemeCopyWith implements ZuraffaTuiThemeCopyWith {
  const _ZuraffaTuiThemeCopyWith(this._value);

  final ZuraffaTuiTheme _value;

  @override
  ZuraffaTuiTheme call({
    Object? primary,
    Object? secondary,
    Object? accent,
    Object? background,
    Object? emphasis,
    Object? spacing,
    Object? status,
  }) {
    _value;
    return ZuraffaTuiTheme.fromTrusted(
      primary: primary == null ? _value.primary : primary as TuiColor,
      secondary: secondary == null ? _value.secondary : secondary as TuiColor,
      accent: accent == null ? _value.accent : accent as TuiColor,
      background: background == null
          ? _value.background
          : background as TuiColor,
      emphasis: emphasis == null ? _value.emphasis : emphasis as TuiEmphasis,
      spacing: spacing == null ? _value.spacing : spacing as TuiSpacing,
      status: status == null ? _value.status : status as TuiStatusColors,
    );
  }
}

class ZuraffaTuiThemeMockData {
  ZuraffaTuiThemeMockData._();

  static ZuraffaTuiTheme single({int seed = 0, int depth = 0}) {
    if (depth > 8) {
      throw UnsupportedError(
        'ZuraffaTuiThemeMockData cannot seed a cyclic contract graph: the nested chain is deeper than 8 levels',
      );
    }
    return ZuraffaTuiTheme.fromTrusted(
      primary: TuiColorMockData.single(seed: seed, depth: depth + 1),
      secondary: TuiColorMockData.single(seed: seed, depth: depth + 1),
      accent: TuiColorMockData.single(seed: seed, depth: depth + 1),
      background: TuiColorMockData.single(seed: seed, depth: depth + 1),
      emphasis: TuiEmphasisMockData.single(seed: seed, depth: depth + 1),
      spacing: TuiSpacingMockData.single(seed: seed, depth: depth + 1),
      status: TuiStatusColorsMockData.single(seed: seed, depth: depth + 1),
    );
  }

  static ZuraffaTuiTheme? maybeSingle({int seed = 0, int depth = 0}) {
    try {
      return single(seed: seed, depth: depth);
    } on UnsupportedError {
      return null;
    }
  }

  static List<ZuraffaTuiTheme> list({int count = 10}) {
    return List<ZuraffaTuiTheme>.generate(
      count,
      (index) => single(seed: index),
    );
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

/// Typed lenses over [TuiColor] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `TuiColor.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class TuiColorLenses {
  const TuiColorLenses();

  ZorphyLens<TuiColor, String> get fg => const ZorphyLens<TuiColor, String>(
    path: TuiColor.fgPointer,
    get: _getFg,
    set: _setFg,
  );

  static String _getFg(TuiColor root) => root.fg;

  static TuiColor _setFg(TuiColor root, String value) =>
      root.copyWith(fg: value);

  ZorphyLens<TuiColor, String> get bg => const ZorphyLens<TuiColor, String>(
    path: TuiColor.bgPointer,
    get: _getBg,
    set: _setBg,
  );

  static String _getBg(TuiColor root) => root.bg;

  static TuiColor _setBg(TuiColor root, String value) =>
      root.copyWith(bg: value);

  ZorphyLens<TuiColor, bool> get bold => const ZorphyLens<TuiColor, bool>(
    path: TuiColor.boldPointer,
    get: _getBold,
    set: _setBold,
  );

  static bool _getBold(TuiColor root) => root.bold;

  static TuiColor _setBold(TuiColor root, bool value) =>
      root.copyWith(bold: value);

  ZorphyLens<TuiColor, bool> get italic => const ZorphyLens<TuiColor, bool>(
    path: TuiColor.italicPointer,
    get: _getItalic,
    set: _setItalic,
  );

  static bool _getItalic(TuiColor root) => root.italic;

  static TuiColor _setItalic(TuiColor root, bool value) =>
      root.copyWith(italic: value);

  ZorphyLens<TuiColor, bool> get dim => const ZorphyLens<TuiColor, bool>(
    path: TuiColor.dimPointer,
    get: _getDim,
    set: _setDim,
  );

  static bool _getDim(TuiColor root) => root.dim;

  static TuiColor _setDim(TuiColor root, bool value) =>
      root.copyWith(dim: value);

  ZorphyLens<TuiColor, bool> get reverse => const ZorphyLens<TuiColor, bool>(
    path: TuiColor.reversePointer,
    get: _getReverse,
    set: _setReverse,
  );

  static bool _getReverse(TuiColor root) => root.reverse;

  static TuiColor _setReverse(TuiColor root, bool value) =>
      root.copyWith(reverse: value);
}

/// Typed lenses over [TuiEmphasis] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `TuiEmphasis.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class TuiEmphasisLenses {
  const TuiEmphasisLenses();

  ZorphyLens<TuiEmphasis, TuiColor> get high =>
      const ZorphyLens<TuiEmphasis, TuiColor>(
        path: TuiEmphasis.highPointer,
        get: _getHigh,
        set: _setHigh,
      );

  static TuiColor _getHigh(TuiEmphasis root) => root.high;

  static TuiEmphasis _setHigh(TuiEmphasis root, TuiColor value) =>
      root.copyWith(high: value);

  ZorphyLens<TuiEmphasis, TuiColor> get medium =>
      const ZorphyLens<TuiEmphasis, TuiColor>(
        path: TuiEmphasis.mediumPointer,
        get: _getMedium,
        set: _setMedium,
      );

  static TuiColor _getMedium(TuiEmphasis root) => root.medium;

  static TuiEmphasis _setMedium(TuiEmphasis root, TuiColor value) =>
      root.copyWith(medium: value);

  ZorphyLens<TuiEmphasis, TuiColor> get low =>
      const ZorphyLens<TuiEmphasis, TuiColor>(
        path: TuiEmphasis.lowPointer,
        get: _getLow,
        set: _setLow,
      );

  static TuiColor _getLow(TuiEmphasis root) => root.low;

  static TuiEmphasis _setLow(TuiEmphasis root, TuiColor value) =>
      root.copyWith(low: value);

  ZorphyLens<TuiEmphasis, TuiColor> get muted =>
      const ZorphyLens<TuiEmphasis, TuiColor>(
        path: TuiEmphasis.mutedPointer,
        get: _getMuted,
        set: _setMuted,
      );

  static TuiColor _getMuted(TuiEmphasis root) => root.muted;

  static TuiEmphasis _setMuted(TuiEmphasis root, TuiColor value) =>
      root.copyWith(muted: value);
}

/// Typed lenses over [TuiSpacing] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `TuiSpacing.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class TuiSpacingLenses {
  const TuiSpacingLenses();

  ZorphyLens<TuiSpacing, int> get xxs => const ZorphyLens<TuiSpacing, int>(
    path: TuiSpacing.xxsPointer,
    get: _getXxs,
    set: _setXxs,
  );

  static int _getXxs(TuiSpacing root) => root.xxs;

  static TuiSpacing _setXxs(TuiSpacing root, int value) =>
      root.copyWith(xxs: value);

  ZorphyLens<TuiSpacing, int> get xs => const ZorphyLens<TuiSpacing, int>(
    path: TuiSpacing.xsPointer,
    get: _getXs,
    set: _setXs,
  );

  static int _getXs(TuiSpacing root) => root.xs;

  static TuiSpacing _setXs(TuiSpacing root, int value) =>
      root.copyWith(xs: value);

  ZorphyLens<TuiSpacing, int> get sm => const ZorphyLens<TuiSpacing, int>(
    path: TuiSpacing.smPointer,
    get: _getSm,
    set: _setSm,
  );

  static int _getSm(TuiSpacing root) => root.sm;

  static TuiSpacing _setSm(TuiSpacing root, int value) =>
      root.copyWith(sm: value);

  ZorphyLens<TuiSpacing, int> get md => const ZorphyLens<TuiSpacing, int>(
    path: TuiSpacing.mdPointer,
    get: _getMd,
    set: _setMd,
  );

  static int _getMd(TuiSpacing root) => root.md;

  static TuiSpacing _setMd(TuiSpacing root, int value) =>
      root.copyWith(md: value);

  ZorphyLens<TuiSpacing, int> get lg => const ZorphyLens<TuiSpacing, int>(
    path: TuiSpacing.lgPointer,
    get: _getLg,
    set: _setLg,
  );

  static int _getLg(TuiSpacing root) => root.lg;

  static TuiSpacing _setLg(TuiSpacing root, int value) =>
      root.copyWith(lg: value);

  ZorphyLens<TuiSpacing, int> get xl => const ZorphyLens<TuiSpacing, int>(
    path: TuiSpacing.xlPointer,
    get: _getXl,
    set: _setXl,
  );

  static int _getXl(TuiSpacing root) => root.xl;

  static TuiSpacing _setXl(TuiSpacing root, int value) =>
      root.copyWith(xl: value);
}

/// Typed lenses over [TuiStatusColors] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `TuiStatusColors.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class TuiStatusColorsLenses {
  const TuiStatusColorsLenses();

  ZorphyLens<TuiStatusColors, TuiColor> get success =>
      const ZorphyLens<TuiStatusColors, TuiColor>(
        path: TuiStatusColors.successPointer,
        get: _getSuccess,
        set: _setSuccess,
      );

  static TuiColor _getSuccess(TuiStatusColors root) => root.success;

  static TuiStatusColors _setSuccess(TuiStatusColors root, TuiColor value) =>
      root.copyWith(success: value);

  ZorphyLens<TuiStatusColors, TuiColor> get warning =>
      const ZorphyLens<TuiStatusColors, TuiColor>(
        path: TuiStatusColors.warningPointer,
        get: _getWarning,
        set: _setWarning,
      );

  static TuiColor _getWarning(TuiStatusColors root) => root.warning;

  static TuiStatusColors _setWarning(TuiStatusColors root, TuiColor value) =>
      root.copyWith(warning: value);

  ZorphyLens<TuiStatusColors, TuiColor> get error =>
      const ZorphyLens<TuiStatusColors, TuiColor>(
        path: TuiStatusColors.errorPointer,
        get: _getError,
        set: _setError,
      );

  static TuiColor _getError(TuiStatusColors root) => root.error;

  static TuiStatusColors _setError(TuiStatusColors root, TuiColor value) =>
      root.copyWith(error: value);

  ZorphyLens<TuiStatusColors, TuiColor> get info =>
      const ZorphyLens<TuiStatusColors, TuiColor>(
        path: TuiStatusColors.infoPointer,
        get: _getInfo,
        set: _setInfo,
      );

  static TuiColor _getInfo(TuiStatusColors root) => root.info;

  static TuiStatusColors _setInfo(TuiStatusColors root, TuiColor value) =>
      root.copyWith(info: value);
}

/// Typed lenses over [ZuraffaTuiTheme] — one per writable field.
///
/// Compose with `then` to reach a nested value:
/// `ZuraffaTuiTheme.lenses.<field>.then(<Nested>.lenses.<leaf>)`.
final class ZuraffaTuiThemeLenses {
  const ZuraffaTuiThemeLenses();

  ZorphyLens<ZuraffaTuiTheme, TuiColor> get primary =>
      const ZorphyLens<ZuraffaTuiTheme, TuiColor>(
        path: ZuraffaTuiTheme.primaryPointer,
        get: _getPrimary,
        set: _setPrimary,
      );

  static TuiColor _getPrimary(ZuraffaTuiTheme root) => root.primary;

  static ZuraffaTuiTheme _setPrimary(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(primary: value);

  ZorphyLens<ZuraffaTuiTheme, TuiColor> get secondary =>
      const ZorphyLens<ZuraffaTuiTheme, TuiColor>(
        path: ZuraffaTuiTheme.secondaryPointer,
        get: _getSecondary,
        set: _setSecondary,
      );

  static TuiColor _getSecondary(ZuraffaTuiTheme root) => root.secondary;

  static ZuraffaTuiTheme _setSecondary(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(secondary: value);

  ZorphyLens<ZuraffaTuiTheme, TuiColor> get accent =>
      const ZorphyLens<ZuraffaTuiTheme, TuiColor>(
        path: ZuraffaTuiTheme.accentPointer,
        get: _getAccent,
        set: _setAccent,
      );

  static TuiColor _getAccent(ZuraffaTuiTheme root) => root.accent;

  static ZuraffaTuiTheme _setAccent(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(accent: value);

  ZorphyLens<ZuraffaTuiTheme, TuiColor> get background =>
      const ZorphyLens<ZuraffaTuiTheme, TuiColor>(
        path: ZuraffaTuiTheme.backgroundPointer,
        get: _getBackground,
        set: _setBackground,
      );

  static TuiColor _getBackground(ZuraffaTuiTheme root) => root.background;

  static ZuraffaTuiTheme _setBackground(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(background: value);

  ZorphyLens<ZuraffaTuiTheme, TuiEmphasis> get emphasis =>
      const ZorphyLens<ZuraffaTuiTheme, TuiEmphasis>(
        path: ZuraffaTuiTheme.emphasisPointer,
        get: _getEmphasis,
        set: _setEmphasis,
      );

  static TuiEmphasis _getEmphasis(ZuraffaTuiTheme root) => root.emphasis;

  static ZuraffaTuiTheme _setEmphasis(
    ZuraffaTuiTheme root,
    TuiEmphasis value,
  ) => root.copyWith(emphasis: value);

  ZorphyLens<ZuraffaTuiTheme, TuiSpacing> get spacing =>
      const ZorphyLens<ZuraffaTuiTheme, TuiSpacing>(
        path: ZuraffaTuiTheme.spacingPointer,
        get: _getSpacing,
        set: _setSpacing,
      );

  static TuiSpacing _getSpacing(ZuraffaTuiTheme root) => root.spacing;

  static ZuraffaTuiTheme _setSpacing(ZuraffaTuiTheme root, TuiSpacing value) =>
      root.copyWith(spacing: value);

  ZorphyLens<ZuraffaTuiTheme, TuiStatusColors> get status =>
      const ZorphyLens<ZuraffaTuiTheme, TuiStatusColors>(
        path: ZuraffaTuiTheme.statusPointer,
        get: _getStatus,
        set: _setStatus,
      );

  static TuiStatusColors _getStatus(ZuraffaTuiTheme root) => root.status;

  static ZuraffaTuiTheme _setStatus(
    ZuraffaTuiTheme root,
    TuiStatusColors value,
  ) => root.copyWith(status: value);
}

/// Typed field descriptors over [TuiColor] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `TuiColorFields.all`.
abstract final class TuiColorFields {
  static const ZorphyField<TuiColor, String> fg = ZorphyField<TuiColor, String>(
    name: 'fg',
    jsonKey: 'fg',
    pointer: TuiColor.fgPointer,
    get: _getFg,
    set: _setFg,
  );

  static const ZorphyField<TuiColor, String> bg = ZorphyField<TuiColor, String>(
    name: 'bg',
    jsonKey: 'bg',
    pointer: TuiColor.bgPointer,
    get: _getBg,
    set: _setBg,
  );

  static const ZorphyField<TuiColor, bool> bold = ZorphyField<TuiColor, bool>(
    name: 'bold',
    jsonKey: 'bold',
    pointer: TuiColor.boldPointer,
    get: _getBold,
    set: _setBold,
  );

  static const ZorphyField<TuiColor, bool> italic = ZorphyField<TuiColor, bool>(
    name: 'italic',
    jsonKey: 'italic',
    pointer: TuiColor.italicPointer,
    get: _getItalic,
    set: _setItalic,
  );

  static const ZorphyField<TuiColor, bool> dim = ZorphyField<TuiColor, bool>(
    name: 'dim',
    jsonKey: 'dim',
    pointer: TuiColor.dimPointer,
    get: _getDim,
    set: _setDim,
  );

  static const ZorphyField<TuiColor, bool> reverse =
      ZorphyField<TuiColor, bool>(
        name: 'reverse',
        jsonKey: 'reverse',
        pointer: TuiColor.reversePointer,
        get: _getReverse,
        set: _setReverse,
      );

  static final List<ZorphyField<TuiColor, Object?>> all = List.unmodifiable([
    fg.asObject,
    bg.asObject,
    bold.asObject,
    italic.asObject,
    dim.asObject,
    reverse.asObject,
  ]);

  static String _getFg(TuiColor root) => root.fg;

  static TuiColor _setFg(TuiColor root, String value) =>
      root.copyWith(fg: value);

  static String _getBg(TuiColor root) => root.bg;

  static TuiColor _setBg(TuiColor root, String value) =>
      root.copyWith(bg: value);

  static bool _getBold(TuiColor root) => root.bold;

  static TuiColor _setBold(TuiColor root, bool value) =>
      root.copyWith(bold: value);

  static bool _getItalic(TuiColor root) => root.italic;

  static TuiColor _setItalic(TuiColor root, bool value) =>
      root.copyWith(italic: value);

  static bool _getDim(TuiColor root) => root.dim;

  static TuiColor _setDim(TuiColor root, bool value) =>
      root.copyWith(dim: value);

  static bool _getReverse(TuiColor root) => root.reverse;

  static TuiColor _setReverse(TuiColor root, bool value) =>
      root.copyWith(reverse: value);
}

/// Typed field descriptors over [TuiEmphasis] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `TuiEmphasisFields.all`.
abstract final class TuiEmphasisFields {
  static const ZorphyField<TuiEmphasis, TuiColor> high =
      ZorphyField<TuiEmphasis, TuiColor>(
        name: 'high',
        jsonKey: 'high',
        pointer: TuiEmphasis.highPointer,
        get: _getHigh,
        set: _setHigh,
      );

  static const ZorphyField<TuiEmphasis, TuiColor> medium =
      ZorphyField<TuiEmphasis, TuiColor>(
        name: 'medium',
        jsonKey: 'medium',
        pointer: TuiEmphasis.mediumPointer,
        get: _getMedium,
        set: _setMedium,
      );

  static const ZorphyField<TuiEmphasis, TuiColor> low =
      ZorphyField<TuiEmphasis, TuiColor>(
        name: 'low',
        jsonKey: 'low',
        pointer: TuiEmphasis.lowPointer,
        get: _getLow,
        set: _setLow,
      );

  static const ZorphyField<TuiEmphasis, TuiColor> muted =
      ZorphyField<TuiEmphasis, TuiColor>(
        name: 'muted',
        jsonKey: 'muted',
        pointer: TuiEmphasis.mutedPointer,
        get: _getMuted,
        set: _setMuted,
      );

  static final List<ZorphyField<TuiEmphasis, Object?>> all = List.unmodifiable([
    high.asObject,
    medium.asObject,
    low.asObject,
    muted.asObject,
  ]);

  static TuiColor _getHigh(TuiEmphasis root) => root.high;

  static TuiEmphasis _setHigh(TuiEmphasis root, TuiColor value) =>
      root.copyWith(high: value);

  static TuiColor _getMedium(TuiEmphasis root) => root.medium;

  static TuiEmphasis _setMedium(TuiEmphasis root, TuiColor value) =>
      root.copyWith(medium: value);

  static TuiColor _getLow(TuiEmphasis root) => root.low;

  static TuiEmphasis _setLow(TuiEmphasis root, TuiColor value) =>
      root.copyWith(low: value);

  static TuiColor _getMuted(TuiEmphasis root) => root.muted;

  static TuiEmphasis _setMuted(TuiEmphasis root, TuiColor value) =>
      root.copyWith(muted: value);
}

/// Typed field descriptors over [TuiSpacing] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `TuiSpacingFields.all`.
abstract final class TuiSpacingFields {
  static const ZorphyField<TuiSpacing, int> xxs = ZorphyField<TuiSpacing, int>(
    name: 'xxs',
    jsonKey: 'xxs',
    pointer: TuiSpacing.xxsPointer,
    get: _getXxs,
    set: _setXxs,
  );

  static const ZorphyField<TuiSpacing, int> xs = ZorphyField<TuiSpacing, int>(
    name: 'xs',
    jsonKey: 'xs',
    pointer: TuiSpacing.xsPointer,
    get: _getXs,
    set: _setXs,
  );

  static const ZorphyField<TuiSpacing, int> sm = ZorphyField<TuiSpacing, int>(
    name: 'sm',
    jsonKey: 'sm',
    pointer: TuiSpacing.smPointer,
    get: _getSm,
    set: _setSm,
  );

  static const ZorphyField<TuiSpacing, int> md = ZorphyField<TuiSpacing, int>(
    name: 'md',
    jsonKey: 'md',
    pointer: TuiSpacing.mdPointer,
    get: _getMd,
    set: _setMd,
  );

  static const ZorphyField<TuiSpacing, int> lg = ZorphyField<TuiSpacing, int>(
    name: 'lg',
    jsonKey: 'lg',
    pointer: TuiSpacing.lgPointer,
    get: _getLg,
    set: _setLg,
  );

  static const ZorphyField<TuiSpacing, int> xl = ZorphyField<TuiSpacing, int>(
    name: 'xl',
    jsonKey: 'xl',
    pointer: TuiSpacing.xlPointer,
    get: _getXl,
    set: _setXl,
  );

  static final List<ZorphyField<TuiSpacing, Object?>> all = List.unmodifiable([
    xxs.asObject,
    xs.asObject,
    sm.asObject,
    md.asObject,
    lg.asObject,
    xl.asObject,
  ]);

  static int _getXxs(TuiSpacing root) => root.xxs;

  static TuiSpacing _setXxs(TuiSpacing root, int value) =>
      root.copyWith(xxs: value);

  static int _getXs(TuiSpacing root) => root.xs;

  static TuiSpacing _setXs(TuiSpacing root, int value) =>
      root.copyWith(xs: value);

  static int _getSm(TuiSpacing root) => root.sm;

  static TuiSpacing _setSm(TuiSpacing root, int value) =>
      root.copyWith(sm: value);

  static int _getMd(TuiSpacing root) => root.md;

  static TuiSpacing _setMd(TuiSpacing root, int value) =>
      root.copyWith(md: value);

  static int _getLg(TuiSpacing root) => root.lg;

  static TuiSpacing _setLg(TuiSpacing root, int value) =>
      root.copyWith(lg: value);

  static int _getXl(TuiSpacing root) => root.xl;

  static TuiSpacing _setXl(TuiSpacing root, int value) =>
      root.copyWith(xl: value);
}

/// Typed field descriptors over [TuiStatusColors] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `TuiStatusColorsFields.all`.
abstract final class TuiStatusColorsFields {
  static const ZorphyField<TuiStatusColors, TuiColor> success =
      ZorphyField<TuiStatusColors, TuiColor>(
        name: 'success',
        jsonKey: 'success',
        pointer: TuiStatusColors.successPointer,
        get: _getSuccess,
        set: _setSuccess,
      );

  static const ZorphyField<TuiStatusColors, TuiColor> warning =
      ZorphyField<TuiStatusColors, TuiColor>(
        name: 'warning',
        jsonKey: 'warning',
        pointer: TuiStatusColors.warningPointer,
        get: _getWarning,
        set: _setWarning,
      );

  static const ZorphyField<TuiStatusColors, TuiColor> error =
      ZorphyField<TuiStatusColors, TuiColor>(
        name: 'error',
        jsonKey: 'error',
        pointer: TuiStatusColors.errorPointer,
        get: _getError,
        set: _setError,
      );

  static const ZorphyField<TuiStatusColors, TuiColor> info =
      ZorphyField<TuiStatusColors, TuiColor>(
        name: 'info',
        jsonKey: 'info',
        pointer: TuiStatusColors.infoPointer,
        get: _getInfo,
        set: _setInfo,
      );

  static final List<ZorphyField<TuiStatusColors, Object?>> all =
      List.unmodifiable([
        success.asObject,
        warning.asObject,
        error.asObject,
        info.asObject,
      ]);

  static TuiColor _getSuccess(TuiStatusColors root) => root.success;

  static TuiStatusColors _setSuccess(TuiStatusColors root, TuiColor value) =>
      root.copyWith(success: value);

  static TuiColor _getWarning(TuiStatusColors root) => root.warning;

  static TuiStatusColors _setWarning(TuiStatusColors root, TuiColor value) =>
      root.copyWith(warning: value);

  static TuiColor _getError(TuiStatusColors root) => root.error;

  static TuiStatusColors _setError(TuiStatusColors root, TuiColor value) =>
      root.copyWith(error: value);

  static TuiColor _getInfo(TuiStatusColors root) => root.info;

  static TuiStatusColors _setInfo(TuiStatusColors root, TuiColor value) =>
      root.copyWith(info: value);
}

/// Typed field descriptors over [ZuraffaTuiTheme] — one
/// `ZorphyField` per payload field, inherited fields
/// included (issue #247).
///
/// Query with the predicate methods, sort with `asc` /
/// `desc`, resolve wire pointers through
/// `ZuraffaTuiThemeFields.all`.
abstract final class ZuraffaTuiThemeFields {
  static const ZorphyField<ZuraffaTuiTheme, TuiColor> primary =
      ZorphyField<ZuraffaTuiTheme, TuiColor>(
        name: 'primary',
        jsonKey: 'primary',
        pointer: ZuraffaTuiTheme.primaryPointer,
        get: _getPrimary,
        set: _setPrimary,
      );

  static const ZorphyField<ZuraffaTuiTheme, TuiColor> secondary =
      ZorphyField<ZuraffaTuiTheme, TuiColor>(
        name: 'secondary',
        jsonKey: 'secondary',
        pointer: ZuraffaTuiTheme.secondaryPointer,
        get: _getSecondary,
        set: _setSecondary,
      );

  static const ZorphyField<ZuraffaTuiTheme, TuiColor> accent =
      ZorphyField<ZuraffaTuiTheme, TuiColor>(
        name: 'accent',
        jsonKey: 'accent',
        pointer: ZuraffaTuiTheme.accentPointer,
        get: _getAccent,
        set: _setAccent,
      );

  static const ZorphyField<ZuraffaTuiTheme, TuiColor> background =
      ZorphyField<ZuraffaTuiTheme, TuiColor>(
        name: 'background',
        jsonKey: 'background',
        pointer: ZuraffaTuiTheme.backgroundPointer,
        get: _getBackground,
        set: _setBackground,
      );

  static const ZorphyField<ZuraffaTuiTheme, TuiEmphasis> emphasis =
      ZorphyField<ZuraffaTuiTheme, TuiEmphasis>(
        name: 'emphasis',
        jsonKey: 'emphasis',
        pointer: ZuraffaTuiTheme.emphasisPointer,
        get: _getEmphasis,
        set: _setEmphasis,
      );

  static const ZorphyField<ZuraffaTuiTheme, TuiSpacing> spacing =
      ZorphyField<ZuraffaTuiTheme, TuiSpacing>(
        name: 'spacing',
        jsonKey: 'spacing',
        pointer: ZuraffaTuiTheme.spacingPointer,
        get: _getSpacing,
        set: _setSpacing,
      );

  static const ZorphyField<ZuraffaTuiTheme, TuiStatusColors> status =
      ZorphyField<ZuraffaTuiTheme, TuiStatusColors>(
        name: 'status',
        jsonKey: 'status',
        pointer: ZuraffaTuiTheme.statusPointer,
        get: _getStatus,
        set: _setStatus,
      );

  static final List<ZorphyField<ZuraffaTuiTheme, Object?>> all =
      List.unmodifiable([
        primary.asObject,
        secondary.asObject,
        accent.asObject,
        background.asObject,
        emphasis.asObject,
        spacing.asObject,
        status.asObject,
      ]);

  static TuiColor _getPrimary(ZuraffaTuiTheme root) => root.primary;

  static ZuraffaTuiTheme _setPrimary(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(primary: value);

  static TuiColor _getSecondary(ZuraffaTuiTheme root) => root.secondary;

  static ZuraffaTuiTheme _setSecondary(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(secondary: value);

  static TuiColor _getAccent(ZuraffaTuiTheme root) => root.accent;

  static ZuraffaTuiTheme _setAccent(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(accent: value);

  static TuiColor _getBackground(ZuraffaTuiTheme root) => root.background;

  static ZuraffaTuiTheme _setBackground(ZuraffaTuiTheme root, TuiColor value) =>
      root.copyWith(background: value);

  static TuiEmphasis _getEmphasis(ZuraffaTuiTheme root) => root.emphasis;

  static ZuraffaTuiTheme _setEmphasis(
    ZuraffaTuiTheme root,
    TuiEmphasis value,
  ) => root.copyWith(emphasis: value);

  static TuiSpacing _getSpacing(ZuraffaTuiTheme root) => root.spacing;

  static ZuraffaTuiTheme _setSpacing(ZuraffaTuiTheme root, TuiSpacing value) =>
      root.copyWith(spacing: value);

  static TuiStatusColors _getStatus(ZuraffaTuiTheme root) => root.status;

  static ZuraffaTuiTheme _setStatus(
    ZuraffaTuiTheme root,
    TuiStatusColors value,
  ) => root.copyWith(status: value);
}

/// The reflection-free value descriptor for [TuiColor] (arrrrny/zorphy#1167).
final class _TuiColorDescriptor implements ZorphyValueDescriptor<TuiColor> {
  const _TuiColorDescriptor._();

  String get typeName {
    return 'TuiColor';
  }

  List<Field<TuiColor, Object?>> get fields {
    return [
      Field<TuiColor, Object?>(
        'fg',
        (entity) => entity.fg,
        (entity, value) => entity.copyWith(fg: value as String),
      ),
      Field<TuiColor, Object?>(
        'bg',
        (entity) => entity.bg,
        (entity, value) => entity.copyWith(bg: value as String),
      ),
      Field<TuiColor, Object?>(
        'bold',
        (entity) => entity.bold,
        (entity, value) => entity.copyWith(bold: value as bool),
      ),
      Field<TuiColor, Object?>(
        'italic',
        (entity) => entity.italic,
        (entity, value) => entity.copyWith(italic: value as bool),
      ),
      Field<TuiColor, Object?>(
        'dim',
        (entity) => entity.dim,
        (entity, value) => entity.copyWith(dim: value as bool),
      ),
      Field<TuiColor, Object?>(
        'reverse',
        (entity) => entity.reverse,
        (entity, value) => entity.copyWith(reverse: value as bool),
      ),
    ];
  }

  Map<String, Object?> toWire(TuiColor entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<TuiColor> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return TuiColor.fromWire(raw, mode: mode);
  }

  Field<TuiColor, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}

/// The reflection-free value descriptor for [TuiEmphasis] (arrrrny/zorphy#1167).
final class _TuiEmphasisDescriptor
    implements ZorphyValueDescriptor<TuiEmphasis> {
  const _TuiEmphasisDescriptor._();

  String get typeName {
    return 'TuiEmphasis';
  }

  List<Field<TuiEmphasis, Object?>> get fields {
    return [
      Field<TuiEmphasis, Object?>(
        'high',
        (entity) => entity.high,
        (entity, value) => entity.copyWith(high: value as TuiColor),
      ),
      Field<TuiEmphasis, Object?>(
        'medium',
        (entity) => entity.medium,
        (entity, value) => entity.copyWith(medium: value as TuiColor),
      ),
      Field<TuiEmphasis, Object?>(
        'low',
        (entity) => entity.low,
        (entity, value) => entity.copyWith(low: value as TuiColor),
      ),
      Field<TuiEmphasis, Object?>(
        'muted',
        (entity) => entity.muted,
        (entity, value) => entity.copyWith(muted: value as TuiColor),
      ),
    ];
  }

  Map<String, Object?> toWire(TuiEmphasis entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<TuiEmphasis> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return TuiEmphasis.fromWire(raw, mode: mode);
  }

  Field<TuiEmphasis, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}

/// The reflection-free value descriptor for [TuiSpacing] (arrrrny/zorphy#1167).
final class _TuiSpacingDescriptor implements ZorphyValueDescriptor<TuiSpacing> {
  const _TuiSpacingDescriptor._();

  String get typeName {
    return 'TuiSpacing';
  }

  List<Field<TuiSpacing, Object?>> get fields {
    return [
      Field<TuiSpacing, Object?>(
        'xxs',
        (entity) => entity.xxs,
        (entity, value) => entity.copyWith(xxs: value as int),
      ),
      Field<TuiSpacing, Object?>(
        'xs',
        (entity) => entity.xs,
        (entity, value) => entity.copyWith(xs: value as int),
      ),
      Field<TuiSpacing, Object?>(
        'sm',
        (entity) => entity.sm,
        (entity, value) => entity.copyWith(sm: value as int),
      ),
      Field<TuiSpacing, Object?>(
        'md',
        (entity) => entity.md,
        (entity, value) => entity.copyWith(md: value as int),
      ),
      Field<TuiSpacing, Object?>(
        'lg',
        (entity) => entity.lg,
        (entity, value) => entity.copyWith(lg: value as int),
      ),
      Field<TuiSpacing, Object?>(
        'xl',
        (entity) => entity.xl,
        (entity, value) => entity.copyWith(xl: value as int),
      ),
    ];
  }

  Map<String, Object?> toWire(TuiSpacing entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<TuiSpacing> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return TuiSpacing.fromWire(raw, mode: mode);
  }

  Field<TuiSpacing, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}

/// The reflection-free value descriptor for [TuiStatusColors] (arrrrny/zorphy#1167).
final class _TuiStatusColorsDescriptor
    implements ZorphyValueDescriptor<TuiStatusColors> {
  const _TuiStatusColorsDescriptor._();

  String get typeName {
    return 'TuiStatusColors';
  }

  List<Field<TuiStatusColors, Object?>> get fields {
    return [
      Field<TuiStatusColors, Object?>(
        'success',
        (entity) => entity.success,
        (entity, value) => entity.copyWith(success: value as TuiColor),
      ),
      Field<TuiStatusColors, Object?>(
        'warning',
        (entity) => entity.warning,
        (entity, value) => entity.copyWith(warning: value as TuiColor),
      ),
      Field<TuiStatusColors, Object?>(
        'error',
        (entity) => entity.error,
        (entity, value) => entity.copyWith(error: value as TuiColor),
      ),
      Field<TuiStatusColors, Object?>(
        'info',
        (entity) => entity.info,
        (entity, value) => entity.copyWith(info: value as TuiColor),
      ),
    ];
  }

  Map<String, Object?> toWire(TuiStatusColors entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<TuiStatusColors> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return TuiStatusColors.fromWire(raw, mode: mode);
  }

  Field<TuiStatusColors, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}

/// The reflection-free value descriptor for [ZuraffaTuiTheme] (arrrrny/zorphy#1167).
final class _ZuraffaTuiThemeDescriptor
    implements ZorphyValueDescriptor<ZuraffaTuiTheme> {
  const _ZuraffaTuiThemeDescriptor._();

  String get typeName {
    return 'ZuraffaTuiTheme';
  }

  List<Field<ZuraffaTuiTheme, Object?>> get fields {
    return [
      Field<ZuraffaTuiTheme, Object?>(
        'primary',
        (entity) => entity.primary,
        (entity, value) => entity.copyWith(primary: value as TuiColor),
      ),
      Field<ZuraffaTuiTheme, Object?>(
        'secondary',
        (entity) => entity.secondary,
        (entity, value) => entity.copyWith(secondary: value as TuiColor),
      ),
      Field<ZuraffaTuiTheme, Object?>(
        'accent',
        (entity) => entity.accent,
        (entity, value) => entity.copyWith(accent: value as TuiColor),
      ),
      Field<ZuraffaTuiTheme, Object?>(
        'background',
        (entity) => entity.background,
        (entity, value) => entity.copyWith(background: value as TuiColor),
      ),
      Field<ZuraffaTuiTheme, Object?>(
        'emphasis',
        (entity) => entity.emphasis,
        (entity, value) => entity.copyWith(emphasis: value as TuiEmphasis),
      ),
      Field<ZuraffaTuiTheme, Object?>(
        'spacing',
        (entity) => entity.spacing,
        (entity, value) => entity.copyWith(spacing: value as TuiSpacing),
      ),
      Field<ZuraffaTuiTheme, Object?>(
        'status',
        (entity) => entity.status,
        (entity, value) => entity.copyWith(status: value as TuiStatusColors),
      ),
    ];
  }

  Map<String, Object?> toWire(ZuraffaTuiTheme entity) {
    return entity.toWire();
  }

  ZorphyBoundaryResult<ZuraffaTuiTheme> fromWire(
    Map<String, Object?> raw, {
    ZorphyWireMode mode = ZorphyWireMode.tolerant,
  }) {
    return ZuraffaTuiTheme.fromWire(raw, mode: mode);
  }

  Field<ZuraffaTuiTheme, Object?>? fieldByPath(String jsonPointer) {
    final name = jsonPointer.startsWith('/')
        ? jsonPointer.substring(1)
        : jsonPointer;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }
}
