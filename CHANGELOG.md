## 8.0.0-dev.72 - 2026-12-30

Release 8.0.0-dev.72: core/codegen 8.0.0-dev.72, zorphy 3.11.8, zuraffa_ci 1.5.13, mutation_test 2.0.11, mutation_gate 0.20.2

## 8.0.0-dev.70 - 2026-12-28

Mono-version alignment to 8.0.0-dev.70 (zuraffa_core ^8.0.0-dev.70, zorphy 3.11.7, zuraffa_ci 1.5.12, mutation_gate 0.20.1, mutation_test 2.0.9).

## 8.0.0-dev.66 - 2026-12-25

8.0.0-dev.66 train line (core/codegen/zuraffa/flutter dev.66), zorphy 3.11.4, mutation_gate 0.19.0, mutation_test 2.0.7, zuraffa_ci 1.5.8.

## 8.0.0-dev.63 - 2026-12-23

dev.63 release: zorphy 3.11.2, zuraffa_ci 1.5.7, mutation_test 2.0.5, mutation_gate 0.18.7

## 8.0.0-dev.61 - 2026-12-23

dev.61 release: zorphy 3.11.1, zuraffa_ci 1.5.5, mutation_test 2.0.4, mutation_gate 0.18.6

## 8.0.0-dev.60 - 2026-12-22

dev.60 release: zorphy 3.11.0, zuraffa_ci 1.5.4, mutation_test 2.0.3, mutation_gate 0.18.5

## 8.0.0-dev.58 - 2026-12-21

### Changed
- Mono-version alignment to 8.0.0-dev.58: zuraffa_core floor ^8.0.0-dev.58; mutation toolchain floors (gate ^0.18.2, mutation_test ^2.0.2, ci ^1.5.2).

## 8.0.0-dev.47 - 2026-12-17

8.0.0-dev.47: zorphy 3.9.6 line alignment

## 8.0.0-dev.46 - 2026-12-17

8.0.0-dev.46: carry the closed-upstream fix #2156 so locked consumers can proceed

## 8.0.0-dev.45 - 2026-12-17

Zuraffa 8.0.0-dev.45: zorphy ^3.9.5, zuraffa_core ^8.0.0-dev.45

## Unreleased

Footer widgets (issue #9):
- Add `StatusBar`: left / centre / right slots painted with the theme's
  severity colors, clipped by display width (the right slot keeps the tail),
  with a `compact` mode that packs the centre slot against the left one and a
  `NO_COLOR` degradation that keeps terminal emphasis.
- Add `KeyHintBar`: `(keys, label)` pairs rendered as `[a] assign`, clipped
  from the right with an overflow marker instead of wrapping.
- Add `ContextKeyHints`: merges a screen's bindings with the active overlay's
  (overlay first, shadowing the screen) so the hint bar matches the live key
  map; `ContextKeyHints.fromKeyMap` reads it off a `KeyMap`'s active scopes.
Overlay and modal layer with focus trapping (issue #6):
- Add `OverlayHost` / `OverlayHostController`: a LIFO stack of overlays above
  the root screen (`push` / `pop` / `popAll`), a dimmed background, top-first
  key routing, Escape-to-dismiss (overridable per entry) and unhandled keys
  absorbed so nothing leaks to the screen underneath.
- Focus is restored on pop by construction: the background stays mounted and
  is only key-blocked, so the widget that had focus keeps it.
- Add `ConfirmDialog`: title, message, confirm/cancel labels and callbacks,
  built on the host; Tab or left/right move focus, Enter/Space activates the
  focused button, Escape cancels.

Dependency / family tree navigation (issue #14):
- Add `TreeView<T>`: a keyboard-navigable tree over visible rows with an
  expanded set, per-node status badges (`TreeStatus.open` / `locked` /
  `done`), optional trailing detail, and lazy children
  (`Future<List<T>> Function(T)`) that load once and show a loading marker.
  Arrow keys move/expand/collapse (cursor stays on the toggled node), Enter
  activates, and rows are virtualized through a lazy `ListView`.

Periodic refresh ticker (issue #17):
- Add `Ticker`: a drift-free periodic ticker on an injectable clock, pausable
  through `enabled` (one catch-up tick on resume) and cancelled by
  `dispose()`.
- Add `TickerScope`: shares one `Ticker` across a subtree through
  `TickerScope.of(context)` and rebuilds dependents on every tick.

Async action runtime (issue #15):
- Add `CommandState<T>`: sealed `idle | running | success | failure` family
  with `valueOrNull` / `errorOrNull` / `isRunning` helpers, so a `switch` is
  exhaustive without an `else`.
- Add `TuiCommand<T>`: runs an action with a `CancellationToken` and exposes
  `run()` / `cancel()` / `reset()`, applying a `CommandRunPolicy` (`ignore`
  drops a re-run while running, `queue` starts it after the current run
  settles).
- Add `TuiCommandRegistry` (pending-write tracking via `hasPending` /
  `canQuit`) and `FlashHost` / `FlashMessage` (transient status line with
  auto-clear).
- Add `CommandBuilder<T>`: renders the running state as an indeterminate
  progress bar and the settled state through the caller's builder, with the
  live flash above it.
- `TuiApp(commands:, onExitBlocked:)`: Escape/`q` at the root refuses to quit
  while a write is pending and calls `onExitBlocked` instead of
  `onExitAtRoot`.

App shell and screen router (issue #16):
- Add `TuiApp`: a route table (`name -> screen builder` for any
  `nocterm.Component`, stateless or stateful), a navigation stack
  (`push` / `pop` / `replace`), shared session state injected through
  `TuiSessionScope` (`updateSession(...)` publishes a mutation),
  Escape/`q` back handling with `onExitAtRoot`, app- and route-scoped
  overlays, and `--route` deep links through `TuiApp.fromConfig` /
  `TuiEntry`.

- Documented the `equatable` 2 vs 3 conflict with `zuraffa_codegen` and the
  verified `dependency_overrides: equatable: ^3.0.0` workaround (#32).

Mouse support (issue #20):
- `--mouse` / `ZURAFFA_TUI_MOUSE` opts a TUI into terminal mouse reporting
  (default off). When off, the runtime gates the mouse-enable escape sequences
  so native text selection keeps working; restore sequences always pass, so
  the terminal is left clean on exit.
- `MouseTarget`: a hit-test wrapper with `onClick`, `onDoubleClick` and
  `onScroll`; `CellPosition` / `DisplayCells` map terminal cells to characters,
  wide characters included.
- `SelectableList` selects a row on click and activates on double click;
  `Table` reports row clicks and double clicks.

- `TuiEntry` CLI entry scaffold (#25): `-h` / `--help` / `--version` work off a
  TTY, a piped stdout is refused with an actionable message and a non-zero
  exit, SIGINT / SIGTERM shut down cooperatively (final frame flush, tracked
  writes settled or reported, terminal restored, exit 0), and an uncaught
  error restores the terminal and exits non-zero. Configured through
  `TuiEntryConfig`; the terminal / output / signal / runner seams are
  injectable.

App config and file logging (issue #24):
- Add `TuiConfig`: runtime knobs resolved from CLI args > environment >
  optional JSON/TOML file > defaults, with typed accessors, `resolveTheme()`
  and a `--help` renderer (`--pool-url`, `--token-source`,
  `--refresh-period`, `--theme`, `--log-level`, `--log-file`, `--config`).
- Add `TuiLog`: leveled (debug/info/warn/error) file logger with size-based
  rotation that never writes to the terminal. Default path:
  `~/.zuraffa_tui/logs/zuraffa_tui.log`.
- `ZuraffaTui.run(..., config: ...)` installs the logger, publishes the config
  and logger on the `ZfaContext` metadata (`context.tuiConfig` /
  `context.tuiLog`), and answers `--help` before booting the terminal.

NO_COLOR/ASCII fallback and display-width aware layout (issue #22):
- Add `TuiCapabilities` (`detect(env)` / `current`) modelling color depth
  (`trueColor` / `ansi256` / `ansi16` / `none`), Unicode, mouse and OSC 8
  support, honoring `NO_COLOR`, `TERM=dumb`, `FORCE_COLOR`, `COLORTERM`, `TERM`
  and the locale (`ZURAFFA_TUI_ASCII` forces the ASCII fallback).
- Add `TuiGlyphs` (`unicode` / `ascii` vocabularies, `forCapabilities`,
  `toAscii`) and the display-width text helpers `displayWidth`, `clip`, `pad`,
  `fit` and `wrap`.
- `TuiColor` gains `dim` / `reverse` emphasis plus `toAnsi(caps)` / `apply`;
  `ZuraffaTuiTheme.degrade(caps)` collapses semantic tokens to
  bold/dim/reverse on terminals without color. `Table` and `SelectableList`
  measure cells instead of `String.length`, and `Progress` renders
  capability-matched bar glyphs.

v8 kernel migration (issue #4) — **BREAKING**:
- Depend on `zuraffa_core: ^8.0.0-dev.33`; drop `zuraffa` and `get_it`.
- Removed the `zuraffa_tui` executable and four public exports
  (`theaterCommand`, `TuiDiResolver`, `StreamUseCaseBinding`,
  `UseCaseResultBinding`); `ZuraffaTui.run`'s DI surface is now the v8
  `ZfaContext`/ports. The release therefore needs a major version, not a
  patch.
- `TuiModule implements ZfaModule` (id/dependsOn/registerDescriptors/configure/
  start/stop) replaces the `GetIt`-backed `TuiDiResolver` and
  `ZuraffaDIContainer`; ports are constructor-injected.
- `Binding` moves to `ZfaContext`/`CancellationToken`/`Result`/`AppFailure`;
  `StreamPortBinding`/`RequestPortBinding` replace the v7 use-case bindings.
- Removed the TDD theater replay CLI: it depended on v7 `zuraffa` tdd internals
  that v8 no longer ships (`zfa tdd` now exposes `verify` only).

## 8.0.0-dev.40

- v8 lockstep: package version `8.0.0-dev.40`, `zuraffa_core: ^8.0.0-dev.40`.
- CI governance: strict `analysis_options.yaml`, `dart_test.yaml`
  (`concurrency: 2`), the `api.txt` public-API golden, and the
  `zuraffa_mutation_gate` 100% mutation gate.

## 7.6.1 - 2026-11-20

7.6.1: pub.dev score improvements across the fleet — added a pana-recognized example/README.md to 12 packages (zuraffa_observability, session, storage, graphql, minio, tui, ffi, vendure, flutter, inappwebview, ocr, purchase); cleared all analyzer infos in zuraffa and zuraffa_flutter (deprecated flutter/material.dart -> material_ui, withOpacity -> withValues) for 50/50 static analysis.

## 7.6.0 - 2026-11-19

Fleet release 7.6.0: zuraffa_observability moves its OTel base to dartastic_opentelemetry with a sealed test-capture seam + facade re-exports (issue #4); zuraffa_vendure + zuraffa_graphql adopt graphql_plus ^5.3.0; fleet-wide zorphy/zorphy_annotation raised to ^2.5.1 with all entities regenerated from scratch.

## 7.5.0 - 2026-11-15

Release 7.5.0: Signal-backed view-state migration template with SignalScope ownership (#2076); signal listener/subscription cleanup on eager-delivery throw (#2081, #2083); UseCase/StreamUseCase catch-all SEVERE logs now carry the cause (#2077, #2079); dependencies upgraded and pinned to latest resolvable.

## 7.4.2 - 2026-11-13

- Mono-version fleet alignment to 7.4.2; internal dependencies refreshed; xml override 7.1.0.

## 7.4.1 - 2026-11-11

Fleet release 7.4.1: core adds zfa tunnel (Cloudflare-hosted MCP servers), MCP streamable-HTTP transport with usecase tools, blocking lifecycle hooks (#2032), typed tool param coercion (#2061); whole fleet mono-aligned to 7.4.1.

## 7.3.6 - 2026-11-02

- Mono-version fleet alignment to 7.3.6; internal dependencies refreshed; xml override 7.1.0.

## 7.3.2 - 2026-10-31

Mono-version fleet alignment to 7.3.2: outbound send port lands in zuraffa_intents (shareText/shareFiles behind ShareIntentService); the whole family ships at one version.

# Changelog

## 7.3.0 - 2026-10-28

- Initial release: the TUI runtime extracted from `zuraffa` 7.3.0 (issue
  arrrrny/zuraffa#393, completing the #1661 dependency trim). Screens,
  widgets, theme, key bindings, tty guard, DI resolver, use-case bindings,
  and the TDD theater replay (`dart run zuraffa_tui:zuraffa_tui theater`).
- `zfa make --with=tui` (core) now emits screens importing
  `package:zuraffa_tui`; generated projects depend on this package instead
  of the core carrying nocterm.
