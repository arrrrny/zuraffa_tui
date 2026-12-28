/// Self-verifying example runner for `zuraffa_tui`.
///
/// Runs every requirement of `EXAMPLE_PLAN.md` offline — no live TTY,
/// network, or external pool — prints `[PASS] REQ-XX: <title>` per passing
/// requirement, and ends with `ALL CHECKS PASSED` on success (exit 0).
library;

import 'dart:io';

import '../tool/operator_console_check.dart';

import 'package:zuraffa_tui_example/req_core_runtime.dart';
import 'package:zuraffa_tui_example/req_runner.dart';
import 'package:zuraffa_tui_example/req_services_io.dart';
import 'package:zuraffa_tui_example/req_widgets.dart';

Future<void> main(List<String> args) async {
  final checks = <Future<ReqResult> Function()>[
    verifyReq01,
    verifyReq02,
    verifyReq03,
    verifyReq04,
    verifyReq05,
    verifyReq06,
    verifyReq07,
    verifyReq08,
    verifyReq09,
    verifyReq10,
    verifyReq11,
    verifyReq12,
    verifyReq13,
    verifyReq14,
    () => verifyReq15(verifyOperatorConsole: verifyOperatorConsole),
  ];

  final failures = <String>[];
  var passed = 0;
  for (final check in checks) {
    try {
      final result = await check();
      stdout.writeln(result.format());
      passed++;
    } on Object catch (error, stackTrace) {
      final id =
          'REQ-${(checks.indexOf(check) + 1).toString().padLeft(2, '0')}';
      failures.add('$id: $error');
      stderr.writeln('[FAIL] $id: $error');
      stderr.writeln(stackTrace);
    }
  }

  if (failures.isNotEmpty) {
    stderr.writeln('FAILED: $passed passed, ${failures.length} failed.');
    exitCode = 1;
    return;
  }
  stdout.writeln('ALL CHECKS PASSED ($passed requirements)');
}
