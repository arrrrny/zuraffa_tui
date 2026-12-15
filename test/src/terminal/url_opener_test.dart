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

    test('Windows goes through cmd /c start with an empty window title', () {
      expect(openerCommand('https://x.dev', operatingSystem: 'windows'), [
        'cmd',
        '/c',
        'start',
        '',
        'https://x.dev',
      ]);
    });
  });

  group('ProcessUrlOpener (issue #21)', () {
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
