---
schema_version: 1
repo: arrrrny/zuraffa_tui
layout: single-dart
primary_package: zuraffa_tui@8.0.0-dev.66
generated_from_commit: b77dbc4
existing_example_status: non-pubdev
packages:
  - name: zuraffa_tui
    path: .
    kind: dart
    example_dir: example
    entrypoint: example/bin/zuraffa_tui_example.dart
total_requirements: 15
---

# Example Plan — zuraffa_tui

## 1. Package Mission, Ecosystem Role & Repo Rules

- **Mission**: `zuraffa_tui` is the pure-Dart terminal UI runtime for Zuraffa v8 (built on `nocterm_plus` with `equatable ^3`), providing screens, declarative widgets, multi-screen app routing, layered key maps, capability-port bindings, command/flash registries, file-backed logging, terminal capability detection, display-width utilities, and the `TuiModule` composition unit for `zuraffa_core`.
- **Ecosystem role**: Pure-Dart TUI runtime extracted from `zuraffa` (`arrrrny/zuraffa#393`). Depends on `nocterm_plus` (`^0.9.0`), `zuraffa_core` (`^8.0.0-dev.58`), `zorphy_annotation` (`^3.11.4`), and `meta` (`^1.19.0`). Consumed by `zfa make --with=tui` generated apps and `zuraffa_commerce/example/bin/commerce_tui.dart`.
- **Package & barrel inventory**:
  - Single pure-Dart package: `zuraffa_tui` (`8.0.0-dev.66`).
  - Public barrel: `lib/zuraffa_tui.dart` — **199 total symbols** (**167 primary symbols** + **32 Zorphy companion symbols** across **8 parents**: `KeyBinding`, `KeyBindings`, `TuiColor`, `TuiConfig`, `TuiEmphasis`, `TuiSpacing`, `TuiStatusColors`, `ZuraffaTuiTheme`), plus **19 re-exported `nocterm_plus` symbols** (13 layout/style primitives + 6 interactive widgets).
  - Source modules: **14 runtime/widget modules** plus `module` (**15 scan groups total**: `binding`, `command`, `config`, `core`, `edge`, `entry`, `input`, `logging`, `module`, `routing`, `runtime`, `terminal`, `text`, `theme`, `widgets`).
  - CLI entrypoints: 0.
- **Mandatory repo rules** (from `AGENTS.md` and `~/.agents/AGENTS.md`):
  - **No `equatable ^2` or committed `dependency_overrides`**: rely on `nocterm_plus` (`equatable ^3`).
  - **No stdout/stderr logging**: `TuiLog` writes exclusively to rotated log files so the alternate screen is never corrupted.
  - **Zorphy CLI rule**: never hand-write `$Entity` specs or hand-edit `*.zorphy.dart` parts.
  - **Test concurrency cap**: always run `dart test -j 2`.
  - **Misfire rule**: stop on any real misfire, file an issue via `/oracle-create-issue` (against `arrrrny/zuraffa_tui` or `arrrrny/zuraffa`), and record minimal isolated workarounds.
  - Spelling rule: GitHub owner is `arrrrny` (exactly four `r`s).

## 2. Current Example Audit & Pub.dev Compliance Gap

| Check | Current State | Required Target | Gap? |
| ----- | ------------- | --------------- | ---- |
| Example directory location | `example/` present at repo root | Pub.dev-discoverable `example/` at repo root | No |
| `example/pubspec.yaml` | **MISSING** (`non-pubdev` — `example/main.dart` only runs from the repo root package!) | Add `example/pubspec.yaml` with `publish_to: none` and `zuraffa_tui: path: ../` | **Yes (critical)** |
| `example/README.md` | Present (41 lines) covering the operator console demo and 2 tiny snippets | Full feature × surface × assertion table covering all 15 groups + offline run commands | **Yes** |
| Entrypoint | `example/main.dart` (631 lines) — operator console using fake in-memory data | Keep `example/main.dart` runnable AND add self-verifying `example/bin/zuraffa_tui_example.dart` exiting 0 on `ALL CHECKS PASSED` | **Yes** |
| Headless verification test | Root has `test/src/example/operator_console_test.dart`; `example/test/` is missing | `example/test/example_verification_test.dart` passing offline under `dart test -j 2` with zero TTY | **Yes** |
| Primary API coverage | **13 / 167 primary symbols covered** (154 uncovered) | 167 / 167 primary symbols across all 15 scan groups | **Yes** |

### Existing `example/` Coverage Summary

- **Already covered (13 symbols in `example/main.dart`)**: `StatefulScreen`, `TuiScreenState`, `TuiEntryConfig`, `TuiEntry`, `KeyScope`, `KeyMap`, `TuiApp`, `TuiAppState`, `TuiSessionScope`, `Table`, `Container`, `SidebarDetail`, `OverlayHost`.
- **Uncovered (154 symbols)**: all of `binding` (14), `command` (11), `config` (4 + 4 companions), `edge` (5), `logging` (2), `module` (1), `runtime` (11), `terminal` (12), `text` (8), `theme` (7 + 20 companions), plus `Screen`, 8 `entry` symbols, 13 `input` symbols, 12 `routing` symbols, and 45 `widgets` symbols.

## 3. Execution & Verification Harness

```bash
cd example
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart run bin/zuraffa_tui_example.dart
dart test -j 2
```

- **Exit-code & output contract**: Prints `[PASS] REQ-XX: <title>` for each requirement, `[WORKAROUND arrrrny/<repo>#N]` or `[BLOCKED arrrrny/<repo>#N]` if an issue was filed, and ends with `ALL CHECKS PASSED` (exit 0). Any unexpected assertion failure exits non-zero.
- **Offline determinism strategy**: Runs completely without a live TTY, network, or external pool. `TuiEntry` uses fake `TuiTerminal`, `TuiOutput`, `TuiSignals`, and `TuiScreenRunner` seams; `HttpStreamSource`/`IoHttpStreamTransport` bind to an ephemeral loopback `HttpServer` (`127.0.0.1:0`) or custom `HttpStreamTransport` fake; `TuiLog` and `TuiConfigAccess` read/write inside `Directory.systemTemp.createTempSync`; `ProcessUrlOpener` uses an injected `ProcessStarter` fake; `Ticker` uses deterministic virtual/fake scheduling.

## 4. Exhaustive Requirements Matrix

| ID | Package / Barrel | Feature Area | Public Surface | Core Assertions | Status |
| -- | ---------------- | ------------ | -------------- | --------------- | ------ |
| REQ-01 | `zuraffa_tui` / `zuraffa_tui.dart` | `core` & `runtime` | `Screen`, `StatefulScreen`, `TuiScreenState`, `ZuraffaTui`, `TuiRuntimeMetadata`, `TuiContextMetadata`, `MouseReporting`, `MouseReportingBackend`, `SignalBuilder`, `Ticker`, `TickerCancel`, `TickerSchedule`, `TickerPhase`, `TickerScope` | Context metadata, mouse reporting toggle, signal rebuilds, and ticker cancel/phase lifecycle work deterministically | PASS |
| REQ-02 | `zuraffa_tui` / `zuraffa_tui.dart` | `entry` & `edge` | `TuiEntry`, `TuiEntryConfig`, `TuiExitCode`, `TuiTerminal`, `TuiOutput`, `TuiSignals`, `TuiScreenRunner`, `ProcessTuiTerminal`, `StdioTuiOutput`, `ProcessTuiSignals`, `TuiException`, `TuiNonTtyException`, `TuiEngineInitException`, `TtyGuard`, `ResizeHandler` | `--help`/`--version` run without TTY; piped stdout returns non-zero with actionable error; terminal restores on exit/signal/error | PASS |
| REQ-03 | `zuraffa_tui` / `zuraffa_tui.dart` | `module` & `logging` | `TuiModule`, `TuiLog`, `TuiLogLevel` | `TuiModule` enforces non-TTY contract & idempotent `stop()`; `TuiLog` writes/rotates temp files and never writes stdout/stderr | PASS |
| REQ-04 | `zuraffa_tui` / `zuraffa_tui.dart` | `config` | `TuiConfig` (+ 4 companions), `TuiConfigKey`, `TuiConfigException`, `TuiConfigAccess` | Precedence CLI > env > file > defaults; `--help` renders; invalid values throw typed `TuiConfigException`; companion round-trip | PASS |
| REQ-05 | `zuraffa_tui` / `zuraffa_tui.dart` | `theme` | `TuiColor`, `TuiEmphasis`, `TuiSpacing`, `TuiStatusColors`, `ZuraffaTuiTheme` (+ 20 companions), `TuiColorBehavior`, `ZuraffaTuiThemeDefaults` | Default theme builds, color behavior helpers compute, all 5 Zorphy parents round-trip wire/`copyWith`/equality | PASS |
| REQ-06 | `zuraffa_tui` / `zuraffa_tui.dart` | `input` | `KeyBinding`, `KeyBindings` (+ 8 companions), `KeyBindingsBehavior`, `KeyAction`, `KeyScope`, `AppKeyScope`, `ScreenKeyScope`, `OverlayKeyScope`, `KeyDispatch`, `KeyConflict`, `KeyHint`, `KeyMap`, `ContextKeyHints`, `DisplayCells`, `CellPosition` | Layered scope precedence, prefix sequences, conflict reporting, live hints, and display-cell hit-testing | PASS |
| REQ-07 | `zuraffa_tui` / `zuraffa_tui.dart` | `routing` | `TuiApp`, `TuiAppState`, `TuiOverlayScope`, `HomeRoute`, `TuiScreenBuilder`, `TuiRouteRequest`, `TuiRouteIntent`, `TuiRoutePush`, `TuiRoutePop`, `TuiRouteReplace`, `TuiRouteOutcome`, `TuiRouteApply`, `TuiRoutePipeline`, `TuiSessionScope`, `TuiSessionContext` | Longest-prefix match with `argument`, deep-link `--route`, push/pop/replace intents, route- vs app-scoped overlays | PASS |
| REQ-08 | `zuraffa_tui` / `zuraffa_tui.dart` | `command` | `TuiCommand`, `TuiCommandRegistry`, `CommandState`, `CommandIdle`, `CommandRunning`, `CommandSuccess`, `CommandFailure`, `CommandRunPolicy`, `FlashKind`, `FlashNotice`, `FlashNotifier` | Command registry dispatch, run policy gating, full `CommandState` transitions, and `FlashNotifier` emission | PASS |
| REQ-09 | `zuraffa_tui` / `zuraffa_tui.dart` | `binding` | `BindingState`, `Binding`, `StreamPortBinding`, `RepositoryBinding`, `RequestPortBinding`, `HttpStreamStatus`, `HttpBackoff`, `HttpStreamResponse`, `HttpStreamTransport`, `IoHttpStreamTransport`, `HttpStreamSource`, `HttpStreamException`, `TuiRequestPort`, `TuiStreamPort` | Repository/request/stream bindings drive `BindingState`; loopback HTTP stream transport supports reconnect backoff | PASS |
| REQ-10 | `zuraffa_tui` / `zuraffa_tui.dart` | `terminal` | `TuiColorDepth`, `TuiCapabilities`, `TerminalCapabilities`, `TuiClipboardException`, `osc52Sequence`, `copyToClipboard`, `TuiGlyphs`, `osc8`, `UrlOpener`, `ProcessUrlOpener`, `ProcessStarter`, `openerCommand` | Color depth/capability detection, OSC 52 clipboard & OSC 8 hyperlink sequences, fake `ProcessStarter` URL opening | PASS |
| REQ-11 | `zuraffa_tui` / `zuraffa_tui.dart` | `text` | `DisplayUnit`, `displayWidth`, `clip`, `clipTail`, `pad`, `fit`, `wrap`, `displayUnits` | Handles ASCII, wide CJK/emoji, and ANSI escape sequences accurately across clip/pad/fit/wrap | PASS |
| REQ-12 | `zuraffa_tui` / `zuraffa_tui.dart` | `widgets` (display & nav) | `Table`, `DataTable`, `DataTableColumn`, `DataTableCell`, `Progress`, `Container`, `Scrollable`, `GridView`, `SelectableList`, `TreeStatus`, `TreeView`, `TabBar`, `TabPage`, `TabView`, `LinkText` + 19 `nocterm_plus` re-exports | Renders tables, data tables, progress, grids, trees, tabs, links, selectable lists without throwing | PASS |
| REQ-13 | `zuraffa_tui` / `zuraffa_tui.dart` | `widgets` (split & logs) | `SidebarDetail`, `SplitPane`, `SplitPaneSizing`, `SplitPaneFocus`, `LogSeverity`, `LogLine`, `LogLineParser`, `LogLineParsers`, `LogBuffer`, `LogViewer` | Resizable/collapsible `SplitPane` bounds, ring-buffered `LogBuffer`, structured log parsing, follow/filter in `LogViewer` | PASS |
| REQ-14 | `zuraffa_tui` / `zuraffa_tui.dart` | `widgets` (forms, overlays & chrome) | `TuiTextField`, `TuiFormField`, `TuiFormController`, `TuiFormScope`, `TuiForm`, `MultiSelect`, `NumberStepper`, `FlashSeverity`, `FlashMessage`, `FlashController`, `FlashHost`, `WheelDirection`, `MouseTarget`, `KeyHintEntry`, `KeyHintBar`, `TuiSeverity`, `StatusItem`, `StatusBar`, `CommandBuilder`, `OverlayKeyHandler`, `OverlayEntry`, `OverlayHostController`, `OverlayHost`, `ConfirmDialog` | Form validation/submit, multi-select, stepper, flash host, mouse wheel target, status/hint bars, overlay confirm dialog | PASS |
| REQ-15 | `zuraffa_tui` / `example/` | Pub.dev Compliance & Operator Console | `example/pubspec.yaml`, `example/main.dart`, `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart` | Resolves via `path: ../` with `publish_to: none`; operator console runs deterministically with zero TTY | PASS |

### REQ-01: Core Screens & Runtime Utilities

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `Screen`, `StatefulScreen`, `TuiScreenState`, `ZuraffaTui`, `TuiRuntimeMetadata`, `TuiContextMetadata`, `MouseReporting`, `MouseReportingBackend`, `SignalBuilder`, `Ticker`, `TickerCancel`, `TickerSchedule`, `TickerPhase`, `TickerScope`
- **Scenario to Implement**: Define a `Screen` and `StatefulScreen`/`TuiScreenState` consuming `TuiContextMetadata`/`TuiRuntimeMetadata`, toggle `MouseReporting` with a fake `MouseReportingBackend`, rebuild through `SignalBuilder`, and drive `Ticker`/`TickerScope` through `TickerSchedule` and `TickerCancel` transitions across `TickerPhase` values.
- **Assertions Required**:
  - `TuiContextMetadata` attaches and reads back `TuiConfig` and `TuiLog` cleanly.
  - `MouseReporting` enable/disable invokes the fake backend idempotently.
  - Cancelling a `Ticker` via `TickerCancel` stops subsequent callbacks.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `ZuraffaTui.run` restores terminal state when the screen runner throws synchronously or asynchronously.

### REQ-02: Entry Point & TTY Edge Guards

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiEntry`, `TuiEntryConfig`, `TuiExitCode`, `TuiTerminal`, `TuiOutput`, `TuiSignals`, `TuiScreenRunner`, `ProcessTuiTerminal`, `StdioTuiOutput`, `ProcessTuiSignals`, `TuiException`, `TuiNonTtyException`, `TuiEngineInitException`, `TtyGuard`, `ResizeHandler`
- **Scenario to Implement**: Exercise `TuiEntry` with injected fake `TuiTerminal`, `TuiOutput`, `TuiSignals`, and `TuiScreenRunner` for `--help`, `--version`, non-TTY refusal (`TuiNonTtyException`), init error (`TuiEngineInitException`), clean exit, and signal shutdown (`TuiExitCode`), plus `TtyGuard`, `ResizeHandler`, and type-check concrete `ProcessTuiTerminal`, `StdioTuiOutput`, `ProcessTuiSignals`.
- **Assertions Required**:
  - `--help` and `--version` exit 0 even when `isTty == false`.
  - Non-TTY run emits an actionable message and returns non-zero `TuiExitCode`.
  - `ResizeHandler` delivers updated dimensions and unsubscribes cleanly.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify terminal restoration runs exactly once even when SIGINT arrives during shutdown.

### REQ-03: Module Composition & Rotated File Logging

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiModule`, `TuiLog`, `TuiLogLevel`
- **Scenario to Implement**: Compose `TuiModule` with injected theme and key bindings, verify `start` enforces the non-TTY contract, verify `stop` is idempotent, and write rotated log entries through `TuiLog` at every `TuiLogLevel` inside a temp directory.
- **Assertions Required**:
  - `TuiLog` writes entries at or above configured `TuiLogLevel` and rotates exceeding `maxFiles` cleanly.
  - `TuiLog` emits zero bytes to stdout/stderr.
  - Calling `TuiModule.stop()` twice succeeds idempotently.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `TuiLog` creates missing parent directories automatically.

### REQ-04: Configuration Precedence & Zorphy Companions

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiConfigKey`, `TuiConfigException`, `TuiConfig` (+ 4 Zorphy companions), `TuiConfigAccess`
- **Scenario to Implement**: Load configuration via `TuiConfigAccess.load` combining defaults, a temp JSON/TOML config file, environment map, and CLI args (including `--help`, `--route`, `--pool-url`, `--refresh-period`, `--mouse`, `--log-level`), then pass invalid flags triggering `TuiConfigException`, and exercise `TuiConfig` wire round-trip and `copyWith`.
- **Assertions Required**:
  - Precedence strictly satisfies `CLI > env > file > defaults`.
  - Invalid duration/URL/enum throws `TuiConfigException` naming the offending `TuiConfigKey`.
  - `TuiConfig.renderHelp()` lists every CLI flag.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify nullable `copyWith` clearing on optional `TuiConfig` fields.

### REQ-05: Theme Tokens & Zorphy Companions

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiColor`, `TuiEmphasis`, `TuiSpacing`, `TuiStatusColors`, `ZuraffaTuiTheme` (5 parents, 20 companions), `TuiColorBehavior`, `ZuraffaTuiThemeDefaults`
- **Scenario to Implement**: Build `ZuraffaTuiThemeDefaults.defaultTheme()`, inspect `TuiColor`, `TuiEmphasis`, `TuiSpacing`, `TuiStatusColors`, `TuiColorBehavior`, and verify `copyWith`, value equality, and wire round-trip across all 5 Zorphy parents.
- **Assertions Required**:
  - Default theme defines non-null foreground/background/status colors and spacing steps.
  - `TuiColorBehavior` converts colors accurately without throwing on edge RGB/ANSI inputs.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify every companion class exported by `zuraffa_tui.dart` compiles without ambiguity.

### REQ-06: Input, Layered Key Maps & Cell Positions

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `ContextKeyHints`, `KeyAction`, `KeyBinding` (+ companions), `KeyBindings` (+ companions), `KeyBindingsBehavior`, `KeyScope`, `AppKeyScope`, `ScreenKeyScope`, `OverlayKeyScope`, `KeyDispatch`, `KeyConflict`, `KeyHint`, `KeyMap`, `DisplayCells`, `CellPosition`
- **Scenario to Implement**: Build `KeyBindings` via `KeyBindingsBehavior.defaults()`, push `AppKeyScope`, `ScreenKeyScope`, and `OverlayKeyScope` onto `KeyMap`, register conflicting keys to inspect `KeyConflict`, dispatch single and prefix sequences observing `KeyDispatch`, inspect `KeyHint` / `ContextKeyHints`, and map coordinates with `DisplayCells` / `CellPosition`.
- **Assertions Required**:
  - `OverlayKeyScope` overrides `ScreenKeyScope` which overrides `AppKeyScope`.
  - Conflicting bindings in the same scope produce a `KeyConflict`.
  - `KeyMap.hints()` updates dynamically when overlay scope opens/closes.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify popping an overlay clears any pending prefix-key buffer cleanly.

### REQ-07: Multi-Screen App Shell, Routing Pipeline & Session Scope

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiOverlayScope`, `HomeRoute`, `TuiApp`, `TuiAppState`, `TuiScreenBuilder`, `TuiRouteRequest`, `TuiRouteIntent`, `TuiRoutePush`, `TuiRoutePop`, `TuiRouteReplace`, `TuiRouteOutcome`, `TuiRouteApply`, `TuiRoutePipeline`, `TuiSessionScope`, `TuiSessionContext`
- **Scenario to Implement**: Construct `TuiApp.fromConfig` with `--route tasks/123` deep-link, drive `TuiRoutePipeline` with `TuiRoutePush`, `TuiRoutePop`, and `TuiRouteReplace`, verify `TuiRouteOutcome`/`TuiRouteApply`, update shared state via `TuiAppState.updateSession`, read via `TuiSessionScope`/`TuiSessionContext`, and compare `TuiOverlayScope` route-scoped vs app-scoped overlay lifetimes.
- **Assertions Required**:
  - Longest registered route prefix matches `tasks/123` with `request.argument == '123'`.
  - Home route remains beneath deep-linked route so `pop()` returns home.
  - Route-scoped overlay is removed on route pop while app-scoped overlay survives.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `pop()` at root calls `TuiApp.onExitAtRoot` rather than underflowing the stack.

### REQ-08: Command Registry, Run Policies & Flash Notices

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiCommandRegistry`, `CommandState`, `CommandIdle`, `CommandRunning`, `CommandSuccess`, `CommandFailure`, `FlashKind`, `FlashNotice`, `FlashNotifier`, `CommandRunPolicy`, `TuiCommand`
- **Scenario to Implement**: Register async commands (one succeeding, one failing) on `TuiCommandRegistry` under `CommandRunPolicy` modes, observe `CommandState` transitions (`CommandIdle` → `CommandRunning` → `CommandSuccess`/`CommandFailure`), and emit/dismiss `FlashNotice` items through `FlashNotifier` across every `FlashKind`.
- **Assertions Required**:
  - Concurrent invocation obeys `CommandRunPolicy`.
  - Failing command transitions to `CommandFailure` with typed message instead of crashing the app.
  - `FlashNotifier` notifies subscribers on enqueue and clear.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `TuiCommandRegistry` handles duplicate command IDs deterministically.

### REQ-09: Capability-Port & Loopback HTTP Stream Bindings

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `BindingState`, `Binding`, `StreamPortBinding`, `RepositoryBinding`, `RequestPortBinding`, `HttpStreamStatus`, `HttpBackoff`, `HttpStreamResponse`, `HttpStreamTransport`, `IoHttpStreamTransport`, `HttpStreamSource`, `HttpStreamException`, `TuiRequestPort`, `TuiStreamPort`
- **Scenario to Implement**: Bind in-memory fakes for `TuiRequestPort`, `TuiStreamPort`, `RepositoryBinding`, `RequestPortBinding`, and `StreamPortBinding` observing `BindingState`; stand up a loopback `HttpServer` (`127.0.0.1:0`) and stream SSE/chunked events via `IoHttpStreamTransport` / `HttpStreamSource`, simulating disconnect + `HttpBackoff` + `HttpStreamException` (`HttpStreamStatus`).
- **Assertions Required**:
  - `BindingState` transitions cleanly on initial load, update, and failure.
  - `HttpBackoff` increases monotonically up to its ceiling.
  - Non-2xx status emits typed `HttpStreamException` with `HttpStreamStatus`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify cancelling `HttpStreamSource` closes the loopback socket cleanly with no leaked timers.

### REQ-10: Terminal Capabilities, Clipboard, Glyphs, Hyperlinks & URL Opener

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiColorDepth`, `TuiCapabilities`, `TuiClipboardException`, `osc52Sequence`, `copyToClipboard`, `TuiGlyphs`, `osc8`, `TerminalCapabilities`, `UrlOpener`, `ProcessUrlOpener`, `ProcessStarter`, `openerCommand`
- **Scenario to Implement**: Detect `TuiColorDepth` and `TuiCapabilities`/`TerminalCapabilities` from fake env maps (`NO_COLOR`, `COLORTERM=truecolor`), generate `osc52Sequence` and `osc8` strings, test `copyToClipboard` (success and `TuiClipboardException` path), inspect `TuiGlyphs`, check `openerCommand` per platform, and run `ProcessUrlOpener` with an injected fake `ProcessStarter`.
- **Assertions Required**:
  - `NO_COLOR` downgrades capabilities accurately.
  - `osc52Sequence` encodes UTF-8 text in base64 wrapped in valid OSC 52 markers.
  - `ProcessUrlOpener` rejects unsupported URL schemes safely without spawning a process.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check `osc8` output when URL or label contains control characters.

### REQ-11: Unicode Display Width & Wrapping Utilities

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `DisplayUnit`, `displayWidth`, `clip`, `clipTail`, `pad`, `fit`, `wrap`, `displayUnits`
- **Scenario to Implement**: Exercise every function against ASCII, CJK wide glyphs, combining marks, emoji, and empty strings.
- **Assertions Required**:
  - `displayWidth` counts wide glyphs as width 2.
  - `clip`, `clipTail`, `pad`, and `fit` never exceed target column width.
  - `wrap` preserves words where possible and hard-splits over-long tokens.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check `clip`/`fit` when `width == 0` or `width == 1` on a 2-column glyph (must not split surrogate pairs).

### REQ-12: Widgets — Display, Tables, Navigation & Lists

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `Table`, `DataTable`, `DataTableColumn`, `DataTableCell`, `Progress`, `Container`, `Scrollable`, `GridView`, `SelectableList`, `TreeStatus`, `TreeView`, `TabBar`, `TabPage`, `TabView`, `LinkText`, plus the 19 re-exported `nocterm_plus` primitives (`Text`, `SizedBox`, `Row`, `Column`, `Center`, `Divider`, `Spacer`, `Stack`, `Scrollbar`, `TextStyle`, `Color`, `FontWeight`, `FontStyle`, `ListView`, `TextField`, `Focusable`, `FocusScope`, `Navigator`, `ProgressBar`)
- **Scenario to Implement**: Construct and lay out every widget in this group (using `DataTableColumn`/`DataTableCell`, `TreeStatus`, `TabPage`, `LinkText`, `SelectableList`, `Progress`, `GridView`, `Scrollable`, `Container`, `Table`).
- **Assertions Required**:
  - Empty and populated data sets construct and render cleanly.
  - `TreeView` reflects `TreeStatus` expand/collapse states.
  - `TabBar`/`TabView` switches active `TabPage`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check `DataTable` column widths when cells contain wide Unicode characters.

### REQ-13: Widgets — Split Panes & Streaming Log Viewer

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `SidebarDetail`, `SplitPaneSizing`, `SplitPaneFocus`, `SplitPane`, `LogSeverity`, `LogLine`, `LogLineParser`, `LogLineParsers`, `LogBuffer`, `LogViewer`
- **Scenario to Implement**: Construct horizontal and vertical `SplitPane` layouts with fixed and percentage `SplitPaneSizing` and `SplitPaneFocus`; build a bounded `LogBuffer`, parse raw lines with `LogLineParsers` (JSON, level-prefixed, plain) into `LogLine` entries across all `LogSeverity` levels, and attach to `LogViewer`.
- **Assertions Required**:
  - `LogBuffer` evicts oldest entries cleanly once capacity is reached.
  - `SplitPane` clamps resize ratios within min/max bounds and restores width on collapse/expand.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `LogLineParser` handles malformed JSON lines by falling back to plain text without throwing.

### REQ-14: Widgets — Forms, Overlays, Flash, Chrome & Mouse

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: `TuiTextField`, `TuiFormField`, `TuiFormController`, `TuiFormScope`, `TuiForm`, `MultiSelect`, `NumberStepper`, `FlashSeverity`, `FlashMessage`, `FlashController`, `FlashHost`, `WheelDirection`, `MouseTarget`, `KeyHintEntry`, `KeyHintBar`, `TuiSeverity`, `StatusItem`, `StatusBar`, `CommandBuilder`, `OverlayKeyHandler`, `OverlayEntry`, `OverlayHostController`, `OverlayHost`, `ConfirmDialog`
- **Scenario to Implement**: Build a `TuiForm` (`TuiFormController`, `TuiFormScope`, `TuiFormField`, `TuiTextField`, `MultiSelect`, `NumberStepper`), wire `FlashController`/`FlashHost` (`FlashMessage`, `FlashSeverity`), construct `StatusBar` (`StatusItem`, `TuiSeverity`), `KeyHintBar` (`KeyHintEntry`), `MouseTarget` (`WheelDirection`), and push/dismiss a `ConfirmDialog` via `OverlayHostController`/`OverlayHost` (`OverlayEntry`, `OverlayKeyHandler`, `CommandBuilder`).
- **Assertions Required**:
  - `TuiFormController` validates fields and blocks submit on errors.
  - `NumberStepper` clamps between min/max; `MultiSelect` toggles selection sets accurately.
  - `OverlayHostController` pops topmost `OverlayEntry` cleanly and restores focus.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `FlashHost` handles rapid back-to-back flash messages without stale timers.

### REQ-15: Pub.dev Compliance & Operator Console Packaging

- **Package & Barrel(s)**: `zuraffa_tui` — `package:zuraffa_tui/zuraffa_tui.dart`
- **Target Example File(s)**: `example/pubspec.yaml`, `example/README.md`, `example/main.dart`, `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`
- **Public Surface Covered**: Pub.dev example discovery + existing `OperatorConsoleScreen` (`example/main.dart`)
- **Scenario to Implement**: Add `example/pubspec.yaml` (`name: zuraffa_tui_example`, `publish_to: none`, `zuraffa_tui: path: ../`), add `example/bin/zuraffa_tui_example.dart` running all non-interactive checks, verify `OperatorConsoleScreen` with deterministic `commandDelay`/`tickInterval`/`autoTick: false`, and update `example/README.md`.
- **Assertions Required**:
  - `cd example && dart pub get && dart analyze --fatal-infos && dart run bin/zuraffa_tui_example.dart` exits 0 cleanly without needing root package resolution.
  - Existing `example/main.dart` still runs with `dart run example/main.dart`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `example/pubspec.yaml` introduces zero `dependency_overrides` and stays compatible with `equatable ^3`.

## 5. Public API Coverage Accounting

| Package | Barrel | Total Symbols | Primary Symbols | Zorphy Companions (Parents) | Covered by REQs | Unaccounted |
| ------- | ------ | ------------- | --------------- | --------------------------- | --------------- | ----------- |
| `zuraffa_tui` | `zuraffa_tui.dart` (`core`) | 3 | 3 | 0 (0) | `REQ-01` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`runtime`) | 11 | 11 | 0 (0) | `REQ-01` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`entry`) | 10 | 10 | 0 (0) | `REQ-02` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`edge`) | 5 | 5 | 0 (0) | `REQ-02` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`module`) | 1 | 1 | 0 (0) | `REQ-03` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`logging`) | 2 | 2 | 0 (0) | `REQ-03` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`config`) | 8 | 4 | 4 (1: `TuiConfig`) | `REQ-04` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`theme`) | 27 | 7 | 20 (5: `TuiColor`, `TuiEmphasis`, `TuiSpacing`, `TuiStatusColors`, `ZuraffaTuiTheme`) | `REQ-05` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`input`) | 23 | 15 | 8 (2: `KeyBinding`, `KeyBindings`) | `REQ-06` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`routing`) | 15 | 15 | 0 (0) | `REQ-07` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`command`) | 11 | 11 | 0 (0) | `REQ-08` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`binding`) | 14 | 14 | 0 (0) | `REQ-09` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`terminal`) | 12 | 12 | 0 (0) | `REQ-10` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`text`) | 8 | 8 | 0 (0) | `REQ-11` | `0` |
| `zuraffa_tui` | `zuraffa_tui.dart` (`widgets`) | 49 (+ 19 `nocterm_plus` re-exports) | 49 | 0 (0) | `REQ-12..REQ-14` | `0` |
| `zuraffa_tui` | **Total (`zuraffa_tui.dart`)** | **199 (+ 19 re-exports)** | **167** | **32 (8 parents)** | **`REQ-01..REQ-15`** | **`0`** |

## 6. Gap & Workaround Log

| Req ID | Owning Repo | Misfire Summary | Issue (`/oracle-create-issue`) | Workaround / Status |
| ------ | ----------- | --------------- | ------------------------------ | ------------------- |

## 7. Final Verification (Build Complete)

No misfires required a workaround. Six mismatches during implementation were
example-harness defects, not package defects, and were fixed in `example/`:

| Req ID | Harness Defect | Fix |
| ------ | ------------- | --- |
| REQ-02/09/10/11 | `checkEquals` compared `List`/`Set` by identity | Deep structural `checkEquals` in `req_runner.dart` |
| REQ-05 | `TuiColorBehavior.rgbOf('bad')` is valid 3-digit hex (`0xBBAADD`) | Asserted the documented behavior; invalid input now uses `zzzzzz` |
| REQ-09 | Dart `HttpServer` buffers SSE until close, so the live status raced | Harness sets `response.bufferOutput = false`, holds the SSE open until cancel, and disposes the source in `finally` |
| REQ-12 | Buffer marks wide-glyph continuation cells with `\u200B`; frame text showed `你 好` | Harness skips the continuation marker |
| REQ-14 | `Column` centers children, so a fixed `x=1` missed `MouseTarget` | Mouse x computed from the rendered frame |
| REQ-15 | `type('enter')` typed the letters instead of pressing Enter | `press('enter')` in the console check |

All 167 primary symbols listed in Section 4 appear in the example code (checked
against the `Public Surface Covered` lists).

```sh
cd example
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart run bin/zuraffa_tui_example.dart
dart test -j 2
```

Observed results: format clean, `dart analyze --fatal-infos` reports
`No issues found!`, the runner prints `[PASS] REQ-01..REQ-15` and
`ALL CHECKS PASSED (15 requirements)` (exit 0), and `dart test -j 2` reports
`All tests passed!` (16 tests). `dart run main.dart --help` exits 0 with the
usage text (verified non-interactively).
