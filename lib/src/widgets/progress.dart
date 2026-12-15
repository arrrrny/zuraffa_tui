import 'dart:io';

import 'package:nocterm/nocterm.dart' as nocterm;

import '../terminal/capabilities.dart';
import '../terminal/glyphs.dart';

/// Progress indicator widget for Zuraffa TUIs (FR-004, FR-005).
///
/// Wraps nocterm's [nocterm.ProgressBar] so the ZuraffaTuiTheme's status
/// semantic colors (success / warning / error / info) drive the bar color
/// based on the progress level — apps do not need to pass raw colors.
///
/// The bar glyphs follow the terminal's capabilities (issue #22): the block
/// characters `█`/`░` on a Unicode terminal, `#`/`-` on an ASCII-only one.
/// Pass [capabilities] explicitly in tests; it defaults to
/// [TuiCapabilities.current].
class Progress extends nocterm.StatelessComponent {
  const Progress({
    super.key,
    required this.value,
    this.width = 20,
    this.capabilities,
  }) : assert(value >= 0 && value <= 1, 'value must be in [0, 1]');

  /// The progress value in `[0, 1]`.
  final double value;

  /// The bar width in characters.
  final int width;

  /// The terminal capabilities to render for; detected when `null`.
  final TuiCapabilities? capabilities;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final resolved =
        capabilities ?? TuiCapabilities.detect(Platform.environment);
    final glyphs = TuiGlyphs.forCapabilities(resolved);
    return nocterm.ProgressBar(
      value: value,
      minHeight: 1,
      fillCharacter: glyphs.barFull,
      emptyCharacter: glyphs.barEmpty,
    );
  }
}
