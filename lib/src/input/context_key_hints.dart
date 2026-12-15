/// The effective key hints for the footer (issue #9).
///
/// A screen binds its keys on one scope and an overlay pushes another on top.
/// [ContextKeyHints] merges the two with the overlay's precedence, so a
/// [KeyHintBar] fed from it always shows the keys that actually work right
/// now instead of the screen's stale map.
library;

import 'package:meta/meta.dart';

import '../widgets/key_hint_bar.dart';
import 'key_map.dart';

/// Merges a screen's key bindings with the active overlay's (issue #9).
///
/// Both layers are `key sequence → action` maps (the shape of
/// [KeyMap.bindingsFor]); [labels] turns an action into its display text. The
/// overlay is the more specific scope: its entries come first and a sequence
/// it binds shadows the screen's binding of the same sequence.
@immutable
class ContextKeyHints {
  const ContextKeyHints({
    this.screen = const {},
    this.overlay = const {},
    this.labels = const {},
  });

  /// The hints of [keyMap]'s active scopes, split into the overlay layer and
  /// the screen layer, in [KeyMap.hints] precedence order (a sequence bound in
  /// several scopes keeps the action of the most specific one).
  factory ContextKeyHints.fromKeyMap(
    KeyMap keyMap, {
    Map<String, String> labels = const {},
  }) {
    final screen = <String, String>{};
    final overlay = <String, String>{};
    for (final hint in keyMap.hints()) {
      final target = hint.scope is OverlayKeyScope ? overlay : screen;
      target.putIfAbsent(hint.sequence, () => hint.action);
    }
    return ContextKeyHints(screen: screen, overlay: overlay, labels: labels);
  }

  /// The bindings of the screen underneath, key sequence to action.
  final Map<String, String> screen;

  /// The bindings of the active overlay, key sequence to action.
  final Map<String, String> overlay;

  /// Display text per action; an action without a label shows as itself.
  final Map<String, String> labels;

  /// The effective `(keys, label)` pairs, overlay first.
  ///
  /// Within a layer the map's iteration order is kept; a sequence bound in
  /// both layers appears once, with the overlay's action.
  List<KeyHintEntry> entries() {
    final seen = <String>{};
    final entries = <KeyHintEntry>[];
    for (final bindings in <Map<String, String>>[overlay, screen]) {
      for (final binding in bindings.entries) {
        if (!seen.add(binding.key)) continue;
        entries.add(
          KeyHintEntry(binding.key, labels[binding.value] ?? binding.value),
        );
      }
    }
    return List<KeyHintEntry>.unmodifiable(entries);
  }
}
