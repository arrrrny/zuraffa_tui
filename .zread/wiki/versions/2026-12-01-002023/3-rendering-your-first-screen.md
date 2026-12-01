This page takes you from an empty `main()` to a **visible terminal screen** in the fewest possible moving parts. The entire Zuraffa TUI rendering model rests on a single, deliberate separation of concerns: you declare *what* to draw as a `Screen`, and the runtime's `ZuraffaTui.run` entry point owns *how* it gets drawn. By the end of this page you will have a running "Hello" screen, a composed multi-widget layout, and a way to verify your screen without ever opening a real terminal. Everything here is pure Dart — no Flutter SDK is involved.

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L15), [pubspec.yaml](pubspec.yaml#L13-L23)

## The Mental Model: One Screen, One Entry Point

Before writing code, anchor the architecture. A Zuraffa TUI has exactly two responsibilities you must supply: a **root `Screen`** (a declarative description of the UI tree) and a **call to `ZuraffaTui.run`** (which boots the terminal engine, enforces the interactive-terminal contract, and runs the input loop). The runtime is intentionally the only thing that touches `nocterm`, the underlying pure-Dart rendering engine, so that your screen code stays insulated from upstream API drift.

```mermaid
flowchart TD
    A["main()"] --> B["ZuraffaTui.run(rootScreen)"]
    B --> C{"TtyGuard.requireTty()"}
    C -- "non-TTY stdout" --> X["throw TuiNonTtyException"]
    C -- "real terminal" --> D["_ZuraffaTuiRoot wraps screen<br/>(theme + keys + DI)"]
    D --> E["nocterm.runApp(...)"]
    E --> F["nocterm drives Screen.build()"]
    F --> G["Rendered terminal output"]
```

The `Screen` base class is a thin adapter over `nocterm.StatelessComponent`: you subclass it and implement `build`, returning any `nocterm.Component` as the rendered tree. The runtime resolves sensible defaults for dependency injection, theme, and key bindings, then hands your screen to `nocterm.runApp` with hot reload disabled.

Sources: [component.dart](lib/src/core/component.dart#L3-L23), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75)

## Step 1 — Add the Dependency and Import

Add `zuraffa_tui` to your `pubspec.yaml`. The package targets the Dart SDK (`^3.11.0`) and pulls in `nocterm` as a regular pure-Dart dependency, so `dart pub get` is all you need — there is no `flutter` toolchain step.

```yaml
dependencies:
  zuraffa_tui: ^7.6.1
```

Every type you need for a first screen is re-exported from a single barrel file, so one import covers the runtime, the `Screen` base class, and the standard widget library. This single-import surface is deliberate: it is the stable contract that the `zfa make --with=tui` generator emits against.

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26), [pubspec.yaml](pubspec.yaml#L16-L23)

A minimal, conventional project layout for your first screen looks like this — the screen lives in `lib/` so it can be reused, and a thin `bin/main.dart` boots it:

```
my_app/
├── pubspec.yaml
├── bin/
│   └── main.dart          # calls ZuraffaTui.run(...)
└── lib/
    └── hello_screen.dart   # class HelloScreen extends Screen
```

Sources: [README.md](README.md#L24-L40), [component.dart](lib/src/core/component.dart#L13-L20)

## Step 2 — Define Your First Screen

A screen is just a class that extends `Screen` and overrides `build`. The smallest possible screen returns a single `Text` node. Note the `const` constructor — screens are immutable configuration, which keeps them cheap to rebuild and safe to share.

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

class HelloScreen extends Screen {
  const HelloScreen();

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
    const nocterm.Text('Hello, Zuraffa TUI!');
}
```

The `nocterm.Component` and `nocterm.BuildContext` types appear in the signature because `Screen` adapts nocterm's component model — but you never import `nocterm` directly in application code. The barrel re-exports the primitives (`Text`, `Column`, `Row`, `Center`, and more) so `nocterm` stays an implementation detail.

Sources: [component.dart](lib/src/core/component.dart#L13-L23), [widgets.dart](lib/src/widgets/widgets.dart#L21-L34)

The transition from "nothing" to "a rendered screen" is small enough to see in one comparison:

| Before (empty app) | After (first screen) |
| --- | --- |
| `void main() {}` — nothing renders | `class HelloScreen extends Screen` with a `build` returning `Text` |
| No `Screen` subclass exists | One immutable `const` screen node |
| No terminal output | A single line of text on boot |

Sources: [component.dart](lib/src/core/component.dart#L21-L23), [component_test.dart](test/src/core/component_test.dart#L28-L40)

## Step 3 — Boot It from `main()`

Call `ZuraffaTui.run` with your root screen and `await` it. The returned `Future` completes only when the TUI shuts down (quit action, cancelled DI root, or an unrecoverable error), so `await` keeps `main` alive for the session's lifetime.

```dart
Future<void> main() async {
  await ZuraffaTui.run(const HelloScreen());
}
```

`run` accepts three optional named parameters. For a first screen you can ignore all of them — each falls back to a documented default — but knowing them now prevents surprises later.

| Parameter | Type | Default when omitted | Purpose |
| --- | --- | --- | --- |
| `rootScreen` (positional) | `Screen` | — (required) | The root UI tree to render |
| `di` | `ZuraffaDIContainer?` | Fresh `ZuraffaDIContainer()` wrapping `GetIt.instance` | Dependency resolution surface |
| `theme` | `ZuraffaTuiTheme?` | `ZuraffaTuiTheme.defaultTheme()` | Shared color/emphasis/spacing vocabulary |
| `keys` | `KeyBindings?` | `KeyBindings.defaults()` | Canonical key actions and overrides |

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L9-L75), [README.md](README.md#L32-L40)

The boot sequence is where the runtime earns its keep. It resolves the three defaults, runs the TTY guard *before* touching the terminal, wraps your screen in an internal root component, and only then calls `nocterm.runApp`. If stdout is piped or redirected, the guard throws `TuiNonTtyException` with an actionable message instead of hanging or corrupting output.

```mermaid
flowchart LR
    A["resolve di / theme / keys defaults"] --> B["TtyGuard.requireTty()"]
    B --> C["_ZuraffaTuiRoot(child: rootScreen)"]
    C --> D["nocterm.runApp(wrapped,<br/>enableHotReload: false)"]
    D --> E["Future completes on shutdown"]
```

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L55-L75), [tty_guard.dart](lib/src/edge/tty_guard.dart#L54-L82)

## Step 4 — Compose a Real Screen with Layout Widgets

A single `Text` proves the pipeline works; a real screen composes primitives. Layout is declarative nesting: `Center` positions a single child, `Column` stacks children vertically, `Row` places them horizontally, and `Container` adds padding or a border. The canonical first "card" screen wraps a titled, bordered box around a column of text.

```dart
class GreetingScreen extends Screen {
  const GreetingScreen();

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return const Center(
      child: Container(
        child: Column(
          children: [
            Text('Welcome'),
            Text('Your first Zuraffa TUI is live.'),
          ],
        ),
      ),
    );
  }
}
```

The widget barrel also ships composite widgets you can drop in without building them from primitives. `Table` renders aligned header + row columns, `GridView` lays items into a fixed column count, and `Progress` renders a `[0,1]` bar — all verified in the widget test suite.

| Widget | Category | Renders | Notes |
| --- | --- | --- | --- |
| `Text` | Primitive | A string | The atomic content node |
| `Column` / `Row` | Layout | Vertical / horizontal stack | Compose children |
| `Center` | Layout | Centered child | Single-child positioning |
| `Container` | Decoration | Padded / bordered box | Thin re-export of nocterm's |
| `Table` | Zuraffa-specific | Aligned columns | Built from Row + Column + Text |
| `GridView` | Zuraffa-specific | Fixed-column grid | Prefer `ListView` for large sets |
| `Progress` | Zuraffa-specific | Status-colored bar | Wraps `ProgressBar` |

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34), [container.dart](lib/src/widgets/container.dart#L3-L8), [list_view_test.dart](test/src/widgets/list_view_test.dart#L74-L142)

## Step 5 — Verify the Screen Without a Terminal

You do not need a real TTY to confirm your screen renders. The test suite drives screens through `nocterm`'s `NoctermTester`, which allocates an in-memory terminal of a fixed size, pumps your component, and exposes the rendered text. This is the fastest feedback loop while building and the pattern the project's own widget tests use.

```dart
final tester = await nocterm.NoctermTester.create(
  size: const nocterm.Size(40, 3),
);
addTearDown(tester.dispose);

await tester.pumpComponent(const Center(child: Text('hello-widget')));
await tester.pump();

expect(tester.terminalState.getText(), contains('hello-widget'));
```

The size you pass to `NoctermTester.create` is the virtual terminal's `columns × rows`; choose a box large enough for your layout so nothing is clipped. `pumpComponent` mounts the tree and `pump` commits the frame, after which `terminalState.getText()` returns everything currently on the virtual screen.

Sources: [list_view_test.dart](test/src/widgets/list_view_test.dart#L6-L22), [component_test.dart](test/src/core/component_test.dart#L5-L25)

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `TuiNonTtyException` on startup | stdout is piped or redirected (CI, `\| tee`) | Run from a real interactive terminal |
| Nothing appears / `main` returns instantly | `run` was not `await`ed, or the process exited | `await ZuraffaTui.run(...)` in an `async main` |
| `TuiEngineInitException` | nocterm could not initialize the terminal | Verify a supported platform / raw-terminal support |
| Layout looks clipped in tests | Virtual terminal smaller than the content | Increase `NoctermTester` `Size(cols, rows)` |
| Unresolved `nocterm.*` in app code | Importing nocterm directly | Import `package:zuraffa_tui/zuraffa_tui.dart` instead |

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L34-L82), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L36-L75)

## Where to Go Next

You now have a rendered, verifiable first screen. The natural next step is to make it respond: [Adding State and Keyboard Input](4-adding-state-and-keyboard-input) introduces `StatefulScreen` and the `setState` re-render contract. To understand the exact boot and shutdown sequence behind `ZuraffaTui.run`, continue to [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle). For the full catalog of composable widgets, see [Widget Library Overview](16-widget-library-overview), and for the interactive-terminal contract in depth, read [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family). If you are setting up the toolchain for the first time, [Installation and the Mono-Version Policy](5-installation-and-the-mono-version-policy) covers the environment requirements.