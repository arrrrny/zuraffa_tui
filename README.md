<!-- ZURAFFA-LAUNCH-PROMO (valid until Dec 1, 2026) -->
## 🦒 [Zuraffa Browser](https://zuraffa.com) — now live

<div align="center">
  <a href="https://zuraffa.com"><img src="https://zuraffa.com/img/zuraffa-browser-home.jpg" alt="Zuraffa Browser — 10 Browsers. One window." width="800"></a>
</div>

**[Zuraffa Browser](https://zuraffa.com)** — the multi-tasking browser for AI agents & humans — is live on the [Mac App Store](https://apps.apple.com/app/id6811352058).

🎁 **Launch offer: 6 months free with code `ZURAFFA`** — no credit card, no subscription, no payment. Redeem in-app until **Dec 1, 2026**.

---

# zuraffa_tui

Pure-Dart terminal UI runtime for [Zuraffa](https://zuraffa.com) — nocterm-based
screens, widgets, capability-port bindings, and the `TuiModule` composition unit
for the v8 kernel (`zuraffa_core`).

Extracted from the `zuraffa` core package ([zuraffa#393](https://github.com/arrrrny/zuraffa/issues/393)):
apps that never render a TUI no longer inherit `nocterm` and its dependency
tree (~25 transitive packages, including `equatable ^2`, which conflicted with
`equatable ^3` apps).

## Install

The `v8` API documented in this README ships on the upcoming `8.0.0-dev`
line; `7.6.1` is the current published version (the v7 surface). This
repository is cut at `8.0.0-dev.40`.

```yaml
dependencies:
  zuraffa_core: ^8.0.0-dev.40
  zuraffa_tui: ^7.6.1
```

## Compatibility: `equatable` 2 vs 3

`zuraffa_tui` renders through `nocterm`, and `nocterm` 0.9.0 (the latest
release) depends on `equatable ^2.0.3`. A package that needs `equatable ^3`
cannot resolve in the same graph — `zuraffa_codegen`, for example, pulls it in
through `cli_completion ^0.7.0`:

```
Because zuraffa_codegen >=8.0.0-dev.23 depends on cli_completion ^0.7.0 which depends on equatable ^3.0.0, zuraffa_codegen >=8.0.0-dev.23 requires equatable ^3.0.0.
And because every version of zuraffa_tui from path depends on nocterm ^0.9.0 which depends on equatable ^2.0.3, zuraffa_codegen >=8.0.0-dev.23 is incompatible with zuraffa_tui from path.
```

Until `nocterm` widens its `equatable` constraint, add an override in the
**consuming app** (the root package):

```yaml
dependency_overrides:
  equatable: ^3.0.0
```

Compatibility note: `zuraffa_tui`'s test suite passes against `equatable` 3.x
(133 tests on Dart 3.14). The override applies to the whole graph, so remove it
as soon as `nocterm` allows `equatable ^3`. It cannot live in `zuraffa_tui`
itself: pub ignores `dependency_overrides` declared by a dependency, so only
the root package's override takes effect.

Apps that never render a TUI do not need `zuraffa_tui` at all, so they avoid
the conflict by not depending on it.

## Usage

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

Future<void> main() async {
  await ZuraffaTui.run(const HelloScreen());
}
```

The `zfa make --with=tui` generator (in core) emits list/detail screens bound
to an entity's use cases; the generated code imports this package.

## Entry point

`TuiEntry` is the reusable `main` of a TUI app: it owns the command line
(`-h` / `--help` / `--version` work without a TTY), refuses a piped stdout with
an actionable message instead of hanging, and restores the terminal on every
exit path — clean exit, SIGINT / SIGTERM, or an uncaught error:

```dart
Future<void> main(List<String> args) async {
  exitCode = await TuiEntry().run(const HelloScreen(), args: args);
}
```

Configure it with `TuiEntryConfig` (app name and version, the `ZfaContext`,
theme, key bindings, shutdown budgets). The process seams (`TuiTerminal`,
`TuiOutput`, `TuiSignals`, the screen runner) are constructor-injectable for
tests.

## Module

`TuiModule` is the `ZfaModule` composition unit of the runtime: it registers no
entities, configures no store adapters, enforces the non-TTY contract in
`start`, and tears down idempotently in `stop`. Inject the theme and key
bindings through its constructor:

```dart
final module = TuiModule(
  theme: ZuraffaTuiTheme.defaultTheme(),
  keys: KeyBindings.defaults(),
);
```

## App shell and router

`TuiApp` is the root of a multi-screen console: a route table, a navigation
stack and the shared session state every screen reads back.

```dart
final app = TuiApp(
  state: BoardState(), // caller-owned, injected into every screen
  routes: {
    'tasks': (request) => TasksScreen(id: request.argument),
    'lanes': (_) => const LanesScreen(),
  },
);
await ZuraffaTui.run(app);
```

- `TuiAppState` owns the stack: `push('tasks/123')`, `pop()` and
  `replace(...)`. The longest registered route prefix matches, and the rest of
  the path is the request `argument`.
- Every screen is mounted under a `TuiSessionScope`: `TuiSessionScope.of(context)`
  returns the shared `state` object and the router. `TuiAppState.updateSession(...)`
  publishes a mutated state and rebuilds the screens reading it.
- `HomeRoute` is the default root screen. Escape and `q` pop the stack, and at
  the root they invoke `TuiApp.onExitAtRoot`.
- `--route tasks/123` deep-links at startup: `TuiConfig.route` carries it,
  `TuiApp.fromConfig(config, ...)` applies it, and `TuiEntry` forwards it to a
  `TuiApp` root. Home stays beneath it, so back returns home.
- `showOverlay(...)` hosts overlays above the current screen: app-scoped
  entries survive navigation, route-scoped entries are removed with the route
  that opened them.

## What the toolkit gives you

| Surface | Use it for | Entry point |
| --- | --- | --- |
| Runtime | Boot a TUI and restore the terminal on every exit path | `ZuraffaTui.run`, `TuiEntry` |
| App shell | Route table, navigation stack, shared session state, overlay host | `TuiApp`, `TuiSessionScope` |
| Key map | Layered scopes, prefix sequences, digit slots, live hints | `KeyMap`, `KeyScope`, `KeyBindings` |
| Widgets | Table, selectable list, sidebar/detail split, resizable split pane, progress, scroll, grid, links, overlay/modal host | `Table`, `SelectableList`, `SidebarDetail`, `SplitPane`, `Progress`, `Scrollable`, `GridView`, `LinkText`, `OverlayHost`, `ConfirmDialog` |
| Theme | Semantic colors, emphasis and spacing tokens | `ZuraffaTuiTheme` |
| Logging | File-backed diagnostics that never touch the screen | `TuiLog` |
| Module | Compose the runtime as a v8 `ZfaModule` | `TuiModule` |

## Walkthrough: the operator console example

[`example/main.dart`](example/main.dart) is a runnable operator console built
entirely from in-memory fake data (no network, no pool, no Flutter):

```sh
dart run example/main.dart
# j/k move · a actions · r run · c clear log · q quit
```

Each piece of the console maps to one surface:

- **Master-detail** — `SidebarDetail` splits a `Table` of fake tasks from the
  detail pane; the selected row is marked by the caller, and
  `Table.onRowClick` keeps mouse selection in sync. `SplitPane` is the
  resizable version: the separator is focusable (`Tab`), arrow keys resize
  within per-pane min/max bounds, `c` collapses the sidebar to a one-line
  summary and restores its width on expand, and it works horizontally or
  vertically with fixed or percentage sizing.
- **Action menu overlay** — `a` pushes `KeyScope.overlay('actions')` and calls
  `TuiAppState.showOverlay` (reached through `TuiSessionScope.of(context)`),
  so the menu floats above the console and its bindings take precedence.
- **Confirm dialog + fake async command** — choosing a `ConsoleCommand` with
  `confirm: true` swaps the overlay to the confirm scope; `y` awaits the
  command's `Future`, which flips a task's state after
  `OperatorConsoleScreen.commandDelay`.
- **Streaming log viewer** — a fake ticker (`Timer.periodic`) calls
  `tickLog`, appending one line per tick to a `ListView` in the detail pane.
- **Status bar and hint bar** — the status line reports the last command, and
  the hint bar renders `KeyMap.hints()` for whichever scopes are active, so
  the hints change when the overlay opens.

## Configuration and logging

A TUI owns the alternate screen, so diagnostics must not go to the terminal
and runtime knobs must not be baked into code. `TuiConfig` resolves them from
four sources, in descending precedence: CLI args > environment > an optional
JSON/TOML file > defaults.

```dart
Future<void> main(List<String> args) async {
  final config = TuiConfig.load(args: args);
  if (config.helpRequested) {
    print(config.renderHelp());
    return;
  }
  await ZuraffaTui.run(const HelloScreen(), config: config);
}
```

| Flag | Environment | Default |
| --- | --- | --- |
| `--pool-url` | `ZURAFFA_TUI_POOL_URL` | `https://127.0.0.1:8888` |
| `--token-source` | `ZURAFFA_TUI_TOKEN_SOURCE` | `env` |
| `--refresh-period` | `ZURAFFA_TUI_REFRESH_PERIOD` | `1s` |
| `--theme` | `ZURAFFA_TUI_THEME` | `default` |
| `--log-level` | `ZURAFFA_TUI_LOG_LEVEL` | `info` |
| `--log-file` | `ZURAFFA_TUI_LOG_FILE` | `~/.zuraffa_tui/logs/zuraffa_tui.log` |
| `--mouse` | `ZURAFFA_TUI_MOUSE` | `false` |
| `--config` | `ZURAFFA_TUI_CONFIG` | (none) |

`ZuraffaTui.run(..., config: ...)` installs a `TuiLog` writing to
`--log-file` (default `~/.zuraffa_tui/logs/zuraffa_tui.log`, rotated by size
keeping the newest `maxFiles` files) and publishes both the config and the
logger on the `ZfaContext` metadata: read them with `context.tuiConfig` and
`context.tuiLog`. The logger never writes to stdout/stderr.

## Development

```sh
dart pub get
dart test
dart analyze
```

CI: see `.github/workflows/test.yml` (Linux + macOS).
