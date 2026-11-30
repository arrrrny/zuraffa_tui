Every Zuraffa TUI shares one canonical keyboard vocabulary, and every app is free to reshape it without forking the framework. This page documents the two mechanisms that make that possible: the sealed **`KeyAction`** family that enumerates the actions a TUI ships with, and the **`KeyBindings.merge`** precedence chain that resolves conflicts between framework defaults, plugin overrides, and app overrides. The contract is defined by FR-006 (canonical defaults with override precedence) and SC-003 (cross-app consistency), and it is verified end-to-end by the input unit tests and the conformance suite.

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L1-L15), [key_bindings_test.dart](test/src/input/key_bindings_test.dart#L5-L6)

## The Canonical Action Vocabulary

The system begins from first principles: rather than scattering raw key strings across widgets, Zuraffa names a **fixed, sealed set of actions** and maps each action to the keys that trigger it. `KeyAction` is a plain `enum` with nine members, and the source is explicit that this family stays closed so that cross-app consistency (SC-003) holds — apps needing domain-specific actions dispatch a custom enum through the build context instead of extending this one. Each action carries a documented default, and together they cover the full lifecycle of a terminal interaction: quitting, confirming, cancelling, four-way navigation, and forward/backward focus movement.

| `KeyAction` | Default key(s) | Purpose |
|---|---|---|
| `quit` | `q`, `Ctrl+C` | Terminate the TUI |
| `confirm` | `Enter` | Confirm / activate |
| `cancel` | `Escape` | Cancel an in-flight async action |
| `navigateUp` | `ArrowUp` | Directional navigation |
| `navigateDown` | `ArrowDown` | Directional navigation |
| `navigateLeft` | `ArrowLeft` | Directional navigation |
| `navigateRight` | `ArrowRight` | Directional navigation |
| `focusNext` | `Tab` | Advance focus |
| `focusPrevious` | `Shift+Tab` | Retreat focus |

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L19-L52)

## From Action to Key: The Binding Table

A single **`KeyBinding`** pairs one `KeyAction` with a `Set<String>` of logical key identifiers, following the nocterm `LogicalKey` naming convention (`'q'`, `'Ctrl+C'`, `'ArrowUp'`, and so on). The full table is the **`KeyBindings`** class, an immutable wrapper around a `Map<KeyAction, Set<String>>`. Three query methods form the read surface: `keysFor` returns the set bound to an action (empty if none), `actionFor` reverse-looks-up the action for a raw key (or `null`), and `matches` is the workhorse predicate that answers "does this key trigger this action?" Value equality is structural — two tables are equal when every action maps to the same key set, regardless of insertion order — which makes bindings safe to compare in tests and to use as stable configuration values.

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L54-L125), [key_bindings.dart](lib/src/input/key_bindings.dart#L158-L185)

## The Override Precedence Chain

The heart of this page is `KeyBindings.merge`, the factory that layers three tiers of configuration into one resolved table. The precedence is strict and total: **app overrides win any conflict**, plugin overrides **replace** the default for the actions they touch, and every unoverridden action **retains its default**. The implementation makes this ordering concrete — it copies the base table, applies plugin overrides on top, then applies app overrides last so they overwrite anything beneath them, finally freezing the result with `Map.unmodifiable`.

The diagram below traces a keystroke from the physical key through the resolved table, showing where each precedence tier enters the decision.

```mermaid
flowchart TD
    A["Physical key<br/>e.g. 'Q'"] --> B{"Resolved KeyBindings<br/>table lookup"}
    B --> C["App override<br/>(highest precedence)"]
    B --> D["Plugin override<br/>(replaces default)"]
    B --> E["Framework default<br/>(lowest precedence)"]
    C --> F["KeyAction or null"]
    D --> F
    E --> F
    F --> G["matches / actionFor<br/>dispatch decision"]
```

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L127-L156)

The merge signature accepts three named inputs, and the `defaults` parameter exists so merges can be chained — pass an already-merged table as the base for a subsequent merge rather than always restarting from `KeyBindings.defaults`.

| Parameter | Role | Precedence |
|---|---|---|
| `defaults` | Base table; defaults to `KeyBindings.defaults()` when omitted | Lowest |
| `pluginOverrides` | Replaces the default for each listed action | Middle |
| `appOverrides` | Wins any conflict with plugin or default | Highest |

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L137-L156)

## Behavior Under Conflict: Verified Cases

The precedence rules are not merely documented — they are pinned by unit tests that exercise each tier in isolation and in combination. A plugin override of `quit` to `x` fully **replaces** the default, so both `q` and `Ctrl+C` stop matching; adding an app override of `quit` to `y` then makes `y` win while `x` is discarded; and crucially, actions that no one overrode (`confirm`, navigation, focus) keep their defaults untouched. A further test confirms that plugin and app can override **different** actions independently, and that two merges with identical overrides are equal with matching hash codes.

| Scenario | Input | Expected result |
|---|---|---|
| Plugin replaces default | plugin `quit → {x}` | `q` false, `Ctrl+C` false, `x` true |
| App beats plugin | plugin `quit → {x}`, app `quit → {y}` | `x` false, `y` true |
| Untouched keeps default | only `quit` overridden | `Enter`, arrows, `Tab` still match |
| Independent overrides | plugin `confirm → {space}`, app `quit → {Q}` | both apply; defaults elsewhere intact |

Sources: [key_bindings_test.dart](test/src/input/key_bindings_test.dart#L55-L144)

## Wiring Precedence into the Runtime

Precedence only matters if the resolved table reaches the running app. `ZuraffaTui.run` accepts an optional `keys` parameter and resolves it with `keys ?? KeyBindings.defaults()`, then threads the resolved `KeyBindings` into the internal `_ZuraffaTuiRoot` alongside the DI container and theme. This means an app that wants custom keys constructs a merged table once and hands it to `run`; the framework never second-guesses the resolution. The conformance suite verifies the cross-app consequence of this design: two TUIs booted with different `keys` tables honor their own bindings (`Q` quits one, `q` quits the other) while both still share the untouched defaults for `confirm` and focus.

One accuracy note for the implementer: the runtime's documentation refers to descendants resolving `KeyBindings.of(context)` from an `InheritedTuiSession`, but the current `_ZuraffaTuiRoot.build` mounts the child through a plain `nocterm.Builder` and no concrete `KeyBindings.of` accessor or `InheritedTuiSession` type is present in the source yet — treat the context-accessor path as documented intent rather than a shipped API when wiring your own screens.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L101), [conformance_test.dart](test/src/conformance_test.dart#L84-L105)

## Applying This in Your App

To customize keys, build a merged table and pass it to the runtime — a single app override is enough to remap one action while everything else stays canonical. The pattern below remaps `quit` to uppercase `Q` for an app while leaving all other actions at their defaults.

```dart
final keys = KeyBindings.merge(
  appOverrides: {
    KeyAction.quit: {'Q'},
  },
);

await ZuraffaTui.run(
  MyRootScreen(),
  di: myContainer,
  keys: keys,
);
```

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L137-L156), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75)

## Where to Go Next

The override-precedence idea recurs across the framework's configuration surface. For the parallel story on visual configuration — where a shared theme is applied uniformly and per-app themes override it — read [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary). To understand how key events are actually delivered to a focused screen after the table resolves them, continue with [Focus Management and Key Event Routing](10-focus-management-and-key-event-routing). And for the full set of consistency guarantees these bindings satisfy, see [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests).