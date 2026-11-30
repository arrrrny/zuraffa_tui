Your screen from [Rendering Your First Screen](3-rendering-your-first-screen) draws a static picture — it renders once and never changes. This page makes it **interactive**. You will convert an immutable `Screen` into a **`StatefulScreen`**, hold mutable data in a **`TuiScreenState`**, re-render on demand with **`setState`**, and react to the keyboard through the **`onKey`** hook. By the end you will have a counter you can increment by pressing a key, verified without a real terminal. The mechanism is deliberately small: Zuraffa adapts nocterm's stateful component model so you write a familiar `setState(() { ... })` contract without ever importing nocterm directly.

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L1-L13), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26)

## The Mental Model: Configuration vs. State
Every stateful screen is a pair of classes with a strict division of labor. The **`StatefulScreen`** subclass is the *immutable configuration* — it never changes and is cheap to construct. The **`TuiScreenState`** subclass holds the *mutable state* and declares the UI. When state mutates, you call `setState` and the framework re-runs only the affected view. This mirrors the split you already know from `Screen` (a thin `StatelessComponent` adapter), but adds a second, stateful half.

```mermaid
flowchart TD
    A["StatefulScreen<br/>(immutable config)"] -->|"createState()"| B["TuiScreenState<br/>(mutable state)"]
    B -->|"buildScreen()"| C["Component tree"]
    B -->|"onKey(event)"| D{"state changed?"}
    D -- "yes" --> E["setState(() {})"]
    E -->|"re-render"| C
    B -. "build() wraps tree in" .-> F["Focusable<br/>(routes key events)"]
    F -->|"delivers"| B
```

The `StatefulScreen` base extends nocterm's `StatefulComponent`, and `TuiScreenState` extends nocterm's `State`, but both are re-exported from the single Zuraffa barrel — so `nocterm` stays hidden behind the stable Zuraffa surface, exactly as it was for stateless screens.

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L56), [component.dart](lib/src/core/component.dart#L21-L23)

## Step 1 — Convert Your Screen to a StatefulScreen
Change the base class from `Screen` to `StatefulScreen` and add a `createState` method that returns your state object. The one required signature change: you now implement **`buildScreen`** instead of `build`. The base class keeps `build` for you — it wraps your `buildScreen` output in a `Focusable` so the screen automatically receives keyboard events (more on that in Step 3).

| Before (static `Screen`) | After (interactive `StatefulScreen`) |
| --- | --- |
| `class GreetingScreen extends Screen` | `class CounterScreen extends StatefulScreen` |
| Override `build(context)` | Override `createState()` **and** `buildScreen(context)` |
| No state object | A paired `_CounterState extends TuiScreenState` |
| Renders once | Re-renders on `setState` |

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

class CounterScreen extends StatefulScreen {
  const CounterScreen();

  @override
  TuiScreenState<CounterScreen> createState() => _CounterState();
}
```

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L48), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L52-L57)

## Step 2 — Hold Mutable State and Re-render with setState
The state class holds your changing data as plain fields — here an `int _count` starting at `0`. You declare the UI in `buildScreen`, interpolating the field into a `Text` node. The re-render contract is the heart of the model: **whenever you mutate state, wrap the mutation in `setState(() { ... })`**. The framework then schedules a re-render of the affected view; you never call `build` yourself.

```dart
class _CounterState extends TuiScreenState<CounterScreen> {
  int _count = 0;

  @override
  nocterm.Component buildScreen(nocterm.BuildContext context) {
    return nocterm.Center(
      child: nocterm.Column(
        children: [
          nocterm.Text('count: $_count'),
          const nocterm.Text('press j to increment'),
        ],
      ),
    );
  }
}
```

A key guarantee, verified in the test suite: `setState` invalidates **only the affected view** and preserves unrelated content. After an increment, both the changed `count:` line and the static `press j to increment` label are present in the rendered output — the framework does not blank the whole screen and redraw from scratch.

Sources: [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L59-L72), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L30-L48)

## Step 3 — React to the Keyboard with onKey
Override **`onKey`** in your state class to handle keyboard events. Each event is a `nocterm.KeyboardEvent` carrying a `logicalKey`; you compare it against a `LogicalKey` value and mutate state, then call `setState`. In the counter, pressing `j` increments the count:

```dart
@override
void onKey(nocterm.KeyboardEvent event) {
  if (event.logicalKey == nocterm.LogicalKey.fromCharacter('j')) {
    _count++;
    setState(() {});
  }
}
```

You get this hook for free because the base `build` wraps your tree in a **`Focusable`** marked `focused: true`. That wrapper is the single injection point that routes key events to `onKey` without you wiring focus yourself. It deliberately returns `false` from its key handler so that events you do *not* consume bubble up to parent focusables (for example, a `Navigator`'s back handling). The default `onKey` does nothing — you only override what you care about.

```mermaid
flowchart LR
    A["Key pressed"] --> B["Focusable wrapper<br/>(focused: true)"]
    B --> C["onKey(event)"]
    C --> D{"event.logicalKey<br/>matches?"}
    D -- "yes" --> E["mutate state + setState"]
    D -- "no / unhandled" --> F["return false<br/>→ bubble to parent"]
```

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L57-L83), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L74-L81)

## Step 4 — Understand the Canonical Key Bindings
Beyond reacting to raw keys in `onKey`, every Zuraffa TUI ships a **canonical `KeyBindings` table** that maps each `KeyAction` to the keys that trigger it. This is what keeps behavior consistent across apps. `ZuraffaTui.run` resolves `KeyBindings.defaults()` when you pass no `keys` argument, so the defaults are already active in your app.

| `KeyAction` | Default keys |
| --- | --- |
| `quit` | `q`, `Ctrl+C` |
| `confirm` | `Enter` |
| `cancel` | `Escape` |
| `navigateUp` / `navigateDown` | `ArrowUp` / `ArrowDown` |
| `navigateLeft` / `navigateRight` | `ArrowLeft` / `ArrowRight` |
| `focusNext` / `focusPrevious` | `Tab` / `Shift+Tab` |

You query the table programmatically: `matches(key, action)` tests whether a key triggers an action, `actionFor(key)` returns the action a key maps to (or `null`), and `keysFor(action)` returns the set bound to an action. To customize, use `KeyBindings.merge`, which layers **app overrides over plugin overrides over defaults** — an app override wins any conflict, a plugin override replaces the default for its action, and every unoverridden action keeps its default. The full precedence rules and override scenarios are covered in [Key Actions and Override Precedence](15-key-actions-and-override-precedence).

Sources: [key_bindings.dart](lib/src/input/key_bindings.dart#L25-L52), [key_bindings.dart](lib/src/input/key_bindings.dart#L98-L125), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L55-L57)

## Step 5 — Test State and Input Without a Terminal
You do not need a real TTY to prove your screen reacts. The test suite mounts the screen in nocterm's in-memory `NoctermTester`, sends a key with `sendKey`, and reads back the rendered text. This is the same fast feedback loop you used for static screens in [Rendering Your First Screen](3-rendering-your-first-screen), extended with key injection.

```dart
final tester = await nocterm.NoctermTester.create(
  size: const nocterm.Size(40, 5),
);
addTearDown(tester.dispose);

await tester.pumpComponent(const CounterScreen());
await tester.pump();

expect(tester.terminalState.getText(), contains('count: 0'));

await tester.sendKey(nocterm.LogicalKey.fromCharacter('j')!);
expect(tester.terminalState.getText(), contains('count: 1'));
```

The flow is: `pumpComponent` mounts the tree, `pump` commits the initial frame, `sendKey` delivers a keyboard event that drives `onKey` → `setState`, and the next `getText` reflects the re-rendered value. Size the virtual terminal large enough that nothing clips.

Sources: [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L7-L28), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L37-L47)

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Screen renders but never updates | Mutated a field without calling `setState` | Wrap the mutation in `setState(() { ... })` |
| `onKey` never fires | Overrode `build` instead of `buildScreen` | Override `buildScreen`; the base `build` supplies the `Focusable` |
| Key event does nothing / wrong key | `logicalKey` comparison mismatch | Compare against `nocterm.LogicalKey.fromCharacter('j')`, not a raw string |
| Unrelated content disappears on update | Expecting a full redraw | Rely on the contract: only the affected view is invalidated |
| `nocterm.*` unresolved in app code | Importing nocterm directly | Import `package:zuraffa_tui/zuraffa_tui.dart` |
| Test sees stale text after `sendKey` | Frame not committed | Call `await tester.pump()` after sending the key |

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L64-L83), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L19-L27), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26)

## Where to Go Next
You now have a screen that holds state and responds to the keyboard. Continue building the foundation with [Installation and the Mono-Version Policy](5-installation-and-the-mono-version-policy) to lock in your toolchain, or go deeper on input with [Focus Management and Key Event Routing](10-focus-management-and-key-event-routing) and [Key Actions and Override Precedence](15-key-actions-and-override-precedence). To see how stateful screens get their data, follow the data-flow pages: [Dependency Injection Resolution](11-dependency-injection-resolution) and [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model).