import 'dart:io';

import 'package:test/test.dart';

import '../helpers/project_root.dart';

/// Issue #59 acceptance: `grep -rn "catch (" lib/ | grep -v "on "` must return
/// 0 lines — every catch block under lib/ carries an explicit typed `on`
/// clause. This test makes that acceptance executable: it fails on the unfixed
/// tree (listing every bare site) and passes once each is converted.
void main() {
  test(
    'lib/ has no bare catch blocks without an on clause (issue #59)',
    () async {
      final root = await findPackageRoot('zuraffa_tui');
      final offenders = <String>[];
      await for (final entity in Directory('$root/lib').list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final lines = await entity.readAsLines();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.contains('catch (') && !line.contains('on ')) {
            offenders.add('${entity.path}:${i + 1}: $line');
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason:
            'bare catch blocks without an on clause under lib/ '
            '(issue #59 acceptance):\n${offenders.join('\n')}',
      );
    },
  );
}
