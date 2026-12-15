import 'terminal_capabilities.dart';

/// OSC 8 hyperlink rendering (issue #21).
///
/// The sequence wraps [text] in an open / close pair:
///
/// ```
/// ESC ] 8 ; ; <url> ST <text> ESC ] 8 ; ; ST
/// ```
///
/// `ST` is the string terminator (`ESC \`). The empty parameters before the
/// URL are the (unused) link id and the URL itself, per the OSC 8 spec.

const String _osc = '\x1b]';
const String _st = '\x1b\\';

/// Control characters an OSC payload must never carry: C0, DEL and C1.
///
/// C1 matters even though UTF-8 terminals do not interpret it: U+009C is the
/// 8-bit form of `ST`, so on a terminal not in UTF-8 mode it terminates the
/// sequence early.
final RegExp _controlCharacters = RegExp(r'[\x00-\x1f\x7f-\x9f]');

/// Renders [text] as an OSC 8 hyperlink to [url] when the terminal supports
/// hyperlinks, and returns the URL as plain text otherwise.
///
/// [capabilities] defaults to [TerminalCapabilities.detect]. Control
/// characters are stripped from both the URL and the text first, so a URL
/// cannot terminate the sequence early and inject an OSC of its own.
String osc8(String url, String text, {TerminalCapabilities? capabilities}) {
  final caps = capabilities ?? TerminalCapabilities.detect();
  final safeUrl = url.replaceAll(_controlCharacters, '');
  if (!caps.hyperlinks) return safeUrl;
  final safeText = text.replaceAll(_controlCharacters, '');
  return '$_osc'
      '8;;$safeUrl$_st$safeText$_osc'
      '8;;$_st';
}
