import 'dart:io';

import 'package:test/test.dart';
import 'package:zuraffa_tui/src/logging/tui_log.dart';

import '../../helpers/project_root.dart';

void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('tui-log-');
    path = '${dir.path}/nested/app.log';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('writes at or above the level to the file, below it never', () {
    final log = TuiLog(filePath: path, level: TuiLogLevel.warn);
    log.debug('debug line');
    log.info('info line');
    log.warn('warn line');
    log.error('error line');
    log.close();

    final lines = File(path).readAsLinesSync();
    expect(lines, hasLength(2));
    expect(lines[0], contains('[WARN] warn line'));
    expect(lines[1], contains('[ERROR] error line'));
    expect(File(path).readAsStringSync(), isNot(contains('debug line')));
  });

  test('log lines reach the file and never the terminal', () async {
    final root = await findPackageRoot('zuraffa_tui');
    final result = await Process.run(Platform.resolvedExecutable, [
      'run',
      'test/fixtures/log_probe.dart',
      path,
    ], workingDirectory: root);

    expect(result.exitCode, 0, reason: 'probe failed: ${result.stderr}');
    expect(result.stdout, isEmpty, reason: 'logger wrote to stdout');
    expect(result.stderr, isEmpty, reason: 'logger wrote to stderr');
    expect(File(path).readAsStringSync(), contains('probe info line'));
  });

  test('rotation keeps the newest N files', () {
    final log = TuiLog(filePath: path, maxBytes: 200, maxFiles: 3);
    for (var i = 0; i < 40; i++) {
      log.info('line $i');
    }
    log.close();

    expect(File(path).existsSync(), isTrue);
    expect(File('$path.1').existsSync(), isTrue);
    expect(File('$path.2').existsSync(), isTrue);
    expect(
      File('$path.3').existsSync(),
      isFalse,
      reason: 'maxFiles: 3 keeps exactly 3 files',
    );

    final sequence = RegExp(r'line (\d+)');
    int newestIn(String file) => sequence
        .allMatches(File(file).readAsStringSync())
        .map((match) => int.parse(match.group(1)!))
        .reduce((a, b) => a > b ? a : b);

    expect(
      newestIn('$path.1'),
      greaterThan(newestIn('$path.2')),
      reason: '.1 is newer than .2',
    );
    expect(
      newestIn(path),
      greaterThan(newestIn('$path.1')),
      reason: 'the active file is the newest',
    );
  });

  test('a failed write never throws into the caller', () {
    // The log path is a directory: every write attempt is a
    // FileSystemException, which the logger must swallow.
    final log = TuiLog(filePath: dir.path);

    expect(() => log.info('doomed line'), returnsNormally);
  });

  test('a failed rotation never throws into the caller', () {
    final log = TuiLog(filePath: path, maxBytes: 10, maxFiles: 2)
      ..info('first');
    // Block the archive slot with a directory so the rotate rename fails.
    Directory('$path.1').createSync();

    expect(() => log.info('second'), returnsNormally);
  });

  test('a closed logger drops further writes', () {
    final log = TuiLog(filePath: path)..close();
    log.info('after close');

    expect(File(path).existsSync(), isFalse);
  });
}
