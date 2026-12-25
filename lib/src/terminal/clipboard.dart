import 'dart:async';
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

/// The OSC 52 selections: `c` clipboard, `p` primary, `s` selection and the
/// cut buffers `0`-`7`. Anything else would restructure the sequence (a `;`
/// splits the header), so [target] is rejected instead of interpolated.
String _checkedTarget(String target) {
  if (RegExp(r'^[cps0-7]$').hasMatch(target)) return target;
  throw ArgumentError.value(target, 'target', 'must be c, p, s or 0-7');
}

/// The OSC 52 sequence that copies [text] to the [target] selection
/// (`c` clipboard, `p` primary):
///
/// ```
/// ESC ] 52 ; <target> ; <base64(utf8(text))> ST
/// ```
///
/// [target] must be one of the OSC 52 selections (`c`, `p`, `s`, `0`-`7`);
/// anything else throws an [ArgumentError].
String osc52Sequence(String text, {String target = 'c'}) =>
    '$_osc'
    '52;${_checkedTarget(target)};${base64Encode(utf8.encode(text))}$_st';

/// Copies [text] to the terminal clipboard over OSC 52.
///
/// [capabilities] defaults to [TerminalCapabilities.detect]; when the
/// terminal reports no OSC 52 support this throws a [TuiClipboardException]
/// instead of writing an escape nobody understands. [write] is the escape
/// sink (stdout by default) and is injectable so tests never touch the
/// terminal; a failing sink is rethrown as a [TuiClipboardException]
/// carrying the cause.
///
/// The returned future completes once the sink has drained, so a caller
/// that exits immediately can await it instead of losing the sequence. The
/// default stdout sink awaits `stdout.flush()`.
///
/// Inside a running nocterm app prefer
/// `TerminalBinding.instance.terminal.writeClipboardCopy(text)`, which
/// queues the sequence with the next frame instead of writing to stdout
/// mid-frame; this helper is the standalone / raw-output path.
Future<void> copyToClipboard(
  String text, {
  FutureOr<void> Function(String sequence)? write,
  TerminalCapabilities? capabilities,
}) async {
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
    await (write ?? _writeToStdout)(sequence);
  } on Object catch (error) {
    throw TuiClipboardException(
      'Writing the OSC 52 clipboard sequence failed.',
      cause: error,
    );
  }
}

Future<void> _writeToStdout(String sequence) async {
  stdout.write(sequence);
  await stdout.flush();
}
