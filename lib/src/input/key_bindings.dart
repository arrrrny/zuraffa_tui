/// Canonical keyboard defaults + plugin/app override precedence (FR-006).
///
/// [KeyBindings] maps each [KeyAction] to the set of keys that trigger it.
/// Defaults are the same across every Zuraffa TUI:
///   * [KeyAction.quit] — `q` and `Ctrl+C`
///   * [KeyAction.confirm] — `Enter`
///   * [KeyAction.navigateUp] / [navigateDown] / [navigateLeft] / [navigateRight]
///     — arrow keys
///   * [KeyAction.focusNext] / [focusPrevious] — `Tab` / `Shift+Tab`
///
/// Plugins and apps MAY override individual actions via
/// [KeyBindingsBehavior.merge]:
///   * A plugin override **replaces** the default for the overridden action.
///   * An app override **wins** any conflict with a plugin override.
///   * Unoverridden actions retain their defaults.
library;

import 'package:zorphy_annotation/zorphy_annotation.dart';

part 'key_bindings.zorphy.dart';

/// The set of canonical TUI key actions (FR-006).
///
/// Sealed family — every action a Zuraffa TUI ships by default is enumerated
/// here. Apps that need additional domain-specific actions dispatch them via
/// `BuildContext.dispatch(action)` where `action` is a custom enum, but the
/// canonical set stays fixed so cross-app consistency holds (SC-003).
enum KeyAction {
  /// Quit the TUI (default: `q` or `Ctrl+C`).
  quit,

  /// Confirm / activate (default: `Enter`).
  confirm,

  /// Cancel an in-flight async action (default: `Escape`).
  cancel,

  /// Directional navigation — up (default: `ArrowUp`).
  navigateUp,

  /// Directional navigation — down (default: `ArrowDown`).
  navigateDown,

  /// Directional navigation — left (default: `ArrowLeft`).
  navigateLeft,

  /// Directional navigation — right (default: `ArrowRight`).
  navigateRight,

  /// Move focus to the next focusable (default: `Tab`).
  focusNext,

  /// Move focus to the previous focusable (default: `Shift+Tab`).
  focusPrevious,
}

/// A single key binding: a set of keys that trigger one [KeyAction].
///
/// A Zorphy value archetype: equality, `copyWith` and the wire codec are
/// generated from the fields.
@ZorphyValue()
abstract class $KeyBinding {
  const $KeyBinding({required this.action, required this.keys});

  /// The action triggered by any of [keys].
  final KeyAction action;

  /// The keys (logical key identifiers) that trigger [action].
  ///
  /// Identifiers follow the nocterm `LogicalKey` naming convention:
  /// `'q'`, `'Q'`, `'Ctrl+C'`, `'Enter'`, `'Escape'`, `'Tab'`, `'Shift+Tab'`,
  /// `'ArrowUp'`, `'ArrowDown'`, `'ArrowLeft'`, `'ArrowRight'`.
  final Set<String> keys;
}

/// The canonical key bindings table for a Zuraffa TUI.
///
/// A Zorphy value archetype over the per-action key sets: construct via
/// [KeyBindingsBehavior.defaults], [KeyBindingsBehavior.merge], or build
/// manually from a table.
@ZorphyValue()
abstract class $KeyBindings {
  const $KeyBindings({required this.bindings});

  /// The bindings, one entry per action.
  final List<KeyBinding> bindings;
}

/// Behavior of the key-binding archetypes the generator does not emit.
///
/// The Zorphy generator emits the data surface only, so the canonical
/// defaults, the merge precedence and the lookups live here.
extension KeyBindingsBehavior on KeyBindings {
  /// The default canonical key bindings shipped with every Zuraffa TUI.
  ///
  /// Returns the full set defined by FR-006: `q`/`Ctrl+C` quit, `Enter`
  /// confirm, arrow keys navigate, `Tab`/`Shift+Tab` focus, `Escape` cancel.
  static KeyBindings defaults() => const KeyBindings(
    bindings: [
      KeyBinding(action: KeyAction.quit, keys: {'q', 'Ctrl+C'}),
      KeyBinding(action: KeyAction.confirm, keys: {'Enter'}),
      KeyBinding(action: KeyAction.cancel, keys: {'Escape'}),
      KeyBinding(action: KeyAction.navigateUp, keys: {'ArrowUp'}),
      KeyBinding(action: KeyAction.navigateDown, keys: {'ArrowDown'}),
      KeyBinding(action: KeyAction.navigateLeft, keys: {'ArrowLeft'}),
      KeyBinding(action: KeyAction.navigateRight, keys: {'ArrowRight'}),
      KeyBinding(action: KeyAction.focusNext, keys: {'Tab'}),
      KeyBinding(action: KeyAction.focusPrevious, keys: {'Shift+Tab'}),
    ],
  );

  /// Returns the set of keys that trigger [action], or the empty set if no
  /// binding is registered for [action].
  Set<String> keysFor(KeyAction action) {
    for (final binding in bindings) {
      if (binding.action == action) return binding.keys;
    }
    return const {};
  }

  /// Returns the [KeyAction] triggered by [key], or `null` if no binding
  /// matches.
  KeyAction? actionFor(String key) {
    for (final binding in bindings) {
      if (binding.keys.contains(key)) return binding.action;
    }
    return null;
  }

  /// Whether [key] triggers [action].
  bool matches(String key, KeyAction action) => keysFor(action).contains(key);

  /// Merge defaults, plugin overrides, and app overrides (FR-006 precedence).
  ///
  /// Precedence:
  ///   1. [appOverrides] wins any conflict (highest precedence).
  ///   2. [pluginOverrides] replaces the default for the overridden action
  ///      (if no app override exists for the same action).
  ///   3. [defaults] for every unoverridden action (lowest precedence).
  ///
  /// Pass [defaults] explicitly when chaining merges; defaults to
  /// [KeyBindingsBehavior.defaults] when omitted.
  static KeyBindings merge({
    KeyBindings? defaults,
    Map<KeyAction, Set<String>> pluginOverrides = const {},
    Map<KeyAction, Set<String>> appOverrides = const {},
  }) {
    final merged = <KeyAction, Set<String>>{
      for (final binding
          in (defaults ?? KeyBindingsBehavior.defaults()).bindings)
        binding.action: binding.keys,
    };

    // Plugin overrides replace defaults for the same action.
    for (final entry in pluginOverrides.entries) {
      merged[entry.key] = Set<String>.of(entry.value);
    }

    // App overrides win any conflict with plugin overrides.
    for (final entry in appOverrides.entries) {
      merged[entry.key] = Set<String>.of(entry.value);
    }

    return KeyBindings(
      bindings: [
        for (final entry in merged.entries)
          KeyBinding(
            action: entry.key,
            keys: Set<String>.unmodifiable(entry.value),
          ),
      ],
    );
  }
}
