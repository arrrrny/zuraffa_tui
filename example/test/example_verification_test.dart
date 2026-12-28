import 'package:test/test.dart';

import '../tool/operator_console_check.dart';

import 'package:zuraffa_tui_example/req_core_runtime.dart';
import 'package:zuraffa_tui_example/req_runner.dart';
import 'package:zuraffa_tui_example/req_services_io.dart';
import 'package:zuraffa_tui_example/req_widgets.dart';

void main() {
  final checks = <String, Future<ReqResult> Function()>{
    'REQ-01': verifyReq01,
    'REQ-02': verifyReq02,
    'REQ-03': verifyReq03,
    'REQ-04': verifyReq04,
    'REQ-05': verifyReq05,
    'REQ-06': verifyReq06,
    'REQ-07': verifyReq07,
    'REQ-08': verifyReq08,
    'REQ-09': verifyReq09,
    'REQ-10': verifyReq10,
    'REQ-11': verifyReq11,
    'REQ-12': verifyReq12,
    'REQ-13': verifyReq13,
    'REQ-14': verifyReq14,
    'REQ-15': () => verifyReq15(verifyOperatorConsole: verifyOperatorConsole),
  };

  group('zuraffa_tui example', () {
    for (final entry in checks.entries) {
      test('${entry.key} passes offline', () async {
        final result = await entry.value();
        expect(result.id, entry.key);
        expect(result.status, ReqStatus.pass);
      });
    }

    test('all 15 example requirements are registered', () {
      expect(checks.keys.toList(), hasLength(15));
    });
  });
}
