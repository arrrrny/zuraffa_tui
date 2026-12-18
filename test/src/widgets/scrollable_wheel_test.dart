import 'dart:async';
import 'dart:convert';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// A [nocterm.TerminalBackend] with a scriptable input stream, so the real
/// [nocterm.TerminalBinding] can be driven without a terminal.
class _FakeBackend implements nocterm.TerminalBackend {
  final StreamController<List<int>> _input = StreamController<List<int>>();
  final List<String> writes = [];

  void send(String data) => _input.add(utf8.encode(data));

  @override
  Stream<List<int>>? get inputStream => _input.stream;

  @override
  Stream<nocterm.Size>? get resizeStream => null;

  @override
  Stream<void>? get shutdownStream => null;

  @override
  void writeRaw(String data) => writes.add(data);

  @override
  nocterm.Size getSize() => const nocterm.Size(20, 5);

  @override
  bool get supportsSize => true;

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
  void dispose() => _input.close();
}

void main() {
  group('Scrollable wheel (issue #20)', () {
    test('the wheel scrolls the scrollable under the pointer', () async {
      final backend = _FakeBackend();
      final binding = nocterm.TerminalBinding(nocterm.Terminal(backend));
      addTearDown(binding.shutdown);
      binding.initialize();

      final controller = nocterm.ScrollController();
      binding.attachRootComponent(
        nocterm.Column(
          crossAxisAlignment: nocterm.CrossAxisAlignment.start,
          children: [
            nocterm.SizedBox(
              width: 10,
              height: 3,
              child: Scrollable(
                scrollController: controller,
                child: nocterm.Column(
                  children: [
                    for (var i = 0; i < 10; i++) nocterm.Text('line $i'),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
      binding.handleBeginFrame(Duration.zero);
      expect(controller.offset, 0);

      // SGR wheel down (button 65) at 1-based column 3, row 2.
      backend.send('\x1B[<65;3;2M');
      await Future<void>.delayed(Duration.zero);

      final afterDown = controller.offset;
      expect(afterDown, greaterThan(0));

      // SGR wheel up (button 64) at the same cell scrolls back.
      backend.send('\x1B[<64;3;2M');
      await Future<void>.delayed(Duration.zero);

      expect(controller.offset, lessThan(afterDown));
    });
  });
}
