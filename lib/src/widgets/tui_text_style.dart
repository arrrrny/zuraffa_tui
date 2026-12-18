/// Bridges the Zuraffa theme vocabulary to nocterm text styles (issue #9).
///
/// The theme tokens ([TuiColor]) are color-plus-emphasis descriptions; a
/// nocterm [Text] needs a [TextStyle]. Every widget that paints a theme token
/// goes through [tuiTextStyle] so a degraded token (no color under `NO_COLOR`)
/// keeps its emphasis.
library;

import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../theme/theme.dart';

/// The nocterm text style for [token].
///
/// The foreground / background hex colors are dropped when the token carries
/// none (a theme degraded by [ZuraffaTuiTheme.degrade]), while bold, dim,
/// italic and reverse survive as terminal attributes. A [nocterm.TextStyle]
/// carries a single font weight, so a token that is both bold and dim renders
/// bold: bold is the stronger attribute and wins deliberately.
nocterm.TextStyle tuiTextStyle(TuiColor token) => nocterm.TextStyle(
  color: tuiColor(token.fg),
  backgroundColor: tuiColor(token.bg),
  fontWeight: token.bold
      ? nocterm.FontWeight.bold
      : token.dim
      ? nocterm.FontWeight.dim
      : null,
  fontStyle: token.italic ? nocterm.FontStyle.italic : null,
  reverse: token.reverse,
);

/// Parses a `#rrggbb` / `#rgb` color into a nocterm [nocterm.Color].
///
/// Returns `null` for an empty or malformed value, so a theme token with no
/// color paints no color. The grammar itself is [parseHex], shared with the
/// theme's ANSI rendering.
nocterm.Color? tuiColor(String hex) {
  final rgb = parseHex(hex);
  return rgb == null ? null : nocterm.Color(rgb);
}
