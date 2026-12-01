Zuraffa TUI ships **no focus engine of its own**. What it ships instead is a *routing contract* — a single documented seam where a keystroke becomes application behavior — plus a canonical key vocabulary that describes what each key is supposed to mean. This page explains how a key travels from the terminal to your `onKey` handler, who wins when several widgets want the same key, how the framework's screen-level hook differs from the hand-rolled pane focus used by the theater replay UI, and where the `KeyBindings` table sits relative to all of that. The scope is deliberately narrow: widget inventory lives in [Widget Library Overview](16-widget-library-overview), override *precedence* as a theme-and-keys policy is expanded in [Key Actions and Override Precedence](15-key-actions-and-override-precedence), and the boot sequence that installs the root component is covered in [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle).

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L55-L83), [key_bindings.dart](lib/src/input/key_bindings.dart#L1-L15), [widgets.dart](lib/src/widgets/widgets.dart#L21-L27)

## Two Routing Models, One Codebase

Every keystroke in a Zuraffa TUI is ultimately delivered by the nocterm engine, but the codebase contains **two distinct focus-management styles**, and understanding which one you are looking at is the single most useful piece of context on this page. The framework path is the one you inherit for free: `TuiScreenState` unconditionally wraps your tree in a `Focusable` marked `focused: true`, so your screen is always the focus owner and your `onKey` override is always called. The standalone path is the one the theater screen uses: it extends `nocterm.StatefulComponent` directly, installs its own `Focusable` with an explicit `onKeyEvent` handler, and models focus as a mutable boolean that the handler itself flips.

```mermaid
flowchart TD
    A["Terminal bytes"] --> B["nocterm keyboard parser<br/>KeyboardEvent(logicalKey, character, modifiers)"]
    B --> C["TerminalBinding._routeKeyboardEvent"]
    C --> D{"Element is BlockFocus<br/>and blocking?"}
    D -- yes --> E["Swallow event — return true"]
    D -- no --> F["Walk children depth-first"]
    F --> G{"Any descendant<br/>returned true?"}
    G -- yes --> H["Stop — event absorbed"]
    G -- no --> I{"Element is FocusableElement<br/>with focused == true?"}
    I -- no --> J["Return false — bubble to ancestor"]
    I -- yes --> K["onKeyEvent(event)"]
    K --> L{"Return value"}
    L -- true --> H
    L -- false --> J
```

Read the diagram bottom-up as a **precedence ladder**: descendants outrank ancestors, and a `Focusable` only gets a look at the event when nothing below it claimed the key. The engine's dispatch is a depth-first walk from the root element in which children are visited before the parent, and the `focused` flag is a gate rather than a routing target — there is no global "focused element" registry in nocterm 0.9.0 (verified in `~/.pub-cache/hosted/pub.dev/nocterm-0.9.0/lib/src/binding/terminal_binding.dart`, `_dispatchKeyToElement`). The Zuraffa layer depends on exactly this contract; the comment in `TuiScreenState.build` states it from the app's side, promising that unhandled events "bubble up to parent Focusables (Navigator back handling, etc.)".

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L64-L77), [theater_screen.dart](lib/src/theater/theater_screen.dart#L76-L114), [navigation_test.dart](test/src/widgets/navigation_test.dart#L22-L45)

## The Return-Value Contract

Routing in this system is decided by a single `bool`. `true` means *consumed* and the walk stops; `false` means *not mine* and the event continues to the next candidate. Because `TuiScreenState` hardcodes `return false` after calling `onKey`, the screen-level hook is an **observer, not a gate** — it sees everything that reaches it, and it never prevents an ancestor from also reacting.

| Return value | Engine behavior | What you should use it for |
| --- | --- | --- |
| `true` | Event is absorbed; no ancestor sees it | A key your screen owns completely (`Tab` pane switch, `Enter` activation, overlay dismissal) |
| `false` | Event bubbles to the next candidate up the tree | Keys you want a parent route, `Navigator`, or the app shell to interpret (`Escape` back, `Ctrl+C` quit) |

The theater handler is the clearest worked example of the contract in the repository, because it uses both branches deliberately: `Escape` returns `false` while the right pane is already on the timeline so that back-navigation semantics remain available to whatever wraps the screen, but returns `true` when it actually changed the pane mode. The screen's own doc comment describes the same split from the framework side — "Return `true` from a wrapping `Focusable` to absorb the event; here the screen just observes."

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L447-L499), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L57-L77)

## The Screen-Level Focus Hook

`TuiScreenState` is where Zuraffa spends its entire focus budget: one `build` override that the framework seals, and one `buildScreen` seam that subclasses implement. The wrapper is a plain `nocterm.Focusable` with `focused: true` and an `onKeyEvent` closure that forwards to `onKey` and then returns `false`. Nothing about focus is configurable here — there is no `focused` field, no focus-request API, and no focus traversal — which is precisely the point: the framework guarantees your screen is reachable, and leaves *what to do with a key* to you.

```mermaid
classDiagram
    class TuiScreenState {
        +onKey(KeyboardEvent) void
        +build(BuildContext) Component
        +buildScreen(BuildContext) Component
    }
    class Focusable {
        +bool focused
        +KeyEventHandler onKeyEvent
        +Component child
    }
    class YourScreenState {
        +int cursor
        +onKey(KeyboardEvent)
        +buildScreen(BuildContext)
    }

    TuiScreenState <|-- YourScreenState
    TuiScreenState ..> Focusable : build() wraps
    Focusable ..> YourScreenState : onKeyEvent calls onKey
```

Two consequences follow directly from this shape, and both surprise developers coming from GUI toolkits. First, **your `onKey` runs after your children have had their chance**: a focused `TextField` or a keyboard-scrollable list inside `buildScreen` will absorb arrow keys and `Enter` before the screen-level hook is consulted. Second, because the wrapper always returns `false`, `onKey` cannot be used to *block* a key from reaching an outer route — if you need that, you must return `true` from your own inner `Focusable` inside `buildScreen`, which is the documented extension point. Overriding `build` instead of `buildScreen` removes the hook entirely and is the most common way to lose keyboard input in a Zuraffa screen.

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L83), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L59-L81)

## Manual Focus: The Theater Reference Implementation

`TheaterScreen` is a three-pane replay UI that must route the same arrow keys to two different lists, so it implements focus as **explicit state** rather than relying on the engine. A single field, `bool _focusLeft = true`, records which pane owns the arrows; `Tab` inverts it; `ArrowLeft` and `ArrowRight` set it directly; and every branch that changes it calls `_rerender()` before returning `true`. The screen never creates a second `Focusable` per pane — there is exactly one focus owner (the whole screen), and the pane distinction is application-level bookkeeping.

| Key | Condition | Effect | Returns |
| --- | --- | --- | --- |
| any | `_verdictOpen` | Close the classifier overlay (modal: any key dismisses) | `true` |
| `q` | — | `nocterm.shutdownApp()` | `true` |
| `Tab` | — | Invert `_focusLeft` (behaviors ⇄ timeline) | `true` |
| `?` | — | Open the classifier verdict for the left-pane selection | `true` |
| `Escape` / `Backspace` | mode ≠ timeline | Reset right pane to timeline | `true` |
| `Escape` / `Backspace` | mode == timeline | Nothing to undo — let it bubble | `false` |
| `Enter` | — | Activate the focused pane's selection | `true` |
| `ArrowUp` / `ArrowDown` | — | Move the focused pane's selection, clamped | `true` |
| `ArrowLeft` | `!_focusLeft` | Focus the left pane | `true` |
| `ArrowRight` | `_focusLeft` | Focus the right pane | `true` |
| anything else | — | Unrouted | `false` |

Focus is also **rendered**, not just tracked, which is what makes the model honest rather than implicit. The status bar prints the focused pane name (`sel: A2 (behaviors)`), and the timeline row highlight is gated on `!_focusLeft` so the right pane only paints a selection while it actually owns the keys. The corresponding tests assert exactly these strings, which means a regression in focus bookkeeping fails visibly instead of silently mis-routing arrows.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L47-L70), [theater_screen.dart](lib/src/theater/theater_screen.dart#L134-L156), [theater_screen.dart](lib/src/theater/theater_screen.dart#L270-L292), [theater_screen.dart](lib/src/theater/theater_screen.dart#L447-L559), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L172-L275)

## KeyBindings: Canonical Vocabulary and Merge Precedence

`KeyBindings` answers a different question from the routing path: not *who receives this key* but *what this key is supposed to mean* across every Zuraffa TUI. It is an immutable `Map<KeyAction, Set<String>>` keyed by a sealed nine-value enum, with string identifiers (`'q'`, `'Ctrl+C'`, `'Enter'`, `'Tab'`, `'Shift+Tab'`, `'ArrowUp'`…) rather than nocterm `LogicalKey` constants. Lookups are symmetric — `keysFor(action)`, `actionFor(key)`, and `matches(key, action)` — and `actionFor` returns `null` for anything unmapped.

| `KeyAction` | Default keys | Meaning |
| --- | --- | --- |
| `quit` | `q`, `Ctrl+C` | Terminate the TUI |
| `confirm` | `Enter` | Activate the current selection |
| `cancel` | `Escape` | Cancel an in-flight async action |
| `navigateUp` / `navigateDown` | `ArrowUp` / `ArrowDown` | Vertical movement |
| `navigateLeft` / `navigateRight` | `ArrowLeft` / `ArrowRight` | Horizontal movement |
| `focusNext` / `focusPrevious` | `Tab` / `Shift+Tab` | Move focus to the next / previous focusable |

`KeyBindings.merge` is a three-tier ladder, applied in order: **app overrides** replace anything above them, **plugin overrides** replace the default for the actions they name, and **defaults** survive for every action nobody overrode. An override replaces the whole key *set* for that action — it does not add to it — so a plugin that maps `quit` to `{'x'}` genuinely disables `q` and `Ctrl+C`, a behavior the tests assert explicitly.

```mermaid
flowchart LR
    D["KeyBindings.defaults()<br/>lowest precedence"] --> M["merge()"]
    P["pluginOverrides<br/>replaces per action"] --> M
    A["appOverrides<br/>wins any conflict"] --> M
    M --> R["Immutable KeyBindings<br/>Map.unmodifiable"]
```

One architectural caveat must be stated plainly, because it determines what you can and cannot rely on. `ZuraffaTui.run` accepts `keys`, resolves it to `KeyBindings.defaults()` when omitted, and passes it into the internal root component — but that root's `build` returns only `nocterm.Builder(builder: (context) => child)`, and **no code in this repository translates a `KeyBindings` entry into a `LogicalKey` comparison or consults the table during dispatch**. In practice the table is a *declarative conformance artifact* — asserted by the cross-app conformance test and available to app code — while actual routing compares `event.logicalKey` against nocterm constants directly. Note also that `theaterCommand` calls `nocterm.runApp` on the theater screen itself, bypassing `ZuraffaTui.run` and therefore never seeing a `KeyBindings` instance at all.

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L25-L52), [key_bindings.dart](lib/src/input/key_bindings.dart#L98-L156), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L101), [theater_command.dart](lib/src/theater/theater_command.dart#L165-L169), [key_bindings_test.dart](test/src/input/key_bindings_test.dart#L55-L128), [conformance_test.dart](test/src/conformance_test.dart#L61-L109)

## Focus Behavior of the Widgets You Nest

Because routing is descendant-first, the widgets you place inside `buildScreen` silently shape your key map. The interactive widgets are re-exported straight from nocterm through the Zuraffa barrel — `Focusable`, `FocusScope`, `Navigator`, `TextField`, `ListView` — so their focus semantics are upstream semantics, insulated behind one import line.

| Widget | Focus / key behavior that affects routing |
| --- | --- |
| `Focusable` | Handles keys only while `focused == true`; its return value decides absorption |
| `FocusScope(blocking: true)` | Wraps the subtree so the engine blocks every key from reaching children — the modal primitive |
| `TextField` | Consumes characters and plain `Enter`, deliberately **does not** consume `Tab`/`Shift+Tab` (left to bubble for focus navigation), and lets `Ctrl+C` bubble so the app can quit |
| `ListView` / `Scrollable` | Arrow keys, Page Up/Down, Home/End scroll the viewport only when `keyboardScrollable: true`, which defaults to `false` — the default list is inert and passes arrows through |
| `Navigator` | Routes keys to the top route; the engine special-cases its render theater so background routes do not receive input |

The `keyboardScrollable` default is the detail most worth memorizing: a `ListView` inside a screen will not steal your arrow keys unless you opted in, which is why the theater's right pane can rely on `ArrowDown` reaching `_onKey`. Conversely, turning it on inside a screen means the list absorbs arrows before your `onKey` ever runs. For modal overlays, `FocusScope(blocking: true)` is the declarative equivalent of the theater's manual `_verdictOpen` short-circuit.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34), [scrollable.dart](lib/src/widgets/scrollable.dart#L7-L22), [navigation_test.dart](test/src/widgets/navigation_test.dart#L47-L71), [theater_screen.dart](lib/src/theater/theater_screen.dart#L447-L452)

## Testing Routing Without a Terminal

Routing is tested by pushing synthetic `KeyboardEvent`s through the engine's test binding and asserting on rendered text, which means focus regressions surface as *content* regressions. `NoctermTester` exposes `sendKey(LogicalKey…)` plus named helpers (`sendTab`, `sendEnter`, `sendEscape`, `sendArrowUp/Down/Left/Right`), each of which pumps a frame so the re-render triggered by your handler is visible before you assert. The canonical pattern is a stateful screen whose `onKey` mutates a counter and calls `setState`, followed by an assertion that the new value reached the terminal buffer.

The theater's `A4b` test is the reference for multi-pane focus: it walks the full contract in one pass — initial `sel: A1 (behaviors)`, `ArrowDown` to `A2`, `Enter` to open a receipt, `Escape` back to the timeline, `Tab` to hand focus to the right pane (asserting the `'(timeline)'` hint), `ArrowLeft`/`ArrowRight` to move focus back and forth, and `?` to confirm the overlay follows the *left* pane's selection. One honest limitation is documented in the navigation tests: `Navigator` push/pop and `FocusScope` cycling are verified structurally rather than through simulated keys, because the test binding's focus routing depends on nocterm `TerminalBinding` internals that v1 verification deliberately does not exercise.

Sources: [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L7-L28), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L141-L275), [navigation_test.dart](test/src/widgets/navigation_test.dart#L22-L71), [list_view_test.dart](test/src/widgets/list_view_test.dart#L46-L72)

## Troubleshooting Focus and Key Problems

| Symptom | Most likely cause | Resolution |
| --- | --- | --- |
| `onKey` never fires at all | `build` was overridden instead of `buildScreen`, removing the injected `Focusable` | Rename the override to `buildScreen` and let the base `build` wrap it |
| Arrows or `Enter` never reach `onKey` | A descendant (`TextField`, `keyboardScrollable` list) absorbed them first | Handle the key in the child, or disable `keyboardScrollable` |
| Two handlers react to the same key | Your handler returned `false` and the event bubbled | Return `true` for keys your screen owns |
| `Escape` cannot go "back" | A handler above yours already consumed it, or `FocusScope(blocking: true)` swallowed the subtree | Return `false` for `Escape`, or scope the blocking wrapper to the modal only |
| `Tab` appears to do nothing | Nothing in nocterm 0.9.0 implements focus *traversal*; `focusNext`/`focusPrevious` are vocabulary only | Implement pane/widget focus yourself, as `TheaterScreen` does with `_focusLeft` |
| Keys behave differently under `zfa tdd theater` | The theater bypasses `ZuraffaTui.run` and hardcodes `LogicalKey` comparisons | Treat theater keys as a fixed contract, not as your app's `KeyBindings` |

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L64-L83), [key_bindings.dart](lib/src/input/key_bindings.dart#L47-L51), [theater_screen.dart](lib/src/theater/theater_screen.dart#L458-L462), [theater_command.dart](lib/src/theater/theater_command.dart#L163-L169)

## Where to Go Next

Having read this page you know the routing contract, the two focus models, and the status of the key table; the natural continuation is the abstraction that installs the hook — [Declarative and Stateful Screens](9-declarative-and-stateful-screens) — followed by the policy view of the same table in [Key Actions and Override Precedence](15-key-actions-and-override-precedence). If your focus problem is really a *layout* problem (a pane that renders but never receives input), read [Terminal Resize Handling](19-terminal-resize-handling) next, and for the full widget surface that participates in routing, see [Widget Library Overview](16-widget-library-overview).