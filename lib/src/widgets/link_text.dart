import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../terminal/clipboard.dart';
import '../terminal/hyperlink.dart';
import '../terminal/terminal_capabilities.dart';
import '../terminal/url_opener.dart';

/// A focusable one-line link for Zuraffa TUIs (issue #21).
///
/// Renders [label] (or [url] when no label is given) and, while [focused],
/// answers two keys:
///
/// * `o` — opens [url] through [opener].
/// * `y` — yanks [url] into the terminal clipboard over OSC 52 through
///   [copy].
///
/// The OSC 8 decision is capability-gated: [hyperlink] returns the OSC 8
/// sequence only when the terminal supports hyperlinks, and [displayText]
/// falls back to the plain [url] otherwise. The painted text is always
/// plain, though: nocterm's cell buffer holds characters and styles only,
/// with no hyperlink attribute, so an OSC 8 sequence embedded in
/// [nocterm.Text] would paint its own bytes as cells. [hyperlink] is the
/// hand-off for raw-output consumers; [opener] and [copy] are injectable so
/// tests observe both side effects with fakes.
class LinkText extends nocterm.StatelessComponent {
  const LinkText({
    super.key,
    required this.url,
    this.label,
    this.focused = false,
    this.opener = const ProcessUrlOpener(),
    this.copy = copyToClipboard,
    this.capabilities,
    this.onError,
  });

  /// The link target.
  final String url;

  /// The visible label; [url] when omitted.
  final String? label;

  /// Whether the link owns the `o` / `y` keys.
  ///
  /// Defaults to `false`: nocterm dispatches a key depth-first to the first
  /// focused `Focusable` that handles it, so two links on screen would let
  /// the first in tree order swallow every key. The screen marks the active
  /// link (and sets this) instead.
  final bool focused;

  /// The URL opener, the platform process opener by default.
  final UrlOpener opener;

  /// The clipboard side effect, [copyToClipboard] by default.
  final FutureOr<void> Function(String text) copy;

  /// Terminal capabilities; detected when omitted.
  final TerminalCapabilities? capabilities;

  /// Called with the open / yank error instead of letting it escape an
  /// unawaited future.
  final void Function(Object error, StackTrace stackTrace)? onError;

  /// The OSC 8 hyperlink string for [url] (or the plain URL when the
  /// terminal does not support hyperlinks).
  String get hyperlink => osc8(url, label ?? url, capabilities: capabilities);

  /// The text painted into the cell buffer: [label] when hyperlinks are
  /// supported, the plain [url] otherwise.
  String get displayText {
    final caps = capabilities ?? TerminalCapabilities.detect();
    return caps.hyperlinks ? (label ?? url) : url;
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    final modifiers = event.modifiers;
    if (modifiers.ctrl || modifiers.alt || modifiers.meta) return false;
    if (event.logicalKey == nocterm.LogicalKey.keyO) {
      unawaited(_open());
      return true;
    }
    if (event.logicalKey == nocterm.LogicalKey.keyY) {
      unawaited(_copy());
      return true;
    }
    return false;
  }

  Future<void> _open() async {
    try {
      await opener.open(url);
    } on Object catch (error, stackTrace) {
      onError?.call(error, stackTrace);
    }
  }

  Future<void> _copy() async {
    try {
      await copy(url);
    } on Object catch (error, stackTrace) {
      onError?.call(error, stackTrace);
    }
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Focusable(
      focused: focused,
      onKeyEvent: _onKey,
      child: nocterm.Text(displayText),
    );
  }
}
