import 'dart:io';

import 'package:test/test.dart';
import 'package:zuraffa_tui/src/config/tui_config.dart';
import 'package:zuraffa_tui/src/logging/tui_log.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';

void main() {
  group('TuiConfig precedence (args > env > file > defaults)', () {
    test('args win over env, file and defaults', () {
      final config = TuiConfigAccess.load(
        args: ['--pool-url', 'http://from-args', '--log-level=debug'],
        environment: {
          'ZURAFFA_TUI_POOL_URL': 'http://from-env',
          'ZURAFFA_TUI_LOG_LEVEL': 'warn',
        },
        fileValues: {
          'pool-url': 'http://from-file',
          'log-level': 'error',
          'refresh-period': '250ms',
        },
      );

      expect(config.poolUrl, 'http://from-args');
      expect(config.logLevel, TuiLogLevel.debug);
      // Untouched by args/env: the file value beats the default.
      expect(config.refreshPeriod, const Duration(milliseconds: 250));
    });

    test('env wins over file and defaults when args are absent', () {
      final config = TuiConfigAccess.load(
        environment: {'ZURAFFA_TUI_POOL_URL': 'http://from-env'},
        fileValues: {'pool-url': 'http://from-file'},
      );

      expect(config.poolUrl, 'http://from-env');
    });

    test('file wins over defaults when args and env are absent', () {
      final config = TuiConfigAccess.load(
        environment: const {},
        fileValues: {'pool-url': 'http://from-file'},
      );

      expect(config.poolUrl, 'http://from-file');
    });

    test('defaults apply when nothing else is set', () {
      final config = TuiConfigAccess.load(environment: const {});

      expect(config.poolUrl, 'http://127.0.0.1:8888');
      expect(config.tokenSource, 'env');
      expect(config.refreshPeriod, const Duration(seconds: 1));
      expect(config.themeName, 'default');
      expect(config.logLevel, TuiLogLevel.info);
      expect(config.logFile, TuiConfigAccess.defaultLogFilePath);
    });
  });

  group('TuiConfig file parsing', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('tui-config-'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('reads a JSON config file', () {
      final file = File('${dir.path}/config.json')
        ..writeAsStringSync(
          '{"tui": {"pool-url": "http://json", "log_level": "debug"},'
          ' "refresh-period": "2s"}',
        );

      final config = TuiConfigAccess.load(
        environment: const {},
        configFile: file.path,
      );

      expect(config.poolUrl, 'http://json');
      expect(config.logLevel, TuiLogLevel.debug);
      expect(config.refreshPeriod, const Duration(seconds: 2));
      expect(config.configFile, file.path);
    });

    test('reads a TOML config file', () {
      final file = File('${dir.path}/config.toml')
        ..writeAsStringSync('''
# Zuraffa TUI config
[tui]
pool-url = "http://toml"   # inline comment
log-level = "warn"

refresh-period = "500ms"
''');

      final config = TuiConfigAccess.load(
        environment: const {},
        configFile: file.path,
      );

      expect(config.poolUrl, 'http://toml');
      expect(config.logLevel, TuiLogLevel.warn);
      expect(config.refreshPeriod, const Duration(milliseconds: 500));
    });

    test('unescapes TOML escapes in one left-to-right pass', () {
      // `\\` is a literal backslash; the `n`/`t` after it must stay text,
      // so a Windows path is not corrupted into a newline or a tab.
      final file = File('${dir.path}/escapes.toml')
        ..writeAsStringSync('''
pool-url = "C:\\\\new"
log-file = "C:\\\\temp\\\\app.log"
''');

      final config = TuiConfigAccess.load(
        environment: const {},
        configFile: file.path,
      );

      expect(config.poolUrl, r'C:\new');
      expect(config.logFile, r'C:\temp\app.log');
    });

    test('--config selects the file', () {
      final file = File('${dir.path}/config.json')
        ..writeAsStringSync('{"theme": "default"}');

      final config = TuiConfigAccess.load(
        args: ['--config', file.path],
        environment: const {},
      );

      expect(config.configFile, file.path);
    });

    test('rejects a missing config file', () {
      expect(
        () => TuiConfigAccess.load(
          environment: const {},
          configFile: '${dir.path}/missing.json',
        ),
        throwsA(isA<TuiConfigException>()),
      );
    });
  });

  group('TuiConfig typed accessors', () {
    test('parses duration units', () {
      Duration duration(String value) => TuiConfigAccess.load(
        args: ['--refresh-period', value],
        environment: const {},
      ).refreshPeriod;

      expect(duration('250ms'), const Duration(milliseconds: 250));
      expect(duration('2s'), const Duration(seconds: 2));
      expect(duration('1.5m'), const Duration(seconds: 90));
      expect(duration('1h'), const Duration(hours: 1));
      expect(duration('3'), const Duration(seconds: 3));
    });

    test('rejects an invalid duration', () {
      expect(
        () => TuiConfigAccess.load(
          args: ['--refresh-period', 'soon'],
          environment: const {},
        ).refreshPeriod,
        throwsA(isA<TuiConfigException>()),
      );
    });

    test('rejects an unknown log level', () {
      expect(
        () => TuiConfigAccess.load(
          args: ['--log-level', 'loud'],
          environment: const {},
        ).logLevel,
        throwsA(isA<TuiConfigException>()),
      );
    });

    test('resolves the default theme by name', () {
      final config = TuiConfigAccess.load(environment: const {});

      expect(config.resolveTheme(), ZuraffaTuiThemeDefaults.defaultTheme());
    });

    test('rejects an unknown theme name', () {
      final config = TuiConfigAccess.load(
        args: ['--theme', 'neon'],
        environment: const {},
      );

      expect(() => config.resolveTheme(), throwsA(isA<TuiConfigException>()));
    });

    test('rejects a bare --route as a missing value', () {
      final config = TuiConfigAccess.load(
        args: ['--route'],
        environment: const {},
      );

      expect(() => config.route, throwsA(isA<TuiConfigException>()));
    });

    test('reads a --route value', () {
      final config = TuiConfigAccess.load(
        args: ['--route', 'tasks/123'],
        environment: const {},
      );

      expect(config.route, 'tasks/123');
    });
  });

  group('TuiConfig --help', () {
    test('renders every flag with its env var and default', () {
      final config = TuiConfigAccess.load(
        args: ['--help'],
        environment: const {},
      );
      final help = config.renderHelp();

      expect(config.helpRequested, isTrue);
      for (final key in TuiConfigKey.values) {
        expect(
          help,
          contains('--${key.flag}'),
          reason: 'missing --${key.flag}',
        );
        expect(help, contains(key.envVar), reason: 'missing ${key.envVar}');
      }
      expect(help, contains('--help'));
    });
  });

  group('TuiConfig mouse opt-in (issue #20)', () {
    test('is off by default', () {
      expect(TuiConfigAccess.load(environment: const {}).mouseEnabled, isFalse);
    });

    test('is enabled by --mouse', () {
      expect(
        TuiConfigAccess.load(
          args: ['--mouse'],
          environment: const {},
        ).mouseEnabled,
        isTrue,
      );
    });

    test('is enabled by the environment variable', () {
      expect(
        TuiConfigAccess.load(environment: {'ZURAFFA_TUI_MOUSE': 'true'})
            .mouseEnabled,
        isTrue,
      );
    });

    test('accepts the usual boolean spellings', () {
      bool parse(String value) => TuiConfigAccess.load(
        args: ['--mouse', value],
        environment: const {},
      ).mouseEnabled;

      expect(parse('1'), isTrue);
      expect(parse('on'), isTrue);
      expect(parse('yes'), isTrue);
      expect(parse('0'), isFalse);
      expect(parse('off'), isFalse);
      expect(parse('no'), isFalse);
      expect(parse('false'), isFalse);
    });

    test('rejects an invalid boolean', () {
      expect(
        () => TuiConfigAccess.load(
          args: ['--mouse', 'maybe'],
          environment: const {},
        ).mouseEnabled,
        throwsA(isA<TuiConfigException>()),
      );
    });
  });
}
