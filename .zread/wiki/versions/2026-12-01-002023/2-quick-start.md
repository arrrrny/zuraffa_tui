Get from zero to a running Zuraffa TUI in under five minutes. This page covers installing the package, understanding the boot entry point, writing your first screen, and verifying everything works — all without diving into advanced architecture.

## Prerequisites

Before you begin, ensure your environment meets these requirements:

| Requirement | Minimum Version | Notes |
|---|---|---|
| Dart SDK | `^3.11.0` | Declared in `pubspec.yaml` |
| Terminal | Any ANSI-capable TTY | Piped/redirected stdout is rejected at boot |
| OS | macOS or Linux | Both are exercised in CI |

The package depends on **nocterm** (`^0.9.0`) as its terminal rendering engine and **zuraffa** (`^7.6.1`) for the core domain contracts (DI container, `Result`, `CancelToken`, use cases). These are pulled transitively — you do not import them directly.

Sources: [pubspec.yaml](pubspec.yaml#L1-L33), [.github/workflows/test.yml](.github/workflows/test.yml#L12-L29)

## Install

Add `zuraffa_tui` to your `pubspec.yaml`:

```yaml
dependencies:
  zuraffa: ^7.6.1
  zuraffa_tui: ^7.3.8
```

Then run:

```sh
dart pub get
```

The package exports a single barrel file — `package:zuraffa_tui/zuraffa_tui.dart` — that re-exports every public surface: the runtime entry point, screen abstractions, widget library, DI resolver, key bindings, theme vocabulary, TTY guard, binding implementations, and the theater command. You never need a second import.

Sources: [README.md](README.md#L24-L30), [lib/zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L27)

## Architecture at a Glance

The following diagram shows how the pieces connect when you call `ZuraffaTui.run`:

```mermaid
graph TD
    A["Your main()"] -->|"ZuraffaTui.run(rootScreen)"| B["TTY Guard"]
    B -->|"stdout is TTY"| C["_ZuraffaTuiRoot wrapper"]
    B -->|"not a TTY"| D["TuiNonTtyException thrown"]
    C -->|"injects DI + theme + keys"| E["nocterm.runApp"]
    E --> F["Your Screen.build()"]
    F --> G["Widget tree rendered to terminal"]
```

The **TTY guard** runs first — if stdout is piped or redirected, the runtime throws `TuiNonTtyException` immediately rather than hanging. On success, a root wrapper injects your DI container, theme, and key bindings into the build context, then hands control to nocterm's `runApp`, which owns the terminal I/O and event loop.

Sources: [lib/src/runtime/zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75), [lib/src/edge/tty_guard.dart](lib/src/edge/tty_guard.dart#L57-L83)

## Your First Screen

The simplest possible Zuraffa TUI is a single `Screen` subclass that returns a `Text` widget:

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

class HelloScreen extends Screen {
  const HelloScreen();

  @override
  Component build(BuildContext context) =>
      const Text('Hello, Zuraffa TUI!');
}

Future<void> main() async {
  await ZuraffaTui.run(const HelloScreen());
}
```

`Screen` is an abstract class extending nocterm's `StatelessComponent`. It is the root abstraction every developer starts from. The `build` method declares the component tree — the same declarative pattern you would expect from any modern UI framework.

Sources: [lib/src/core/component.dart](lib/src/core/component.dart#L1-L24), [README.md](README.md#L32-L40)

## Adding Interactivity with StatefulScreen

When your screen needs mutable state and keyboard input, subclass `StatefulScreen` instead. It gives you a `setState(() { ... })` re-render contract and an `onKey` callback:

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

class CounterScreen extends StatefulScreen {
  const CounterScreen();

  @override
  TuiScreenState createState() => _CounterState();
}

class _CounterState extends TuiScreenState {
  int _count = 0;

  @override
  Component buildScreen(BuildContext context) =>
      Text('count: $_count');

  @override
  void onKey(KeyboardEvent event) {
    if (event.logicalKey == LogicalKey.fromCharacter('j')) {
      _count++;
      setState(() {});
    }
  }
}
```

The framework automatically wraps your screen in a `Focusable` so it receives keyboard events. Your `onKey` override handles them; unhandled events bubble up to parent focusables. Call `setState` whenever `_count` changes to schedule a re-render.

Sources: [lib/src/core/stateful_screen.dart](lib/src/core/stateful_screen.dart#L1-L85)

## Widget Library Summary

The package ships a canonical widget set through a single barrel export. Most widgets are re-exports of nocterm primitives (insulating you from upstream API drift), plus three Zuraffa-specific additions:

| Widget | Origin | Purpose |
|---|---|---|
| `Text`, `Row`, `Column`, `Center`, `Divider`, `Spacer`, `Stack`, `SizedBox`, `Scrollbar` | nocterm re-export | Layout and text primitives |
| `ListView`, `TextField`, `Focusable`, `FocusScope`, `Navigator`, `ProgressBar` | nocterm re-export | Interactive and navigation widgets |
| `Table` | Zuraffa-specific | Fixed-header table with auto-sized columns |
| `GridView` | Zuraffa-specific | Fixed-column grid for small datasets |
| `Progress` | Zuraffa-specific | Progress bar with theme-driven status colors |
| `Container` | Zuraffa-specific (typedef) | Padding/border/decoration wrapper |
| `Scrollable` | Zuraffa-specific | Single-child scroll region |

Sources: [lib/src/widgets/widgets.dart](lib/src/widgets/widgets.dart#L1-L35), [lib/src/widgets/table.dart](lib/src/widgets/table.dart#L1-L68), [lib/src/widgets/grid_view.dart](lib/src/widgets/grid_view.dart#L1-L40), [lib/src/widgets/progress.dart](lib/src/widgets/progress.dart#L1-L28)

## Default Key Bindings

Every Zuraffa TUI ships with the same canonical key map. You can override individual actions but the action vocabulary is fixed:

| Action | Default Keys |
|---|---|
| `quit` | `q`, `Ctrl+C` |
| `confirm` | `Enter` |
| `cancel` | `Escape` |
| `navigateUp` / `navigateDown` / `navigateLeft` / `navigateRight` | Arrow keys |
| `focusNext` | `Tab` |
| `focusPrevious` | `Shift+Tab` |

Overrides follow a strict precedence: **app overrides** win over **plugin overrides**, which replace **defaults**. Unoverridden actions always retain their defaults.

Sources: [lib/src/input/key_bindings.dart](lib/src/input/key_bindings.dart#L94-L156)

## Verifying Your Setup

Run the same gate CI runs — locally:

```sh
dart pub get
dart analyze --fatal-infos
dart test
```

Or use the local CI script, which parses `.github/workflows/test.yml` at runtime and executes the exact same steps:

```sh
./scripts/local_ci.sh
```

The script faithfully reproduces the CI gate on macOS (the CI matrix also covers Ubuntu). It cannot reproduce GitHub secrets or `uses:` actions, but it prints what it skips rather than guessing.

Sources: [README.md](README.md#L53-L61), [scripts/local_ci.sh](scripts/local_ci.sh#L1-L57), [.github/workflows/test.yml](.github/workflows/test.yml#L24-L29)

## Project Structure

Here is the minimal layout you will interact with:

```
your_app/
├── pubspec.yaml              # add zuraffa_tui dependency here
├── bin/
│   └── main.dart             # your ZuraffaTui.run() call
└── lib/
    └── screens/
        └── hello_screen.dart  # your Screen subclass
```

Inside the `zuraffa_tui` package itself, the source is organized by responsibility:

```
lib/src/
├── runtime/       # ZuraffaTui.run() — boot and lifecycle
├── core/          # Screen, StatefulScreen, TuiScreenState
├── widgets/       # Table, GridView, Progress, Container, Scrollable
├── theme/         # ZuraffaTuiTheme, TuiColor, TuiEmphasis, TuiSpacing
├── input/         # KeyBindings, KeyAction, KeyBinding
├── di/            # TuiDiResolver (wraps ZuraffaDIContainer)
├── binding/       # Binding, StreamUseCaseBinding, RepositoryBinding
├── edge/          # TtyGuard, TuiException family, ResizeHandler
└── theater/       # TheaterCommand, TheaterScreen (TDD replay)
```

Sources: [lib/zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L27), [pubspec.yaml](pubspec.yaml#L1-L33)

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `TuiNonTtyException` on startup | stdout is piped or redirected | Run from a real terminal; redirect stderr only |
| `TuiEngineInitException` | nocterm cannot initialize (missing native deps) | Ensure your platform is supported; check nocterm installation |
| `UsageException` from CLI | Missing feature argument to `theater` | Pass a feature id: `dart run zuraffa_tui:zuraffa_tui theater <feature>` |
| Analyzer fails with `--fatal-infos` | Lint info-level issues treated as errors | Fix the info; the gate is strict by design |

Sources: [lib/src/edge/tty_guard.dart](lib/src/edge/tty_guard.dart#L34-L83), [bin/zuraffa_tui.dart](bin/zuraffa_tui.dart#L15-L28), [.github/workflows/test.yml](.github/workflows/test.yml#L26-L29)

## Where to Go Next

You now have a running TUI. Follow this reading progression to deepen your understanding:

1. **[Rendering Your First Screen](3-rendering-your-first-screen)** — build a multi-widget layout with `Row`, `Column`, and `Container`.
2. **[Adding State and Keyboard Input](4-adding-state-and-keyboard-input)** — wire `StatefulScreen` to real key events and `setState`.
3. **[Installation and the Mono-Version Policy](5-installation-and-the-mono-version-policy)** — understand the version constraints and the mono-repo policy.
4. **[Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle)** — go deeper on what `ZuraffaTui.run` does under the hood.
5. **[Widget Library Overview](16-widget-library-overview)** — a complete tour of every widget in the canonical set.