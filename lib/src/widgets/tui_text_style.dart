/// Bridges the Zuraffa theme vocabulary to nocterm text styles (issue #9).
///
/// The theme tokens ([TuiColor]) are color-plus-emphasis descriptions; a
/// nocterm [Text] needs a [TextStyle]. Every widget that paints a theme token
/// goes through [tuiTextStyle] so a degraded token (no color under `NO_COLOR`)
/// keeps its emphasis.
library;

import 'package:nocterm/nocterm.dart' as nocterm;

import '../theme/theme.dart';

/// The nocterm text style for [token].
///
/// The foreground / background hex colors are dropped when the token carries
/// none (a theme degraded by [ZuraffaTuiTheme.degrade]), while bold, dim,
/// italic and reverse survive as terminal attributes.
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
/// color paints no color.
nocterm.Color? tuiColor(String hex) {
  var value = hex.trim();
  if (value.startsWith('#')) value = value.substring(1);
  if (value.length == 3) {
    value = value.split('').map((char) => '$char$char').join();
  }
  if (value.length != 6) return null;
  final rgb = int.tryParse(value, radix: 16);
  return rgb == null ? null : nocterm.Color(rgb);
}
