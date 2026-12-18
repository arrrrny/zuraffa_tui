import 'dart:async';
import 'dart:io';

import 'package:nocterm_plus/nocterm.dart' as nocterm;

/// Terminal mouse reporting, opt-in for Zuraffa TUIs (issue #20).
///
/// nocterm's terminal binding turns SGR mouse reporting on whenever an app
/// starts. zuraffa apps make it opt-in (`--mouse`, `ZURAFFA_TUI_MOUSE`), so
/// the runtime gates the escape sequences with [MouseReportingBackend]: when
/// mouse is off the terminal never enters mouse-reporting mode and native
/// text selection keeps working.
///
/// Restore is the other half of the contract: [disable] is always forwarded,
/// and both nocterm's shutdown and [ProcessTuiTerminal] write it on exit, so
/// a terminal that had mouse reporting on is left clean.
abstract final class MouseReporting {
  MouseReporting._();

  /// Enables button, drag, all-motion and SGR-extended mouse reporting.
  static const String enable = '\x1B[?1000h\x1B[?1002h\x1B[?1003h\x1B[?1006h';

  /// Disables every mode [enable] turns on.
  static const String disable = '\x1B[?1000l\x1B[?1002l\x1B[?1003l\x1B[?1006l';

  /// The individual enable sequences the gate strips when mouse is off.
  static const List<String> enableSequences = [
    '\x1B[?1000h',
    '\x1B[?1002h',
    '\x1B[?1003h',
    '\x1B[?1006h',
  ];
}

/// A [nocterm.TerminalBackend] decorator that keeps terminal mouse reporting
/// off unless [enabled].
///
/// Every write passes through unchanged except the mouse-enable sequences
/// ([MouseReporting.enableSequences]) when [enabled] is false. Disable
/// sequences always pass, so the shutdown / restore path still resets a
/// terminal that had mouse reporting on.
class MouseReportingBackend implements nocterm.TerminalBackend {
  MouseReportingBackend(this._inner, {required this.enabled});

  final nocterm.TerminalBackend _inner;

  /// Whether mouse-enable sequences reach the terminal.
  final bool enabled;

  /// Whether nocterm would attach to a shell-mode socket for this process,
  /// using the same probe nocterm's `runApp` uses.
  static bool shellModeAvailable() {
    final handle = File(nocterm.getShellHandlePath());
    if (!handle.existsSync()) return false;
    final socketPath = handle.readAsStringSync().trim();
    return socketPath.isNotEmpty && File(socketPath).existsSync();
  }

  /// The backend [ZuraffaTui.run] hands nocterm for [mouseEnabled]: `null`
  /// (nocterm's own selection) when mouse reporting is on, otherwise a gated
  /// stdio backend.
  ///
  /// nocterm's `runApp` treats ANY non-null backend as "not shell mode", so
  /// the gate never overrides its selection while a shell-mode socket is
  /// present ([shellModeAvailable]): there is nothing to gate on that path,
  /// and taking it over would silently downgrade a shell-mode app to stdio.
  /// [shellModeProbe] is injectable for tests.
  static nocterm.TerminalBackend? forRuntime({
    required bool mouseEnabled,
    nocterm.TerminalBackend? stdio,
    bool Function()? shellModeProbe,
  }) {
    if (mouseEnabled) return null;
    if ((shellModeProbe ?? shellModeAvailable)()) return null;
    return MouseReportingBackend(
      stdio ?? nocterm.StdioBackend(),
      enabled: false,
    );
  }

  @override
  void writeRaw(String data) {
    if (enabled) {
      _inner.writeRaw(data);
      return;
    }
    var filtered = data;
    for (final sequence in MouseReporting.enableSequences) {
      filtered = filtered.replaceAll(sequence, '');
    }
    if (filtered.isNotEmpty) _inner.writeRaw(filtered);
  }

  @override
  nocterm.Size getSize() => _inner.getSize();

  @override
  bool get supportsSize => _inner.supportsSize;

  @override
  Stream<List<int>>? get inputStream => _inner.inputStream;

  @override
  Stream<nocterm.Size>? get resizeStream => _inner.resizeStream;

  @override
  Stream<void>? get shutdownStream => _inner.shutdownStream;

  @override
  void enableRawMode() => _inner.enableRawMode();

  @override
  void disableRawMode() => _inner.disableRawMode();

  @override
  bool get isAvailable => _inner.isAvailable;

  @override
  void requestExit([int exitCode = 0]) => _inner.requestExit(exitCode);

  @override
  void notifySizeChanged(nocterm.Size newSize) =>
      _inner.notifySizeChanged(newSize);

  @override
  void dispose() => _inner.dispose();
}
