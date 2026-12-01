Zuraffa TUI exposes exactly **two screen abstractions**, and every application you will ever build is a variation on one of them: `Screen` for a tree that never changes, and the `StatefulScreen` + `TuiScreenState` pair for a tree that does. This page is an explanation of those abstractions rather than a walkthrough — it dissects the inheritance contracts, the division of responsibility between configuration and state, the template-method seam that the base class reserves for itself, and the identity rules that govern when a screen's state survives a rebuild. If you want the step-by-step "make my screen interactive" version, read [Adding State and Keyboard Input](4-adding-state-and-keyboard-input) first; this page explains *why* that page's rules exist.

Sources: [component.dart](lib/src/core/component.dart#L1-L23), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L1-L56), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26)

## The Two Contracts at a Glance

Both abstractions are **thin inheritance adapters** over nocterm's component model. `Screen` extends `nocterm.StatelessComponent`; `StatefulScreen` extends `nocterm.StatefulComponent`; and `TuiScreenState` extends `nocterm.State`. Nothing is reimplemented — the Zuraffa layer contributes names, a `const` constructor convention, and one additional behavioural hook. That is why the base classes are so short: the entire declarative contract is twenty-three lines, and the entire stateful contract is eighty-five.

```mermaid
classDiagram
    class Component {
        <<immutable>>
        +Key key
    }
    class StatelessComponent {
        +build(BuildContext)
    }
    class StatefulComponent {
        +createState() State
    }
    class State {
        +T component
        +BuildContext context
        +bool mounted
        +initState()
        +dispose()
        +setState(VoidCallback)
        +build(BuildContext)
    }
    class Screen {
        <<Zuraffa>>
    }
    class StatefulScreen {
        <<Zuraffa>>
        +createState() TuiScreenState
    }
    class TuiScreenState {
        <<Zuraffa>>
        +onKey(KeyboardEvent)
        +buildScreen(BuildContext)
    }

    Component <|-- StatelessComponent
    Component <|-- StatefulComponent
    StatelessComponent <|-- Screen
    StatefulComponent <|-- StatefulScreen
    State <|-- TuiScreenState
    StatefulScreen ..> TuiScreenState : createState()
    TuiScreenState ..> Component : buildScreen() returns
```

Read the diagram as a dependency-direction statement: application code names only the three Zuraffa classes at the bottom, while the nocterm classes above them are an implementation detail absorbed at the adapter boundary. The rationale is documented in the source itself — the adapter exists so that "an upstream rename / signature change is a one-file fix here" — and the same principle is traced end-to-end in [Insulating Apps from nocterm API Drift](8-insulating-apps-from-nocterm-api-drift).

Sources: [component.dart](lib/src/core/component.dart#L3-L23), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L56), [widgets.dart](lib/src/widgets/widgets.dart#L10-L19)

| Member | Declared by | Responsibility | Subclass obligation |
| --- | --- | --- | --- |
| `Screen({Key? key})` | `Screen` | Immutable, keyed tree node | Implement `build(context)` |
| `StatefulScreen({Key? key})` | `StatefulScreen` | Immutable configuration object | Implement `createState()` |
| `TuiScreenState<T extends StatefulScreen>` | `TuiScreenState` | Mutable state + UI declaration | Implement `buildScreen(context)` |
| `onKey(KeyboardEvent)` | `TuiScreenState` | Observe routed key events | Optional — default is a no-op |
| `build(BuildContext)` | `TuiScreenState` (sealed in practice) | Wrap the tree in a `Focusable` | **Do not override** |

Sources: [component.dart](lib/src/core/component.dart#L21-L23), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L83)

## Declarative Screens: A Pure Description of the Tree

A `Screen` is a **description, not an object with a lifecycle**. It carries no mutable fields by convention, its constructor is `const`, and its single method returns the component tree to render. Because it is a `StatelessComponent`, nocterm calls `build` on every rebuild of its element and discards the result immediately afterwards; there is no per-instance memory to manage. The test suite pins exactly this relationship, asserting that a `Screen` *is* a `nocterm.Component` and *is* a `nocterm.StatelessComponent`, which is what guarantees you may return **any** nocterm component — including the Zuraffa composites — from your `build`.

Sources: [component.dart](lib/src/core/component.dart#L13-L23), [component_test.dart](test/src/core/component_test.dart#L5-L25)

The practical consequence is that a declarative screen is **cheap to reconstruct and safe to share**. `const` constructors canonicalise identical instances, so `const HelloScreen()` evaluated in two places yields the same object. This is not a micro-optimisation: as the next-but-one section shows, identity is load-bearing in nocterm's element-reuse algorithm. The canonical minimal screen is a single `Text` node, and the test fixture for the contract is a `Column` of two `Text` children — nothing more is required to satisfy the abstraction.

Sources: [component.dart](lib/src/core/component.dart#L13-L20), [component_test.dart](test/src/core/component_test.dart#L28-L40)

## Stateful Screens: Configuration Versus State

The stateful abstraction splits one screen into **two classes with a strict, non-overlapping division of labour**. `StatefulScreen` is the immutable configuration: it holds the data the screen was constructed with, it is cheap, and it never changes for the lifetime of an element. `TuiScreenState` is the mutable half: it holds the fields that change while the user interacts, and it declares the tree. The framework's only requirement is that `createState()` return the state object; nocterm's `StatefulElement` invokes it **once per element mount**, asserts that the returned state object has never been used before, and then binds the pair together.

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L56), [theater_screen.dart](lib/src/theater/theater_screen.dart#L38-L48)

Data flows **inward through the configuration and is read, never written, from the state**. The generic parameter `T extends StatefulScreen` is what makes this ergonomic: it types the inherited `component` getter, so a state class can read its own configuration with full type information. The theater replay screen is the clearest in-repo demonstration — it takes a `TheaterSnapshot` as a `required` constructor parameter on the configuration object, and its state accesses it through a single private getter, `component.snapshot`, which every pane builder then reads.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L38-L45), [theater_screen.dart](lib/src/theater/theater_screen.dart#L72-L74)

```mermaid
flowchart LR
    subgraph Config["Immutable configuration"]
        A["StatefulScreen subclass"]
        A1["constructor fields<br/>(data in)"]
    end
    subgraph Mut["Mutable state"]
        B["TuiScreenState subclass"]
        B1["changing fields"]
        B2["derived getters"]
    end
    A -->|"createState() once per mount"| B
    A1 -->|"read via component"| B2
    B1 -->|"setState(() { ... })"| C["re-render"]
    B2 -->|"buildScreen(context)"| C
```

The arrow directions encode the rule that prevents the most common state bugs: configuration is **read-only input**, state is the **only writable surface**, and a re-render is triggered exclusively by `setState`. Mutating a state field without calling `setState` produces a screen that renders but never updates — the failure mode catalogued in the troubleshooting table of [Adding State and Keyboard Input](4-adding-state-and-keyboard-input).

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L50-L62), [theater_screen.dart](lib/src/theater/theater_screen.dart#L513-L536)

## The Template Method Seam: `build` Versus `buildScreen`

The single most important design decision in the stateful abstraction is that **the base class owns `build` and exposes `buildScreen` instead**. `TuiScreenState` overrides `nocterm.State.build` once, and that override wraps whatever the subclass returns in a `Focusable` marked `focused: true`. Subclasses therefore never write `build` — they write `buildScreen`, and the framework gains one guaranteed interception point for focus and keyboard routing without touching each screen. This is a textbook **template method**: the invariant skeleton lives in the base class, the variable step is the subclass hook.

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L64-L83)

```mermaid
flowchart TD
    A["nocterm asks for build(context)"] --> B["TuiScreenState.build<br/>(owned by the framework)"]
    B --> C["Focusable(focused: true,<br/>onKeyEvent: onKey + return false)"]
    C --> D["buildScreen(context)<br/>(your override)"]
    D --> E["your component tree"]
    E --> F["key event arrives"]
    F --> G["onKey(event)<br/>(your override, optional)"]
    G --> H["return false → event bubbles<br/>to parent Focusables"]
```

Two properties of that wrapper deserve explicit statement because they are contract, not incidental. First, `onKey` has a **default empty implementation**, so a stateful screen that only renders is legal — you override it only when the screen must react. Second, the wrapper's handler **always returns `false`**, which makes your screen an *observer* of key events rather than a *consumer*: unhandled events continue bubbling to enclosing `Focusable`s, which is what allows a `Navigator`'s back handling to keep working underneath a screen. The source comment states the intended escape hatch — if you genuinely need to absorb an event, wrap your own `Focusable` inside `buildScreen` and return `true` from it.

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L57-L77), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L74-L81)

The override mistake that follows from this design is worth naming precisely, because the compiler will not stop you: if you override `build` instead of `buildScreen`, your tree renders but is **never wrapped in the `Focusable`**, so `onKey` is never called and the screen appears deaf. The base-class comment calls out the intent — wrapping `build` "gives the framework a single hook to inject focus + key event routing without touching each screen" — and the hook only exists if you leave `build` alone. Depth-first treatment of the routing itself, including `FocusScope` and nested-focus resolution, belongs to [Focus Management and Key Event Routing](10-focus-management-and-key-event-routing).

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L64-L83), [widgets.dart](lib/src/widgets/widgets.dart#L25-L27)

## The Lifecycle Surface You Inherit

`TuiScreenState` adds only two members; **everything else is inherited unchanged from `nocterm.State`**, which means the full lifecycle vocabulary is available to your screen whether or not the Zuraffa layer mentions it. Understanding which hook fires when is what separates a screen that leaks resources from one that does not, particularly for subscriptions and stream listeners.

| Inherited member | When it fires | Typical screen use |
| --- | --- | --- |
| `initState()` | Once, before the first build | Create controllers, subscribe to streams |
| `didChangeDependencies()` | After `initState`, and when inherited dependencies change | Resolve theme or DI once available |
| `didUpdateComponent(oldComponent)` | The configuration object was replaced | React to new constructor data |
| `build(context)` | First build and every `setState` | **Reserved** — override `buildScreen` |
| `setState(fn)` | You call it | Wrap every mutation |
| `activate()` / `deactivate()` | Temporary removal / reinsertion | Release and reacquire transient resources |
| `dispose()` | Permanent removal | Cancel subscriptions, close sinks |
| `reassemble()` | Debug reassembly | Reset derived data |
| `component`, `context`, `mounted` | Always | Read configuration, context, liveness |

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L55-L83), [pubspec.yaml](pubspec.yaml#L16-L23)

One inherited hook is inert in practice under the Zuraffa runtime: `reassemble()` exists for hot reload, but `ZuraffaTui.run` calls `nocterm.runApp` with `enableHotReload: false`, so a Zuraffa screen is never reassembled during a session. Do not put correctness-critical reset logic there. The boot path that establishes this, along with the TTY guard and shutdown semantics, is described in [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle).

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L65-L75)

## Identity, Immutability, and When State Survives

Here is the constraint that the `const` convention is really protecting. nocterm reuses an element when the old and new components share **runtime type and key**; if the reused element is a `StatefulElement`, its update path asserts that the new configuration object is equal to the old one. Because screen classes do not override `==`, that equality is **identity** — and a `const` constructor canonicalises, so two `const CounterScreen()` expressions are the *same* object and the update path is never even entered. A non-`const` screen instance that differs in identity but matches in type and key lands in the assertion, which fires in debug builds only.

Sources: [pubspec.yaml](pubspec.yaml#L16-L23), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L52-L57), [conformance_test.dart](test/src/conformance_test.dart#L111-L127)

| You want | Do this | Why it works |
| --- | --- | --- |
| A screen whose state persists across parent rebuilds | `const` constructor, no fields | Canonicalised instance is identical, so the element and its state are reused untouched |
| A screen parameterised by data | Pass the data as `final` fields on the configuration | The state reads it through the typed `component` getter |
| A *different* screen's state for different data | Give the configuration a distinct `Key` | Type-and-key mismatch forces a fresh element, so `createState()` runs again |
| To react to new configuration data in place | Override `didUpdateComponent` | The one hook designed for configuration replacement |

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L38-L45), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L48)

The theater screen illustrates the data-carrying case honestly: its configuration is `const` but holds a `required TheaterSnapshot`, so it is constructed with a runtime value and is mounted as the **root** component rather than being rebuilt by a parent. That is the idiomatic shape for a parameterised screen — construct it once at the top of the tree, and let its state own all subsequent change through `setState`. The counter screen in the test suite is the opposite, canonical shape: `const`, field-free, and therefore freely reconstructible anywhere in a tree.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L38-L47), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L33-L39), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L52-L81)

## Composition: Screens Are Just Tree Nodes

Nothing privileges a screen as a root. A `Screen` or `StatefulScreen` is a `nocterm.Component`, so it can be returned from another screen's `build`, placed inside a `Row`, or swapped by a `Navigator`. Composition therefore needs no special mechanism — but it does have one non-obvious consequence that follows from the always-`false` key handler: when stateful screens nest, **every enclosing screen's `Focusable` is focused and observes the same key event**, innermost first, bubbling outward. If two nested screens both handle `j`, both react.

Sources: [component.dart](lib/src/core/component.dart#L3-L23), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L64-L77), [widgets.dart](lib/src/widgets/widgets.dart#L25-L27)

For screen authors the rule is: keep a screen's `onKey` narrow and specific, and absorb deliberately with an inner `Focusable` when an event must not reach the screen behind it. The canonical key vocabulary that these handlers are expected to honour — `KeyAction.quit`, `confirm`, `navigateUp`, and the rest — is resolved by `ZuraffaTui.run` and layered with app overrides, as detailed in [Key Actions and Override Precedence](15-key-actions-and-override-precedence). Where the mutable data behind a screen comes from — repositories, streams, use cases — is the subject of [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model).

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L57), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L57-L62)

## Choosing the Right Abstraction

| Question | `Screen` | `StatefulScreen` + `TuiScreenState` |
| --- | --- | --- |
| Does anything change after the first frame? | No | Yes |
| How many classes? | One | Two, always paired |
| Which method do you implement? | `build(context)` | `createState()` **and** `buildScreen(context)` |
| Can it hold data? | Only as `final` config fields | Config fields **and** mutable state fields |
| Does it receive key events? | Not through the Zuraffa hook | Yes, via the injected `Focusable` → `onKey` |
| Re-render trigger | Parent rebuild | `setState` (or parent rebuild) |
| Const canonicalisation | Expected | Expected on the configuration class |

Sources: [component.dart](lib/src/core/component.dart#L21-L23), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L83)

Default to `Screen` and escalate to `StatefulScreen` only when a frame must differ from the previous one. The escalation is cheap — the configuration class stays, you add a state class, and you rename one method — but it is not free, because it introduces the identity rules above and an additional class to keep in sync.

Sources: [component_test.dart](test/src/core/component_test.dart#L15-L24), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L30-L48)

## Verifying Both Flavours Without a Terminal

Both abstractions are nocterm components, so **one harness covers both**: nocterm's in-memory `NoctermTester` allocates a virtual terminal, `pumpComponent` mounts your screen, and `terminalState.getText()` returns what was rendered. The declarative contract is verified by type assertions plus a rendered `Column`, while the stateful contract is verified behaviourally — mount the counter, assert `count: 0`, send `j`, assert `count: 1`, send `j` again, assert `count: 2`.

Sources: [component_test.dart](test/src/core/component_test.dart#L5-L25), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L7-L28)

| Goal | Harness call |
| --- | --- |
| Mount either screen flavour | `await tester.pumpComponent(const MyScreen())` |
| Commit the initial frame | `await tester.pump()` |
| Assert rendered output | `tester.terminalState.getText()` |
| Drive `onKey` | `await tester.sendKey(nocterm.LogicalKey.fromCharacter('j')!)` |
| Drive pointer activation | `await tester.tap(x, y)` then `await tester.pump()` |
| Release the virtual terminal | `addTearDown(tester.dispose)` |

Sources: [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L8-L27), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L78-L98)

A second guarantee is asserted in the same suite and is easy to misread as a full redraw: after `setState`, **unrelated content survives**. The test checks that the static `press j to increment` label is still present after the counter increments, which pins the contract that only the affected view is invalidated. Size the virtual terminal generously — the counter tests use `Size(40, 5)` and the three-pane theater tests use `Size(110, 30)` — because a clipped layout produces assertions that look like state bugs but are geometry bugs.

Sources: [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L30-L48), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L33-L39)

## Contract Violations and Their Signatures

| Symptom | Root cause | Resolution |
| --- | --- | --- |
| Screen renders but never updates | State field mutated without `setState` | Wrap the mutation in `setState(() { ... })` |
| `onKey` never fires | Overrode `build` instead of `buildScreen` | Rename your override to `buildScreen` |
| Screen cannot read its constructor data | Looking for the fields on the state object | Read them via the typed `component` getter |
| Debug assertion on configuration update | Non-canonical configuration instance of the same type and key | Make the configuration `const`, or give it a distinct `Key` |
| Nested screens both react to one key | Always-`false` handler bubbles by design | Absorb with an inner `Focusable` returning `true` |
| Reset logic never runs | Placed in `reassemble()` | Move it to `initState()`; hot reload is disabled |
| State object reused across mounts | `createState()` returned a cached instance | Return a fresh state object on every call |

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L42-L83), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L65-L75), [stateful_screen_test.dart](test/src/core/stateful_screen_test.dart#L30-L48)

## Where to Go Next

With the two screen contracts settled, the natural next step is [Focus Management and Key Event Routing](10-focus-management-and-key-event-routing), which opens up the `Focusable` wrapper this page treated as a given. To see the abstractions under load, [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout) dissects the largest stateful screen in the repository, and [Widget Library Overview](16-widget-library-overview) covers the nodes you will place inside `buildScreen`. For how the configuration object reaches your state in the first place, read [Dependency Injection Resolution](11-dependency-injection-resolution), and for the suite that pins these contracts, [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests).