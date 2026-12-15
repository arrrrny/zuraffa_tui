import 'dart:io';

import 'package:meta/meta.dart';

/// What the host terminal is known to support for the link / clipboard
/// helpers (issue #21).
///
/// Detection is a heuristic over the process environment — a terminal is
/// identified by what it announces (`TERM_PROGRAM`, `TERM`, `WT_SESSION`,
/// `VTE_VERSION`, tmux / screen markers), never by probing it: an escape
/// sequence probe would need a round trip through the terminal and can hang
/// a non-interactive run. Both flags are `false` when stdout is not a TTY,
/// so piped output never carries control sequences.
///
/// The environment map and the TTY flag are injectable so tests describe the
/// heuristic itself instead of the host they run on.
@immutable
class TerminalCapabilities {
  const TerminalCapabilities({
    required this.hyperlinks,
    required this.clipboard,
  });

  /// Detects the capabilities of the current terminal.
  ///
  /// [environment] defaults to [Platform.environment] and [isTty] to
  /// `stdout.hasTerminal`.
  factory TerminalCapabilities.detect({
    Map<String, String>? environment,
    bool? isTty,
  }) {
    final env = environment ?? Platform.environment;
    final tty = isTty ?? stdout.hasTerminal;
    if (!tty) {
      return const TerminalCapabilities(hyperlinks: false, clipboard: false);
    }
    return TerminalCapabilities(
      hyperlinks: _supportsHyperlinks(env),
      clipboard: _supportsOsc52(env),
    );
  }

  /// Whether the terminal renders OSC 8 hyperlinks.
  final bool hyperlinks;

  /// Whether the terminal accepts OSC 52 clipboard writes.
  final bool clipboard;

  /// Terminals known to render OSC 8 hyperlinks.
  static bool _supportsHyperlinks(Map<String, String> env) {
    final term = env['TERM'] ?? '';
    final termProgram = env['TERM_PROGRAM'] ?? '';

    // Windows Terminal.
    if (env.containsKey('WT_SESSION')) return true;

    const programs = {
      'iTerm.app',
      'WezTerm',
      'vscode',
      'Hyper',
      'ghostty',
      'WarpTerminal',
      'Konsole',
    };
    if (programs.contains(termProgram)) return true;

    // Terminfo names for terminals that implement OSC 8.
    const terms = {
      'kitty',
      'wezterm',
      'foot',
      'alacritty',
      'contour',
      'ghostty',
    };
    if (terms.any(term.contains)) return true;

    // VTE-based terminals (GNOME Terminal, Tilix, …) gained OSC 8 in 0.52.
    final vte = int.tryParse(env['VTE_VERSION'] ?? '');
    if (vte != null && vte >= 5200) return true;

    return false;
  }

  /// Terminals known to accept OSC 52 clipboard writes.
  ///
  /// tmux / screen are included: both forward the sequence when
  /// `set-clipboard` is on, and an SSH session is included because the
  /// clipboard belongs to the terminal on the other end. `Apple_Terminal` is
  /// deliberately absent: Terminal.app implements neither OSC 52 nor OSC 8,
  /// so advertising it would swallow the yank silently instead of raising
  /// the fallback error.
  static bool _supportsOsc52(Map<String, String> env) {
    final term = env['TERM'] ?? '';
    final termProgram = env['TERM_PROGRAM'] ?? '';

    // Terminal.app announces TERM=xterm-256color but implements no OSC 52,
    // so the explicit denial wins over every positive heuristic below.
    if (termProgram == 'Apple_Terminal') return false;
    if (env.containsKey('TMUX') || env.containsKey('STY')) return true;
    if (env.containsKey('WT_SESSION')) return true;
    if (env.containsKey('SSH_CONNECTION') || env.containsKey('SSH_TTY')) {
      return true;
    }

    const programs = {'iTerm.app', 'WezTerm', 'vscode', 'Hyper', 'ghostty'};
    if (programs.contains(termProgram)) return true;

    const terms = {
      'xterm',
      'kitty',
      'wezterm',
      'foot',
      'alacritty',
      'screen',
      'tmux',
      'rxvt',
      'konsole',
    };
    return terms.any(term.contains);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TerminalCapabilities &&
          hyperlinks == other.hyperlinks &&
          clipboard == other.clipboard;

  @override
  int get hashCode => Object.hash(hyperlinks, clipboard);

  @override
  String toString() =>
      'TerminalCapabilities(hyperlinks: $hyperlinks, clipboard: $clipboard)';
}
