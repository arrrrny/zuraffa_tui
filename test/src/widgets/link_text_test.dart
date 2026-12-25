import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';

import 'package:zuraffa_tui/src/terminal/clipboard.dart';
import 'package:zuraffa_tui/src/terminal/terminal_capabilities.dart';
import 'package:zuraffa_tui/src/terminal/url_opener.dart';
import 'package:zuraffa_tui/src/widgets/link_text.dart';

const _supported = TerminalCapabilities(hyperlinks: true, clipboard: true);
const _unsupported = TerminalCapabilities(hyperlinks: false, clipboard: false);

class _FakeOpener implements UrlOpener {
  final opened = <String>[];

  @override
  Future<void> open(String url) async => opened.add(url);
}

class _ThrowingOpener implements UrlOpener {
  @override
  Future<void> open(String url) async => throw StateError('no browser');
}

/// LinkText widget: OSC 8 rendering, open key, yank key (issue #21).
void main() {
  late _FakeOpener opener;
  late List<String> copied;

  setUp(() {
    opener = _FakeOpener();
    copied = [];
  });

  Future<nocterm.NoctermTester> pump(nocterm.Component widget) async {
    final tester = await nocterm.NoctermTester.create(
      size: const nocterm.Size(40, 3),
    );
    addTearDown(tester.dispose);
    await tester.pumpComponent(widget);
    await tester.pump();
    return tester;
  }

  LinkText link({
    bool focused = true,
    TerminalCapabilities? capabilities = _supported,
    FutureOr<void> Function(String text)? copy,
    void Function(Object error, StackTrace stackTrace)? onError,
  }) => LinkText(
    url: 'https://example.com/x',
    label: 'example',
    focused: focused,
    opener: opener,
    copy: copy ?? copied.add,
    capabilities: capabilities,
    onError: onError,
  );

  group('LinkText (issue #21)', () {
    test('renders the label when hyperlinks are supported', () async {
      final tester = await pump(link());
      expect(tester.terminalState.getText(), contains('example'));
    });

    test('falls back to the URL as plain text when unsupported', () async {
      final tester = await pump(link(capabilities: _unsupported));
      expect(tester.terminalState.getText(), contains('https://example.com/x'));
    });

    test('never paints the raw OSC 8 bytes into the cell buffer', () async {
      final tester = await pump(link());
      final text = tester.terminalState.getText();
      expect(text, contains('example'));
      expect(text, isNot(contains(']8;;')));
      expect(text, isNot(contains('\x1b')));
    });

    test('the open key opens the URL through the injected opener', () async {
      final tester = await pump(link());
      await tester.sendKey(nocterm.LogicalKey.keyO);
      await tester.pump();
      expect(opener.opened, ['https://example.com/x']);
    });

    test('the yank key copies the URL through the injected copy', () async {
      final tester = await pump(link());
      await tester.sendKey(nocterm.LogicalKey.keyY);
      expect(copied, ['https://example.com/x']);
    });

    test('an unfocused link ignores the keys', () async {
      final tester = await pump(link(focused: false));
      await tester.sendKey(nocterm.LogicalKey.keyO);
      await tester.sendKey(nocterm.LogicalKey.keyY);
      await tester.pump();
      expect(opener.opened, isEmpty);
      expect(copied, isEmpty);
    });

    test('defaults to unfocused so a second link stays reachable', () async {
      final tester = await pump(
        LinkText(
          url: 'https://example.com/x',
          opener: opener,
          copy: copied.add,
          capabilities: _supported,
        ),
      );
      await tester.sendKey(nocterm.LogicalKey.keyO);
      await tester.sendKey(nocterm.LogicalKey.keyY);
      await tester.pump();
      expect(opener.opened, isEmpty);
      expect(copied, isEmpty);
    });

    test('modified keys do not open or yank', () async {
      final tester = await pump(link());
      await tester.sendKeyEvent(
        const nocterm.KeyboardEvent(
          logicalKey: nocterm.LogicalKey.keyO,
          modifiers: nocterm.ModifierKeys(ctrl: true),
        ),
      );
      await tester.sendKeyEvent(
        const nocterm.KeyboardEvent(
          logicalKey: nocterm.LogicalKey.keyY,
          modifiers: nocterm.ModifierKeys(alt: true),
        ),
      );
      await tester.pump();
      expect(opener.opened, isEmpty);
      expect(copied, isEmpty);
    });

    test('a clipboard fallback error is surfaced through onError', () async {
      final errors = <Object>[];
      final tester = await pump(
        link(
          copy: (_) => throw const TuiClipboardException('no OSC 52 here'),
          onError: (error, _) => errors.add(error),
        ),
      );
      await tester.sendKey(nocterm.LogicalKey.keyY);
      expect(errors, [isA<TuiClipboardException>()]);
    });

    test(
      'an asynchronous clipboard error is surfaced through onError',
      () async {
        final errors = <Object>[];
        final tester = await pump(
          link(
            copy: (_) async =>
                throw const TuiClipboardException('flush failed'),
            onError: (error, _) => errors.add(error),
          ),
        );
        await tester.sendKey(nocterm.LogicalKey.keyY);
        await tester.pump();
        expect(errors, [isA<TuiClipboardException>()]);
      },
    );

    test('an opener error is surfaced through onError', () async {
      final errors = <Object>[];
      final tester = await pump(
        LinkText(
          url: 'https://example.com/x',
          label: 'example',
          focused: true,
          opener: _ThrowingOpener(),
          copy: (_) {},
          onError: (error, _) => errors.add(error),
        ),
      );
      await tester.sendKey(nocterm.LogicalKey.keyO);
      await tester.pump();
      expect(errors, hasLength(1));
    });

    test('hyperlink is the OSC 8 string when supported', () {
      expect(link().hyperlink, startsWith('\x1b]8;;https://example.com/x'));
      expect(
        link(capabilities: _unsupported).hyperlink,
        'https://example.com/x',
      );
    });
  });
}
