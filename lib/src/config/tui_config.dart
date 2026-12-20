/// Runtime configuration for a Zuraffa TUI.
///
/// A TUI owns the alternate screen, so runtime knobs (pool URL, token source,
/// refresh period, theme, log level, log file) must not be baked into code or
/// printed to the terminal. [TuiConfig] resolves them from four sources, in
/// descending precedence:
///
/// 1. CLI arguments (`--log-level debug`, `--log-level=debug`),
/// 2. environment variables (`ZURAFFA_TUI_LOG_LEVEL`),
/// 3. an optional JSON or TOML config file (`--config path`),
/// 4. built-in defaults.
///
/// ```dart
/// void main(List<String> args) {
///   final config = TuiConfigAccess.load(args: args);
///   if (config.helpRequested) print(config.renderHelp());
/// }
/// ```
library;

import 'dart:convert';
import 'dart:io';

import 'package:zorphy_annotation/zorphy_annotation.dart';

import '../logging/tui_log.dart';
import '../theme/theme.dart';

part 'tui_config.zorphy.dart';

/// A runtime knob a Zuraffa TUI can read from args, environment or file.
enum TuiConfigKey {
  /// Pool base URL the TUI talks to.
  poolUrl('pool-url', 'Pool base URL the TUI talks to'),

  /// Where the bearer token comes from (`env`, `file`, `stdin`).
  tokenSource(
    'token-source',
    'Where the bearer token comes from (env, file, stdin)',
  ),

  /// How often the screen refreshes.
  refreshPeriod(
    'refresh-period',
    'Refresh period: 500ms, 2s, 1m (a bare number is seconds)',
  ),

  /// Name of the theme to apply.
  theme('theme', 'Theme name (known: default)'),

  /// Minimum level written to the log file.
  logLevel('log-level', 'Minimum log level: debug, info, warn, error'),

  /// Path of the size-rotated log file.
  logFile('log-file', 'Log file path (size-rotated, see --log-file default)'),

  /// Opt-in terminal mouse reporting.
  mouse('mouse', 'Enable mouse reporting (click, double-click, wheel)'),

  /// Path of the optional JSON/TOML config file.
  config('config', 'JSON or TOML config file path'),

  /// Deep-link route opened at startup, e.g. `tasks/123`.
  route('route', 'Deep-link route opened at startup, e.g. tasks/123');

  const TuiConfigKey(this.flag, this.description);

  /// CLI flag name, without the leading `--`.
  final String flag;

  /// One-line description rendered by [TuiConfig.renderHelp].
  final String description;

  /// Environment variable that overrides this knob.
  String get envVar => 'ZURAFFA_TUI_${flag.toUpperCase().replaceAll('-', '_')}';
}

/// Thrown when a configuration source is malformed or a value cannot be
/// parsed.
class TuiConfigException implements Exception {
  const TuiConfigException(this.message);

  /// Human-readable description of the problem.
  final String message;

  @override
  String toString() => 'TuiConfigException: $message';
}

/// Resolved TUI configuration: typed accessors over the merged
/// args > env > file > defaults value set.
@ZorphyValue()
@immutable
abstract class $TuiConfig {
  const $TuiConfig({
    required this.values,
    this.configFile,
    this.helpRequested = false,
  });

  /// Every resolved value, keyed by flag name (including unknown keys read
  /// from a file or args).
  final Map<String, String> values;

  /// Path of the config file that was read, if any.
  final String? configFile;

  /// Whether `--help` / `-h` was passed.
  final bool helpRequested;
}

/// Behavior of [TuiConfig] the generator does not emit.
///
/// The archetype carries the resolved values; parsing, defaults and the typed
/// accessors live here because the Zorphy generator emits data only.
extension TuiConfigAccess on TuiConfig {
  /// Default log file: `<home>/.zuraffa_tui/logs/zuraffa_tui.log`.
  static String get defaultLogFilePath {
    final environment = Platform.environment;
    final home =
        environment['HOME'] ??
        environment['USERPROFILE'] ??
        Directory.current.path;
    return '$home/.zuraffa_tui/logs/zuraffa_tui.log';
  }

  /// Resolves the configuration from [args], [environment] and an optional
  /// config file.
  ///
  /// [environment] defaults to [Platform.environment]; [fileValues] lets a
  /// caller supply already-parsed file contents instead of [configFile].
  static TuiConfig load({
    List<String> args = const [],
    Map<String, String>? environment,
    String? configFile,
    Map<String, Object?>? fileValues,
  }) {
    final env = environment ?? Platform.environment;
    final argValues = _parseArgs(args);
    final helpRequested = argValues.remove('help') != null;
    final resolvedPath =
        configFile ??
        argValues[TuiConfigKey.config.flag] ??
        env[TuiConfigKey.config.envVar];
    final file = fileValues == null
        ? _readFile(resolvedPath)
        : _flatten(fileValues);

    final merged = <String, String>{};
    for (final entry in _defaults().entries) {
      merged[entry.key.flag] = entry.value;
    }
    merged.addAll(file);
    for (final key in TuiConfigKey.values) {
      final value = env[key.envVar];
      if (value != null) merged[key.flag] = value;
    }
    merged.addAll(argValues);

    return TuiConfig(
      values: Map<String, String>.unmodifiable(merged),
      configFile: resolvedPath,
      helpRequested: helpRequested,
    );
  }

  /// Raw resolved value for [key], or `null` when no source set it.
  String? raw(String key) => values[key];

  /// Pool base URL the TUI talks to.
  String get poolUrl => _require(TuiConfigKey.poolUrl);

  /// Where the bearer token comes from (`env`, `file`, `stdin`).
  String get tokenSource => _require(TuiConfigKey.tokenSource);

  /// How often the screen refreshes.
  Duration get refreshPeriod => _parseDuration(
    _require(TuiConfigKey.refreshPeriod),
    TuiConfigKey.refreshPeriod,
  );

  /// Name of the theme to apply.
  String get themeName => _require(TuiConfigKey.theme);

  /// Minimum level written to the log file.
  TuiLogLevel get logLevel {
    final value = _require(TuiConfigKey.logLevel);
    try {
      return TuiLogLevel.parse(value);
    } on FormatException catch (error) {
      throw TuiConfigException(
        '${TuiConfigKey.logLevel.flag}: ${error.message}',
      );
    }
  }

  /// Path of the size-rotated log file.
  String get logFile => _require(TuiConfigKey.logFile);

  /// Deep-link route opened at startup (`--route tasks/123`), or `null`.
  ///
  /// A bare `--route` with no value is a usage error: the args parser records
  /// it as the string `true`, which this getter rejects.
  String? get route {
    final value = values[TuiConfigKey.route.flag];
    if (value == null || value.isEmpty) return null;
    if (value == 'true') {
      throw const TuiConfigException('--route: missing value');
    }
    return value;
  }

  /// Whether terminal mouse reporting is enabled (opt-in, issue #20).
  ///
  /// Accepts `true`/`1`/`on`/`yes` and `false`/`0`/`off`/`no`
  /// (case-insensitive); anything else throws [TuiConfigException].
  bool get mouseEnabled =>
      _parseBool(_require(TuiConfigKey.mouse), TuiConfigKey.mouse);

  /// Resolves [themeName] to a [ZuraffaTuiTheme].
  ///
  /// Throws [TuiConfigException] for an unknown name.
  ZuraffaTuiTheme resolveTheme() {
    final name = themeName;
    if (name == 'default') return ZuraffaTuiThemeDefaults.defaultTheme();
    throw TuiConfigException(
      '${TuiConfigKey.theme.flag}: unknown theme "$name" (known: default)',
    );
  }

  /// Renders `--help`: every flag with its description, env var and default.
  String renderHelp({String executable = 'zuraffa_tui_app'}) {
    final defaults = _defaults();
    final buffer = StringBuffer()
      ..writeln('Zuraffa TUI configuration')
      ..writeln()
      ..writeln('Usage: $executable [options]')
      ..writeln()
      ..writeln('Options:');
    for (final key in TuiConfigKey.values) {
      final fallback = defaults[key] ?? '';
      buffer
        ..writeln('  --${key.flag} <value>')
        ..writeln('      ${key.description}')
        ..writeln(
          '      env: ${key.envVar} · default: '
          '${fallback.isEmpty ? '(none)' : fallback}',
        );
    }
    buffer
      ..writeln('  --help, -h')
      ..writeln('      Print this help and exit.');
    return buffer.toString().trimRight();
  }

  String _require(TuiConfigKey key) => values[key.flag]!;

  static Map<TuiConfigKey, String> _defaults() => {
    TuiConfigKey.poolUrl: 'http://127.0.0.1:8888',
    TuiConfigKey.tokenSource: 'env',
    TuiConfigKey.refreshPeriod: '1s',
    TuiConfigKey.theme: 'default',
    TuiConfigKey.logLevel: 'info',
    TuiConfigKey.logFile: defaultLogFilePath,
    TuiConfigKey.mouse: 'false',
    TuiConfigKey.config: '',
    TuiConfigKey.route: '',
  };

  static bool _parseBool(String value, TuiConfigKey key) {
    switch (value.trim().toLowerCase()) {
      case 'true' || '1' || 'on' || 'yes':
        return true;
      case 'false' || '0' || 'off' || 'no':
        return false;
      default:
        throw TuiConfigException(
          '${key.flag}: invalid boolean "$value" (use true or false)',
        );
    }
  }

  static final RegExp _durationPattern = RegExp(
    r'^(\d+(?:\.\d+)?)(ms|s|m|h)?$',
  );

  static Duration _parseDuration(String value, TuiConfigKey key) {
    final match = _durationPattern.firstMatch(value.trim());
    if (match == null) {
      throw TuiConfigException(
        '${key.flag}: invalid duration "$value" (use 500ms, 2s, 1m, 1h)',
      );
    }
    final amount = double.parse(match.group(1)!);
    final unit = match.group(2) ?? 's';
    final microsPerUnit = switch (unit) {
      'ms' => 1000,
      's' => 1000 * 1000,
      'm' => 60 * 1000 * 1000,
      'h' => 60 * 60 * 1000 * 1000,
      _ => throw TuiConfigException(
        '${key.flag}: invalid duration unit "$unit"',
      ),
    };
    return Duration(microseconds: (amount * microsPerUnit).round());
  }

  static Map<String, String> _parseArgs(List<String> args) {
    final values = <String, String>{};
    for (var index = 0; index < args.length; index++) {
      final arg = args[index];
      if (arg == '--help' || arg == '-h') {
        values['help'] = 'true';
        continue;
      }
      if (!arg.startsWith('--')) continue; // positional argument
      final body = arg.substring(2);
      final equals = body.indexOf('=');
      if (equals >= 0) {
        values[_normalizeKey(body.substring(0, equals))] = body.substring(
          equals + 1,
        );
      } else if (index + 1 < args.length && !args[index + 1].startsWith('--')) {
        values[_normalizeKey(body)] = args[++index];
      } else {
        values[_normalizeKey(body)] = 'true';
      }
    }
    return values;
  }

  static String _normalizeKey(String key) {
    var normalized = key.trim().toLowerCase().replaceAll('_', '-');
    while (normalized.startsWith('tui.')) {
      normalized = normalized.substring('tui.'.length);
    }
    return normalized;
  }

  static Map<String, String> _readFile(String? path) {
    if (path == null || path.trim().isEmpty) return const {};
    final file = File(path);
    if (!file.existsSync()) {
      throw TuiConfigException('config file not found: $path');
    }
    final contents = file.readAsStringSync();
    return contents.trimLeft().startsWith('{')
        ? _parseJson(contents, path)
        : _parseToml(contents, path);
  }

  static Map<String, String> _parseJson(String contents, String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(contents);
    } on FormatException catch (error) {
      throw TuiConfigException('$source: invalid JSON (${error.message})');
    }
    if (decoded is! Map<String, Object?>) {
      throw TuiConfigException('$source: expected a JSON object');
    }
    return _flatten(decoded);
  }

  static Map<String, String> _flatten(Map<String, Object?> map) {
    final values = <String, String>{};
    void visit(Map<String, Object?> node, String prefix) {
      node.forEach((key, value) {
        final path = prefix.isEmpty ? key : '$prefix.$key';
        if (value is Map<String, Object?>) {
          visit(value, path);
        } else if (value != null) {
          values[_normalizeKey(path)] = value.toString();
        }
      });
    }

    visit(map, '');
    return values;
  }

  /// Minimal TOML subset: `[section]` tables, `key = value` scalars
  /// (strings, numbers, booleans) and `#` comments.
  static Map<String, String> _parseToml(String contents, String source) {
    final values = <String, String>{};
    var section = '';
    final lines = contents.split('\n');
    for (var index = 0; index < lines.length; index++) {
      final line = _stripComment(lines[index]).trim();
      if (line.isEmpty) continue;
      if (line.startsWith('[') && line.endsWith(']')) {
        section = line.substring(1, line.length - 1).trim();
        continue;
      }
      final equals = line.indexOf('=');
      if (equals < 0) {
        throw TuiConfigException(
          '$source: invalid TOML at line ${index + 1}: "$line"',
        );
      }
      final key = line.substring(0, equals).trim();
      final value = line.substring(equals + 1).trim();
      final path = section.isEmpty ? key : '$section.$key';
      values[_normalizeKey(path)] = _parseTomlValue(value, source, index + 1);
    }
    return values;
  }

  static String _parseTomlValue(String value, String source, int line) {
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      final quoted = value.substring(1, value.length - 1);
      return value.startsWith('"') ? _unescapeToml(quoted) : quoted;
    }
    if (value.isEmpty) {
      throw TuiConfigException('$source: missing value at line $line');
    }
    return value;
  }

  static String _unescapeToml(String value) => value.replaceAllMapped(
    RegExp(r'\\(["\\nt])'),
    (match) => switch (match.group(1)!) {
      '"' => '"',
      '\\' => '\\',
      'n' => '\n',
      _ => '\t',
    },
  );

  static String _stripComment(String line) {
    var quote = '';
    for (var index = 0; index < line.length; index++) {
      final char = line[index];
      if (quote.isNotEmpty) {
        if (char == quote && (index == 0 || line[index - 1] != r'\')) {
          quote = '';
        }
      } else if (char == '"' || char == "'") {
        quote = char;
      } else if (char == '#') {
        return line.substring(0, index);
      }
    }
    return line;
  }
}
