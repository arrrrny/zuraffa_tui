`zuraffa_tui` renders through **nocterm**, a pure-Dart terminal engine that owns the actual terminal I/O. Because nocterm is an independently versioned dependency, its API can rename a widget, change a constructor signature, or reorganize its exports between releases. If application screens imported nocterm directly, every such upstream change would ripple across every app. This page explains the deliberate **insulation layer** — the wrapper and adapter surface that keeps application code bound to a stable Zuraffa vocabulary rather than to nocterm's version numbering, so that upstream drift collapses into a single-file fix. The scope here is the *mechanism* of insulation; the widget catalog itself is covered in [Widget Library Overview](16-widget-library-overview) and the base-class contracts in [Declarative and Stateful Screens](9-declarative-and-stateful-screens).

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L15) [widgets.dart](lib/src/widgets/widgets.dart#L1-L19)

## The Drift Problem and the Insulation Principle

The core tension is that a rendering engine must evolve, but the apps built on top of it must not break when it does. The library's own barrel states the design intent plainly: the wrapper layer exists so that "upstream API drift is a one-file fix here" and so apps get "a documented, stable surface independent of nocterm's version numbering." The insulation principle is therefore **containment of the dependency edge**: nocterm is treated as an implementation detail confined behind a narrow, Zuraffa-owned façade, and application code is written exclusively against that façade.

```mermaid
graph TD
    App["Application screens<br/>(import package:zuraffa_tui only)"]
    Surface["Zuraffa surface<br/>Screen · StatefulScreen · widgets · ZuraffaTui.run"]
    Nocterm["nocterm engine<br/>(terminal I/O, independently versioned)"]
    Drift["Upstream nocterm API drift"]

    App -->|stable vocabulary| Surface
    Surface -->|adapter / re-export| Nocterm
    Drift -.->|must NOT reach| App
    Drift -->|absorbed in one file| Surface
```

The diagram above shows the intended dependency direction: applications depend only on the Zuraffa surface, the surface adapts to nocterm, and drift is absorbed at the surface rather than propagating to apps. The practical consequence is that the set of files permitted to name nocterm is small and enumerable — a property the codebase actually maintains.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L10-L19) [zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L15)

## The Insulation Boundary: Who Is Allowed to Touch nocterm

The boundary is enforced by convention and is verifiable by inspection: only eleven files import `package:nocterm`, and they fall into two categories. The first category is the **app-facing adapter surface** — the base classes, the widget wrappers, the barrel, and the runtime entry point. The second category is the **theater replay tool**, an internal developer utility that is explicitly built "directly on nocterm" and is not part of the surface applications consume. Application screen code appears in neither category; it imports only `package:zuraffa_tui`.

| File | Role | Category |
|------|------|----------|
| `widgets/widgets.dart` | Barrel re-exporting nocterm widgets with `show` clauses | Adapter surface |
| `core/component.dart` | `Screen` adapts `nocterm.StatelessComponent` | Adapter surface |
| `core/stateful_screen.dart` | `StatefulScreen`/`TuiScreenState` adapt nocterm state | Adapter surface |
| `widgets/container.dart` | `Container` typedef of `nocterm.Container` | Adapter surface |
| `widgets/table.dart` | `Table` built from Row+Column+Text | Adapter surface (Zuraffa-specific) |
| `widgets/progress.dart` | `Progress` wraps `nocterm.ProgressBar` | Adapter surface |
| `widgets/scrollable.dart` | `Scrollable` wraps `SingleChildScrollView` | Adapter surface |
| `widgets/grid_view.dart` | `GridView` built from Row+Column | Adapter surface (Zuraffa-specific) |
| `runtime/zuraffa_tui.dart` | Sole caller of `nocterm.runApp` | Adapter surface |
| `theater/theater_command.dart` | Replay CLI bootstrap | Internal tool |
| `theater/theater_screen.dart` | Three-pane replay UI | Internal tool |

The value of this arrangement is that the "blast radius" of an upstream change is bounded to the adapter surface plus the isolated theater tool. When nocterm drifts, the fix is localized to one of these files, and no application screen needs to change.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34) [theater_screen.dart](lib/src/theater/theater_screen.dart#L1-L47) [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L1-L1)

## The Four Insulation Seams

Insulation is not a single technique but four distinct seams, each using the adapter mechanism best suited to the shape of what it wraps. Understanding which seam applies to a given nocterm type tells a maintainer exactly where a drift fix belongs.

```mermaid
classDiagram
    class AppCode
    class ZuraffaSurface
    class NoctermEngine

    ZuraffaSurface <|-- AppCode : consumed by
    ZuraffaSurface ..> NoctermEngine : adapts

    class ZuraffaSurface {
        <<façade>>
        Barrel re-export (show)
        Typedef aliases
        Base-class adapters
        Composed widgets
        Entry-point ownership
        Cross-cutting vocabulary
    }
```

### Seam 1 — Barrel Re-export with `show`

The primary seam is the widget barrel. It re-exports nocterm's primitives and interactive widgets through explicit `show` clauses, so the exported names are curated and stable even if nocterm adds or shuffles other symbols. This is the "one-file fix" the design promises: an upstream rename is corrected by editing the `show` list in a single file. The barrel also mixes in the Zuraffa-specific widgets (`Table`, `Progress`, `Container`, `Scrollable`, `GridView`) so screen code has one import.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34)

### Seam 2 — Typedef Aliases

For widgets that need only a rename to match the spec vocabulary, a `typedef` provides a zero-cost alias. `Container` is defined as a `typedef` of `nocterm.Container`, giving apps padding/border/decoration "without touching nocterm's `ContainerConfig` directly." A typedef preserves the underlying type identity, so it insulates the *name* while remaining transparent to the engine.

Sources: [container.dart](lib/src/widgets/container.dart#L1-L8)

### Seam 3 — Base-Class Adapters

The screen abstractions use inheritance to adapt nocterm's component model into the Zuraffa contract. `Screen` extends `nocterm.StatelessComponent`; `StatefulScreen` extends `nocterm.StatefulComponent`; and `TuiScreenState` extends `nocterm.State`. The doc comments state the rationale explicitly — the public surface stays "independent of nocterm's API drift (an upstream rename / signature change is a one-file fix here)" while the type names match the spec vocabulary. `TuiScreenState` additionally centralizes focus and key routing by wrapping the subclass's `buildScreen` in a `nocterm.Focusable`, so that cross-cutting behavior is injected in one place rather than per screen.

Sources: [component.dart](lib/src/core/component.dart#L1-L23) [stateful_screen.dart](lib/src/core/stateful_screen.dart#L1-L84)

### Seam 4 — Composed and Wrapping Widgets

Some Zuraffa widgets have no nocterm equivalent and are **composed** from primitives: `Table` and `GridView` are assembled from `Row`, `Column`, and `Text`. Others **wrap** a nocterm widget to add Zuraffa semantics: `Progress` wraps `nocterm.ProgressBar` with the theme's status color vocabulary, and `Scrollable` wraps `nocterm.SingleChildScrollView`. Because these widgets own their `build` method, a change in the underlying nocterm primitive is absorbed inside the wrapper without altering the widget's public constructor.

| Widget | Mechanism | Underlying nocterm | Insulating benefit |
|--------|-----------|--------------------|--------------------|
| `Container` | `typedef` | `Container` | Stable name, transparent identity |
| `Table` | Composition | `Row` + `Column` + `Text` | No nocterm Table to drift |
| `GridView` | Composition | `Row` + `Column` | Small fixed grids, stable API |
| `Progress` | Wrapping | `ProgressBar` | Theme-driven color, no raw colors |
| `Scrollable` | Wrapping | `SingleChildScrollView` | Stable child/controller contract |

Sources: [table.dart](lib/src/widgets/table.dart#L1-L67) [grid_view.dart](lib/src/widgets/grid_view.dart#L1-L39) [progress.dart](lib/src/widgets/progress.dart#L1-L27) [scrollable.dart](lib/src/widgets/scrollable.dart#L1-L23)

## Owning the Entry Point and the Cross-Cutting Vocabulary

Beyond widgets, insulation extends to the runtime lifecycle and to four cross-cutting concerns that would otherwise leak nocterm types into app code. The entry point `ZuraffaTui.run` is the **sole caller of `nocterm.runApp`**; it accepts only Zuraffa types (`Screen`, `ZuraffaDIContainer`, `ZuraffaTuiTheme`, `KeyBindings`) and hands control to nocterm internally. This means the boot contract is fixed by the Zuraffa signature, not by nocterm's, and is verified as a static type assertion in the conformance suite.

The cross-cutting vocabulary replaces raw nocterm/ANSI types with semantic Zuraffa types, so a re-skin or an upstream change never touches screen code:

| Concern | Zuraffa type | Replaces | Insulation effect |
|---------|--------------|----------|-------------------|
| Color / emphasis | `TuiColor`, `ZuraffaTuiTheme` | raw ANSI / nocterm colors | Semantic tokens, re-skinnable |
| Keyboard | `KeyAction`, `KeyBindings` | raw `LogicalKey` strings | Canonical actions, override precedence |
| Errors | `TuiException` family | raw nocterm crashes | Actionable, catchable family |
| Resize | `ResizeHandler` | nocterm `StdioBackend` SIGWINCH | Listener registration without internals |

The theme vocabulary is deliberately semantic — apps refer to "primary", "success", "warning" rather than raw ANSI codes, so a theme can be re-skinned without touching screen code. Key bindings map a sealed `KeyAction` enum to logical-key identifiers following nocterm's naming convention, but apps dispatch actions rather than raw keys. The exception family wraps engine-init and non-TTY failures into `TuiException` subclasses, and `ResizeHandler` abstracts the SIGWINCH subscription so screens register listeners "without depending on nocterm internals."

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L41-L75) [theme.dart](lib/src/theme/theme.dart#L12-L17) [key_bindings.dart](lib/src/input/key_bindings.dart#L19-L67) [tty_guard.dart](lib/src/edge/tty_guard.dart#L17-L119)

## How a Drift Fix Flows Through the Layer

When nocterm ships a breaking change, the insulation layer converts a fleet-wide migration into a single localized edit. The workflow below traces the path a maintainer follows, and it terminates without any application-screen change.

```mermaid
flowchart TD
    A["nocterm release<br/>rename / signature change"] --> B{"Which seam<br/>is affected?"}
    B -->|widget export| C["Edit show clause<br/>in widgets.dart"]
    B -->|renamed type| D["Edit typedef<br/>in container.dart"]
    B -->|component model| E["Edit base adapter<br/>component / stateful_screen"]
    B -->|primitive change| F["Edit wrapper build<br/>table / progress / grid_view"]
    B -->|engine bootstrap| G["Edit ZuraffaTui.run"]
    C --> H["Run conformance + local CI"]
    D --> H
    E --> H
    F --> H
    G --> H
    H --> I["Apps unchanged<br/>recompile against new version"]
```

The critical property is the terminal node: applications recompile against the new package version without source edits, because they never named the drifted nocterm symbol. The conformance suite is the safety net that confirms the public surface — most importantly the `ZuraffaTui.run` signature — remains fixed across the change.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L10-L19) [conformance_test.dart](test/src/conformance_test.dart#L111-L127)

## Verifying the Surface Stays Fixed

Insulation is only real if the surface is provably stable. The SC-003 conformance test constructs two independent TUIs and asserts they share the same theme vocabulary, the same canonical key defaults, correct override precedence, and — most relevant to drift — that `ZuraffaTui.run` has an identical, fixed function signature across both. That last assertion is a **type-level contract**: it fails to compile if the entry point's parameters ever change, which is exactly the guarantee that lets apps survive an upstream nocterm release untouched.

Sources: [conformance_test.dart](test/src/conformance_test.dart#L8-L20) [conformance_test.dart](test/src/conformance_test.dart#L111-L127)

## What Is Deliberately Not Insulated

Precision about the boundary requires naming its exceptions. The **theater replay tool** bypasses the façade and builds directly on nocterm — its command bootstrap and three-pane screen import nocterm types such as `DecoratedBox`, `ListView`, `Positioned`, and `Colors` directly. This is acceptable because the theater is an internal developer utility, not a surface applications consume, so its coupling carries no drift risk for app code. Likewise, the insulation is a *convention* rather than a compiler-enforced boundary: nothing prevents an app from importing nocterm itself, but doing so forfeits the protection. The discipline is to keep application screens importing only `package:zuraffa_tui`, leaving nocterm naming to the eleven adapter and tool files.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L1-L28) [theater_screen.dart](lib/src/theater/theater_screen.dart#L120-L168)

## Where to Go Next

Having seen how the surface insulates apps from nocterm, continue into the concrete contracts that surface exposes. Read [Declarative and Stateful Screens](9-declarative-and-stateful-screens) for the `Screen`/`StatefulScreen` base classes, then [Widget Library Overview](16-widget-library-overview) and [Zuraffa-Specific Widgets: Table, GridView, and Progress](17-zuraffa-specific-widgets-table-gridview-and-progress) for the widget catalog. For the cross-cutting vocabulary, see [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary), [Key Actions and Override Precedence](15-key-actions-and-override-precedence), [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family), and [Terminal Resize Handling](19-terminal-resize-handling). To see the boundary in action, read [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle) for the entry point and [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests) for how the fixed surface is verified; the deliberately-uninsulated internal tool is documented in [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract).