import 'dart:convert';

import 'package:test/test.dart';

import 'package:zuraffa_tui/src/terminal/clipboard.dart';
import 'package:zuraffa_tui/src/terminal/terminal_capabilities.dart';

const _supported = TerminalCapabilities(hyperlinks: true, clipboard: true);
const _unsupported = TerminalCapabilities(hyperlinks: false, clipboard: false);

/// OSC 52 clipboard copy (issue #21).
void main() {
  group('osc52Sequence (issue #21)', () {
    test('base64-encodes the UTF-8 text for the clipboard target', () {
      expect(osc52Sequence('hello'), '\x1b]52;c;aGVsbG8=\x1b\\');
    });

    test('encodes non-ASCII text as UTF-8 before base64', () {
      const text = 'ıİ✓';
      expect(
        osc52Sequence(text),
        '\x1b]52;c;${base64Encode(utf8.encode(text))}\x1b\\',
      );
    });

    test('accepts the OSC 52 selections and cut buffers', () {
      for (final target in ['c', 'p', 's', '0', '7']) {
        expect(
          osc52Sequence('x', target: target),
          '\x1b]52;$target;eA==\x1b\\',
        );
      }
    });

    test('rejects a target that would restructure the sequence', () {
      expect(() => osc52Sequence('x', target: 'c;evil'), throwsArgumentError);
      expect(() => osc52Sequence('x', target: '\x1b'), throwsArgumentError);
    });
  });

  group('copyToClipboard (issue #21)', () {
    test('writes the OSC 52 sequence', () async {
      final written = <String>[];
      await copyToClipboard(
        'task cf209e5c',
        capabilities: _supported,
        write: written.add,
      );
      expect(written, [
        '\x1b]52;c;${base64Encode(utf8.encode('task cf209e5c'))}\x1b\\',
      ]);
    });

    test('awaits an asynchronous sink before completing', () async {
      final written = <String>[];
      await copyToClipboard(
        'x',
        capabilities: _supported,
        write: (sequence) async {
          await Future<void>.delayed(Duration.zero);
          written.add(sequence);
        },
      );
      expect(written, ['\x1b]52;c;eA==\x1b\\']);
    });

    test('throws a fallback error when OSC 52 is unsupported', () {
      expect(
        () => copyToClipboard('x', capabilities: _unsupported, write: (_) {}),
        throwsA(isA<TuiClipboardException>()),
      );
    });

    test('a failed write is a TuiClipboardException carrying the cause', () {
      expect(
        () => copyToClipboard(
          'x',
          capabilities: _supported,
          write: (_) => throw StateError('stdout closed'),
        ),
        throwsA(
          isA<TuiClipboardException>().having(
            (error) => error.cause,
            'cause',
            isA<StateError>(),
          ),
        ),
      );
    });
  });
}
