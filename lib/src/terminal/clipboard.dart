import 'dart:convert';
import 'dart:io';

import '../edge/tty_guard.dart' show TuiException;
import 'terminal_capabilities.dart';

/// Clipboard copies over OSC 52 (issue #21).
///
/// OSC 52 is the clipboard escape sequence, so it works where a native
/// clipboard API does not: over SSH, inside tmux / screen (with
/// `set-clipboard` on), and in any TUI that owns the terminal.

const String _osc = '\x1b]';
const String _st = '\x1b\\';

/// Thrown when an OSC 52 clipboard copy cannot be delivered.
///
/// Part of the [TuiException] family so an app can catch every TUI edge
/// case with one handler.
class TuiClipboardException extends TuiException {
  const TuiClipboardException(super.message, {super.cause});
}

/// The OSC 52 sequence that copies [text] to the [target] selection
/// (`c` clipboard, `p` primary):
///
/// ```
/// ESC ] 52 ; <target> ; <base64(utf8(text))> ST
/// ```
String osc52Sequence(String text, {String target = 'c'}) =>
    '$_osc'
    '52;$target;${base64Encode(utf8.encode(text))}$_st';

/// Copies [text] to the terminal clipboard over OSC 52.
///
/// [capabilities] defaults to [TerminalCapabilities.detect]; when the
/// terminal reports no OSC 52 support this throws a [TuiClipboardException]
/// instead of writing an escape nobody understands. [write] is the escape
/// sink (stdout by default) and is injectable so tests never touch the
/// terminal; a failing sink is rethrown as a [TuiClipboardException]
/// carrying the cause.
///
/// Inside a running nocterm app prefer
/// `TerminalBinding.instance.terminal.writeClipboardCopy(text)`, which
/// queues the sequence with the next frame instead of writing to stdout
/// mid-frame; this helper is the standalone / raw-output path.
void copyToClipboard(
  String text, {
  void Function(String sequence)? write,
  TerminalCapabilities? capabilities,
}) {
  final caps = capabilities ?? TerminalCapabilities.detect();
  if (!caps.clipboard) {
    throw const TuiClipboardException(
      'The terminal does not report OSC 52 clipboard support. '
      'Copy the text manually, or run in a terminal that supports it '
      '(iTerm2, WezTerm, kitty, Windows Terminal, tmux with set-clipboard).',
    );
  }
  final sequence = osc52Sequence(text);
  try {
    (write ?? _writeToStdout)(sequence);
  } catch (error) {
    throw TuiClipboardException(
      'Writing the OSC 52 clipboard sequence failed.',
      cause: error,
    );
  }
}

void _writeToStdout(String sequence) {
  stdout.write(sequence);
  stdout.flush();
}
