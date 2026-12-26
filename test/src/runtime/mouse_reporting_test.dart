import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/runtime/mouse_reporting.dart';

/// A [nocterm.TerminalBackend] that records every raw write.
class _RecordingBackend implements nocterm.TerminalBackend {
  final List<String> writes = [];

  @override
  void writeRaw(String data) => writes.add(data);

  @override
  nocterm.Size getSize() => const nocterm.Size(80, 24);

  @override
  bool get supportsSize => true;

  @override
  Stream<List<int>>? get inputStream => null;

  @override
  Stream<nocterm.Size>? get resizeStream => null;

  @override
  Stream<void>? get shutdownStream => null;

  @override
  void enableRawMode() {}

  @override
  void disableRawMode() {}

  @override
  bool get isAvailable => true;

  @override
  void requestExit([int exitCode = 0]) {}

  @override
  void notifySizeChanged(nocterm.Size newSize) {}

  @override
  void dispose() {}
}

void main() {
  group('MouseReporting (issue #20)', () {
    test('enable and disable cover every tracking mode', () {
      for (final mode in ['1000', '1002', '1003', '1006']) {
        expect(MouseReporting.enable, contains('\x1B[?${mode}h'));
        expect(MouseReporting.disable, contains('\x1B[?${mode}l'));
      }
    });
  });

  group('MouseReportingBackend', () {
    test('drops the enable sequences when mouse reporting is off', () {
      final inner = _RecordingBackend();
      final backend = MouseReportingBackend(inner, enabled: false);

      backend.writeRaw(MouseReporting.enable);

      expect(inner.writes.join(), isEmpty);
    });

    test('passes every other write through when off', () {
      final inner = _RecordingBackend();
      final backend = MouseReportingBackend(inner, enabled: false);

      backend.writeRaw('frame\x1B[2J');
      backend.writeRaw(MouseReporting.disable);

      expect(inner.writes.join(), 'frame\x1B[2J${MouseReporting.disable}');
    });

    test('passes the enable sequences through when on', () {
      final inner = _RecordingBackend();
      final backend = MouseReportingBackend(inner, enabled: true);

      backend.writeRaw(MouseReporting.enable);

      expect(inner.writes.join(), MouseReporting.enable);
    });

    test('delegates the terminal surface to the wrapped backend', () {
      final inner = _RecordingBackend();
      final backend = MouseReportingBackend(inner, enabled: false);

      expect(backend.getSize(), const nocterm.Size(80, 24));
      expect(backend.supportsSize, isTrue);
      expect(backend.isAvailable, isTrue);
      expect(backend.inputStream, isNull);
      expect(backend.resizeStream, isNull);
      expect(backend.shutdownStream, isNull);
      backend.enableRawMode();
      backend.disableRawMode();
      backend.notifySizeChanged(const nocterm.Size(10, 5));
      backend.requestExit(2);
      backend.dispose();
    });

    test('forRuntime gates only the disabled case', () {
      expect(MouseReportingBackend.forRuntime(mouseEnabled: true), isNull);

      final gated = MouseReportingBackend.forRuntime(
        mouseEnabled: false,
        stdio: _RecordingBackend(),
        shellModeProbe: () => false,
      );
      expect(gated, isA<MouseReportingBackend>());
    });

    test('forRuntime never overrides nocterm\'s shell-mode selection', () {
      expect(
        MouseReportingBackend.forRuntime(
          mouseEnabled: false,
          stdio: _RecordingBackend(),
          shellModeProbe: () => true,
        ),
        isNull,
      );
    });

    test(
      'forRuntime wraps the supplied backend, which receives the writes',
      () {
        final inner = _RecordingBackend();
        final gated = MouseReportingBackend.forRuntime(
          mouseEnabled: false,
          stdio: inner,
          shellModeProbe: () => false,
        )!;

        gated.writeRaw('frame');
        gated.writeRaw(MouseReporting.enable);

        expect(inner.writes.join(), 'frame');
      },
    );
  });
}
