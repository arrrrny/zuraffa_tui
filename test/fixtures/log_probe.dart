/// Probe used by `tui_log_test.dart`: logs one line per level and exits.
///
/// The test runs it in a subprocess and asserts stdout/stderr stay empty while
/// the log file receives the lines.
library;

import 'package:zuraffa_tui/src/logging/tui_log.dart';

void main(List<String> args) {
  final log = TuiLog(filePath: args.single, level: TuiLogLevel.debug);
  log.debug('probe debug line');
  log.info('probe info line');
  log.warn('probe warn line');
  log.error('probe error line');
  log.close();
}
