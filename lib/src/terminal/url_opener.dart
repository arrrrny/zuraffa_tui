import 'dart:io';

/// Opens a URL in the platform's default handler (issue #21).
///
/// The interface exists so a TUI (and its tests) can substitute the side
/// effect: [LinkText] takes one, and a fake records the URLs instead of
/// launching a browser.
abstract interface class UrlOpener {
  /// Opens [url] with the platform handler.
  Future<void> open(String url);
}

/// The command that opens [url] on [operatingSystem] (defaults to
/// [Platform.operatingSystem]).
///
/// Returns the full argv, executable first:
///
/// * macOS: `open <url>`
/// * Windows: `explorer.exe <url>` — no shell in between: `cmd /c start`
///   would re-parse `&`, `|`, `^` or `>` inside the URL as command
///   separators, and a URL can come from untrusted rendered content.
/// * everything else (Linux, BSD, …): `xdg-open <url>`
List<String> openerCommand(String url, {String? operatingSystem}) {
  final os = operatingSystem ?? Platform.operatingSystem;
  switch (os) {
    case 'macos':
      return ['open', url];
    case 'windows':
      return ['explorer.exe', url];
    default:
      return ['xdg-open', url];
  }
}

/// The process-backed [UrlOpener] (issue #21).
///
/// [start] is a [ProcessStarter] so tests can observe the exact command
/// without spawning anything; [operatingSystem] pins the platform in tests.
/// The started process is not awaited to exit — an opener may stay alive as
/// long as the application it launched.
class ProcessUrlOpener implements UrlOpener {
  const ProcessUrlOpener({this.operatingSystem, this.start = _startProcess});

  /// Platform override; `null` means [Platform.operatingSystem].
  final String? operatingSystem;

  /// Launches an executable with its arguments.
  final ProcessStarter start;

  @override
  Future<void> open(String url) {
    final scheme = Uri.tryParse(url)?.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw ArgumentError.value(url, 'url', 'only http(s) URLs can be opened');
    }
    final command = openerCommand(url, operatingSystem: operatingSystem);
    return start(command.first, command.sublist(1));
  }
}

/// Launches [executable] with [arguments] and completes once it started.
typedef ProcessStarter = Future<void> Function(
  String executable,
  List<String> arguments,
);

Future<void> _startProcess(String executable, List<String> arguments) async {
  await Process.start(executable, arguments);
}
