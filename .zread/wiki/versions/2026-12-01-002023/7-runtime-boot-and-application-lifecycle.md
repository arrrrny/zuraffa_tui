This page explains how a Zuraffa application moves from a `main` entry point to a running terminal UI, and then through orderly shutdown. It focuses on the boot sequence, the TTY contract, how dependencies are resolved, and the boundary between the plugin's runtime behavior and the caller's root screen.

## Architectural Overview
The boot architecture is a **thin, single-shot entry point over nocterm's engine**. The caller does not manage the terminal, the event loop, or teardown; it hands a root `Screen` to `ZuraffaTui.run`, which resolves defaults, enforces the interactive-terminal contract, wraps the screen in an internal root component, and gives control to `nocterm.runApp`. The plugin owns the application lifecycle; the caller only supplies the root screen and optional configuration.

```mermaid
flowchart TD
    A[caller main] --> B[ZuraffaTui.run rootScreen]
    B --> C[resolve di / theme / keys defaults]
    C --> D{TtyGuard.requireTty}
    D -->|not a TTY| E[throw TuiNonTtyException]
    D -->|TTY ok| F[wrap in _ZuraffaTuiRoot]
    F --> G[nocterm.runApp enableHotReload false]
    G --> H[render root Screen.build]
    H --> I[await shutdown]
```

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L41-L76), [tty_guard.dart](lib/src/edge/tty_guard.dart#L57-L83)

## Process Entrypoint
The package ships a companion CLI at `bin/zuraffa_tui.dart`, but that binary is **not** the TUI boot path — it is the `zuraffa_tui` command runner (`theater` command today). A TUI application boots by calling `ZuraffaTui.run(rootScreen, {di, theme, keys})` from its own `main`; the runtime is a library entry point, not something the CLI starts on your behalf.

Sources: [zuraffa_tui.dart](bin/zuraffa_tui.dart#L1-L28), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L44-L54)

## Configuration Resolution
`run` resolves three optional inputs to concrete defaults before any terminal work begins. Each `null` argument falls back to a documented default, so the minimal call `ZuraffaTui.run(screen)` is fully valid while production callers can inject their own composition.

| Parameter | Default when `null` | Contract |
|---|---|---|
| `di` | `ZuraffaDIContainer()` (wraps `GetIt.instance`) | Caller's existing container; the TUI never creates its own (FR-008) |
| `theme` | `ZuraffaTuiTheme.defaultTheme()` | Shared theme applied to every screen (FR-005) |
| `keys` | `KeyBindings.defaults()` | Canonical bindings with plugin/app override precedence (FR-006) |

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L55-L57), [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L29-L44)

## The TTY Contract
Before constructing any component, `run` calls `const TtyGuard().requireTty()`. The guard checks `stdout.supportsAnsiEscapes` and `stdout.hasTerminal`; when stdout is piped or redirected it throws `TuiNonTtyException` with an actionable message instead of hanging or corrupting output (FR-009). Apps that prefer a non-interactive fallback call `isTty()` directly and branch. Engine-init and resize edge cases surface as `TuiEngineInitException` and `ResizeHandler` respectively, all under the common `TuiException` base so a caller can catch the family with one handler.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L18-L83), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L59-L63)

## Mount Sequence
Once the guard passes, `run` constructs an internal `_ZuraffaTuiRoot` around the caller's screen, passing the resolved `di`, `theme`, and `keys`. It then awaits `nocterm.runApp(wrapped, enableHotReload: false)`. nocterm owns the actual terminal I/O and event loop; the returned `Future` completes when the TUI shuts down — because the user triggered the standard quit action, because `di`'s root `CancelToken` was cancelled, or because of an unrecoverable error.

This ordering matters: defaults are resolved first, the TTY contract is enforced second, and only then is the root wrapped and handed to the engine. The runtime does not catch failures in this sequence — a guard or engine failure propagates to the caller.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L65-L75)

## The Root Wrapper and Session Scope
`_ZuraffaTuiRoot` is a private `nocterm.StatelessComponent` that mounts the TUI session scope above the caller's root screen. Its `build` returns a `nocterm.Builder` around the child, so descendant `Screen`s resolve `Theme.of(context)`, `KeyBindings.of(context)`, and `ZuraffaDIContainer.of(context)` from their `nocterm.BuildContext` without global access. The wrapper is the single seam where the plugin injects its cross-cutting services into the widget tree.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L78-L101)

## Shutdown and Resource Invariants
Shutdown is owned by nocterm: `runApp` returns a `Future` that completes on quit, cancellation, or unrecoverable error, and `run` simply awaits it. Because the plugin holds no separate terminal handle — `TtyGuard` only inspects `stdout`, and the engine owns the terminal lifecycle — there is no second teardown path to keep in sync. The caller's only lifecycle responsibility is to supply a `di` whose root `CancelToken` it can cancel to request shutdown.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L46-L75), [tty_guard.dart](lib/src/edge/tty_guard.dart#L57-L83)

## Operational Summary
The lifecycle is best understood as a **guarded boot pipeline with engine-owned teardown**. Applications should treat `ZuraffaTui.run` as the single entry into the runtime, supply their own `ZuraffaDIContainer` for production composition, and rely on the standard quit action (or `CancelToken` cancellation) for shutdown. For the next step in the architecture track, continue with [Insulating Apps from nocterm API Drift](8-insulating-apps-from-nocterm-api-drift) to see how the runtime's terminal-facing edges are isolated from upstream API changes.