Welcome to **zuraffa_tui** — a pure-Dart terminal UI (TUI) runtime for the [Zuraffa](https://zuraffa.com) ecosystem. This page is your map: it explains what the package is, why it exists, how its pieces fit together, and where to go next. You do not need any prior TUI experience to follow along; every concept is introduced from first principles and then anchored to the actual source files so you can verify each claim yourself.

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L27), [README.md](README.md#L14-L22)

## What This Package Is

At its heart, zuraffa_tui is a **thin, stable layer over the `nocterm` rendering engine**. `nocterm` is the pure-Dart library that actually draws characters to your terminal and reads keystrokes; zuraffa_tui wraps it in a documented, opinionated surface so that application code never depends on `nocterm` directly. This insulation is deliberate: if `nocterm` renames or reshapes an API upstream, the fix is a one-file change inside this package rather than a sweep across every app. The public barrel file re-exports exactly ten subsystems — the runtime entry point, the screen abstractions, the DI resolver, the TTY guard, key bindings, the theme, the theater command, and the widget library — and nothing else.

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L8-L27), [component.dart](lib/src/core/component.dart#L3-L10)

The package was **extracted from the `zuraffa` core package** (issue `zuraffa#393`) for a concrete engineering reason: applications that never render a TUI should not inherit `nocterm` and its roughly twenty-five transitive dependencies. By splitting the TUI out into its own package, non-TUI apps stay lean while TUI apps opt in with a single dependency. The companion code generator (`zfa make --with=tui`, which still lives in core) emits list/detail screens that import this package, so generated projects depend on zuraffa_tui rather than dragging `nocterm` into the core.

Sources: [README.md](README.md#L16-L22), [CHANGELOG.md](CHANGELOG.md#L31-L39), [pubspec.yaml](pubspec.yaml#L16-L23)

## Architecture at a Glance

The diagram below shows the **dependency direction** — arrows point from a caller toward the thing it relies on. Read it top-to-bottom: your application supplies a root `Screen`, the `ZuraffaTui` runtime boots it, and every subsystem hangs off that session. The one external dependency at the bottom, `nocterm`, is intentionally the only thing that touches the real terminal.

```mermaid
graph TD
    App["Your App<br/>(root Screen)"] --> Runtime["ZuraffaTui.run()<br/>runtime entry point"]
    Runtime --> Guard["TtyGuard<br/>refuse non-TTY stdout"]
    Runtime --> Root["_ZuraffaTuiRoot<br/>mounts session scope"]
    Root --> Screen["Screen / StatefulScreen<br/>core abstractions"]
    Screen --> Focus["Focusable + onKey<br/>key event routing"]
    Screen --> Widgets["Widget Library<br/>Text, Table, GridView, Progress..."]
    Screen --> Binding["Binding<br/>domain → renderable state"]
    Screen --> Theme["ZuraffaTuiTheme<br/>colors, spacing, status"]
    Screen --> Keys["KeyBindings<br/>canonical actions + overrides"]
    Binding --> DI["TuiDiResolver<br/>caller's ZuraffaDIContainer"]
    Runtime -.->|delegates terminal I/O| Nocterm["nocterm engine<br/>(external)"]
    Widgets -.->|re-exports| Nocterm
```

The single most important idea in that diagram is **the runtime owns the lifecycle, the caller only supplies content**. `ZuraffaTui.run` resolves three optional inputs — a DI container, a theme, and key bindings — falling back to sensible defaults, then hands control to `nocterm.runApp`. It never invents its own DI container; it resolves through the one you pass in.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L41-L75), [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L1-L13)

## Project Structure

The source tree is organized by **responsibility**, and each top-level folder under `lib/src` maps to one subsystem in the diagram above. This layout is your fastest way to locate a concept: if you are looking for how state flows, you want `binding`; if you are looking for how the app boots, you want `runtime`.

```
lib/
├── zuraffa_tui.dart          # public barrel — the only import consumers need
└── src/
    ├── runtime/              # ZuraffaTui.run() — boot + lifecycle
    ├── core/                 # Screen + StatefulScreen abstractions
    ├── input/                # KeyBindings + KeyAction defaults
    ├── theme/                # ZuraffaTuiTheme vocabulary
    ├── binding/              # Binding + BindingState (domain → UI)
    ├── di/                   # TuiDiResolver (caller's container)
    ├── edge/                 # TtyGuard + TuiException family
    ├── widgets/              # widget library (Table, GridView, Progress...)
    └── theater/              # theater replay command + screen
bin/
└── zuraffa_tui.dart          # CLI entry → `theater` command
test/src/                     # mirrors lib/src, one test folder per subsystem
```

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26), [widgets.dart](lib/src/widgets/widgets.dart#L1-L35)

## Core Capabilities

The table below is a **feature index**: each row names a capability, the type that provides it, and the single beginner-facing question it answers. Every capability is verified against its source file, and each is expanded on its own dedicated page later in this wiki.

| Capability | Key type(s) | What it does for you | Learn more |
|---|---|---|---|
| Boot & lifecycle | `ZuraffaTui.run` | Starts the engine, renders your root screen, shuts down cleanly on quit | [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle) |
| Declarative screens | `Screen` | The root abstraction you subclass to declare a UI tree | [Declarative and Stateful Screens](9-declarative-and-stateful-screens) |
| Stateful screens | `StatefulScreen` / `TuiScreenState` | Familiar `setState(() {})` re-render plus `onKey` input | [Adding State and Keyboard Input](4-adding-state-and-keyboard-input) |
| Key bindings | `KeyBindings` / `KeyAction` | Canonical actions (`quit`, `confirm`, navigate) with override precedence | [Key Actions and Override Precedence](15-key-actions-and-override-precedence) |
| Theming | `ZuraffaTuiTheme` | Shared colors, emphasis, spacing, and status tokens | [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary) |
| Data flow | `Binding` / `BindingState` | Turns a domain source into a renderable state with no manual listeners | [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model) |
| Dependency injection | `TuiDiResolver` | Resolves dependencies through your existing container | [Dependency Injection Resolution](11-dependency-injection-resolution) |
| Widgets | `Table`, `GridView`, `Progress`, + nocterm re-exports | A stable, documented widget surface | [Widget Library Overview](16-widget-library-overview) |
| Safety | `TtyGuard` / `TuiException` | Refuses non-TTY stdout with an actionable error | [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family) |
| Theater replay | `TheaterCommand` | Read-only TDD journal replay as a three-pane TUI | [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract) |

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75), [key_bindings.dart](lib/src/input/key_bindings.dart#L25-L52), [theme.dart](lib/src/theme/theme.dart#L149-L191), [binding.dart](lib/src/binding/binding.dart#L116-L124)

## How a Request Flows Through the System

To make the static picture concrete, follow what happens from the moment you call `ZuraffaTui.run(SomeScreen())`. The runtime first resolves defaults, then **enforces the TTY contract** — if stdout is piped or redirected, it throws `TuiNonTtyException` immediately rather than hanging or corrupting output. Next it wraps your screen in an internal `_ZuraffaTuiRoot` that mounts the session scope (DI, theme, keys) above your content, and finally delegates the actual terminal I/O to `nocterm.runApp`. From that point on, your `Screen` builds a widget tree, and — if it is a `StatefulScreen` — its build is automatically wrapped in a `Focusable` so keyboard events reach your `onKey` handler.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L55-L101), [tty_guard.dart](lib/src/edge/tty_guard.dart#L54-L83), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L64-L83)

## Where to Go Next

The catalog is sequenced so each page builds on the last. If you are brand new, follow this **reading progression** in order; if you already have a goal in mind, jump to the matching deep-dive.

1. **[Quick Start](2-quick-start)** — install the package and boot a minimal app end to end.
2. **[Rendering Your First Screen](3-rendering-your-first-screen)** — write a `Screen` subclass and see it render.
3. **[Adding State and Keyboard Input](4-adding-state-and-keyboard-input)** — make the screen interactive with `StatefulScreen`.
4. **[Installation and the Mono-Version Policy](5-installation-and-the-mono-version-policy)** — understand versioning before you pin a dependency.
5. **[Running the Theater Replay CLI](6-running-the-theater-replay-cli)** — try the bundled `theater` command.

From there, the **Deep Dive** catalog splits into focused tracks — Architecture and Runtime, Core Screen Abstractions, Data Flow and State, Look and Feel, the Widget Library, Edge Cases, Theater Replay, and Quality and Delivery — each of which takes one subsystem from the diagram above and expands it in full.