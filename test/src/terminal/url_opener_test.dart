import 'package:test/test.dart';

import 'package:zuraffa_tui/src/terminal/url_opener.dart';

/// Injectable platform URL opener (issue #21).
void main() {
  group('openerCommand (issue #21)', () {
    test('macOS uses open', () {
      expect(openerCommand('https://x.dev', operatingSystem: 'macos'), [
        'open',
        'https://x.dev',
      ]);
    });

    test('Linux uses xdg-open', () {
      expect(openerCommand('https://x.dev', operatingSystem: 'linux'), [
        'xdg-open',
        'https://x.dev',
      ]);
    });

    test('Windows hands the URL to explorer without a shell', () {
      expect(openerCommand('https://x.dev', operatingSystem: 'windows'), [
        'explorer.exe',
        'https://x.dev',
      ]);
    });

    test('Windows keeps cmd metacharacters inside the URL argument', () {
      final argv = openerCommand(
        'https://evil/?x&calc.exe',
        operatingSystem: 'windows',
      );
      expect(argv, ['explorer.exe', 'https://evil/?x&calc.exe']);
    });
  });

  group('ProcessUrlOpener (issue #21)', () {
    test('rejects a non-http(s) scheme before launching anything', () async {
      final launched = <List<String>>[];
      final opener = ProcessUrlOpener(
        operatingSystem: 'linux',
        start: (executable, arguments) async {
          launched.add([executable, ...arguments]);
        },
      );

      expect(() => opener.open('file:///etc/passwd'), throwsArgumentError);
      expect(() => opener.open('javascript:alert(1)'), throwsArgumentError);
      expect(launched, isEmpty);
    });

    test('starts the platform opener with the URL (fake launcher)', () async {
      final launched = <List<String>>[];
      final opener = ProcessUrlOpener(
        operatingSystem: 'linux',
        start: (executable, arguments) async {
          launched.add([executable, ...arguments]);
        },
      );

      await opener.open('https://example.com/x');

      expect(launched, [
        ['xdg-open', 'https://example.com/x'],
      ]);
    });
  });

  group('UrlOpener (issue #21)', () {
    test('is an interface a fake can implement', () async {
      final fake = _RecordingOpener();
      await fake.open('https://example.com');
      expect(fake.opened, ['https://example.com']);
    });
  });
}

class _RecordingOpener implements UrlOpener {
  final opened = <String>[];

  @override
  Future<void> open(String url) async => opened.add(url);
}
