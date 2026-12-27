# zuraffa_tui example

`example/` is a pub.dev-compliant, self-verifying runnable example for
`zuraffa_tui`. It exercises every primary public symbol exported from
`package:zuraffa_tui/zuraffa_tui.dart` through the public barrel, with no TTY,
no network, no credentials and no external pool.

## Layout

| Path | Purpose |
| --- | --- |
| `example/pubspec.yaml` | Local package: `name: zuraffa_tui_example`, `publish_to: none`, `zuraffa_tui: path: ../`. No `dependency_overrides`. |
| `example/main.dart` | Interactive operator console (`OperatorConsoleScreen`) backed by in-memory fake data. |
| `example/bin/zuraffa_tui_example.dart` | Self-verifying runner: prints `[PASS] REQ-XX: ...` and ends with `ALL CHECKS PASSED` (exit 0). |
| `example/test/example_verification_test.dart` | One test per requirement plus a registration check, runnable offline with `dart test -j 2`. |
| `example/lib/` | Requirements `REQ-01`–`REQ-14` implementations, sharing `req_runner.dart` (assertions, deep collection equality) and `headless_harness.dart` (deterministic virtual terminal). |
| `example/tool/operator_console_check.dart` | `REQ-15`: pubspec compliance plus a deterministic operator-console check (`autoTick: false`, `commandDelay: Duration.zero`). |

## Requirements & run

```sh
cd example
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart run bin/zuraffa_tui_example.dart
dart test -j 2
```

The runner and test suite both end with `ALL CHECKS PASSED` / `All tests
passed!` when all requirements pass. Any unexpected assertion failure exits
non-zero.

The harness is fully deterministic: `TuiEntry`, `TuiOutput`, `TuiSignals`,
`TuiTerminal` and `TuiScreenRunner` are fakes; `TuiLog`/`TuiConfigAccess`
use a temporary directory; loopback HTTP uses
`HttpServer.bind(InternetAddress.loopbackIPv4, 0)` with `bufferOutput = false`;
and the widget suite runs in a `NoctermTestBinding` with a virtual clock and no
real terminal.

## Coverage matrix

| ID | Feature area | Public surface covered | Key assertions | Status |
| -- | ------------ | ---------------------- | -------------- | ------ |
| REQ-01 | Core screens, runtime & metadata | `Screen`, `StatefulScreen`/`TuiScreenState`, `ZuraffaTui`, `TuiRuntimeMetadata`/`TuiContextMetadata`, `MouseReporting`/`MouseReportingBackend`, `SignalBuilder`, `Ticker`/`TickerCancel`/`TickerSchedule`/`TickerPhase`/`TickerScope` | Metadata attaches/reads back; mouse toggling is idempotent; signal rebuilds render; ticker lifecycle phases/cancel correct; `ZuraffaTui.run` restores on errors and refuses non-TTY | PASS |
| REQ-02 | Entry & TTY edges | `TuiEntry`/`TuiEntryConfig`/`TuiExitCode`, `TuiTerminal`/`TuiOutput`/`TuiSignals`/`TuiScreenRunner`, `ProcessTuiTerminal`/`StdioTuiOutput`/`ProcessTuiSignals`, `TuiException`/`TuiNonTtyException`/`TuiEngineInitException`, `TtyGuard`, `ResizeHandler` | `--help`/`--version` exit 0 without TTY; piped run exits `notTty` with an actionable stderr; init error restores the terminal exactly once; SIGINT exits 0 and restores once; `ResizeHandler` relays dimensions and unhooks | PASS |
| REQ-03 | Module & rotated logging | `TuiModule`, `TuiLog`, `TuiLogLevel` | `start`/`stop` idempotent; strict module refuses non-TTY; log drops below-level and post-close lines; auto-creates parents and rotates past `maxFiles`; writes zero stdout/stderr bytes | PASS |
| REQ-04 | Configuration & Zorphy companions | `TuiConfig`/4 companions, `TuiConfigKey`, `TuiConfigException`, `TuiConfigAccess` | Precedence CLI > env > file > defaults; TOML and JSON load; invalid duration/level/mouse/theme throws typed `TuiConfigException` naming the key; wire round-trip and `copyWith` nullable clearing; `renderHelp` lists every flag | PASS |
| REQ-05 | Theme tokens & Zorphy companions | `TuiColor`, `TuiEmphasis`, `TuiSpacing`, `TuiStatusColors`, `ZuraffaTuiTheme`/20 companions, `TuiColorBehavior`, `ZuraffaTuiThemeDefaults` | Defaults non-null and ascending; 3-digit/6-digit `rgbOf`; truecolor/256/16/NO_COLOR ANSI conversion; `degrade`; all 5 parents round-trip wire/copyWith/lenses/mock data | PASS |
| REQ-06 | Input, key scopes & cells | `KeyBinding`/`KeyBindings`/companions, `KeyScope`/`AppKeyScope`/`ScreenKeyScope`/`OverlayKeyScope`, `KeyDispatch`/`KeyConflict`/`KeyHint`, `KeyMap`, `ContextKeyHints`, `DisplayCells`, `CellPosition` | Layered precedence (overlay > screen > app); prefix sequences and digit slots; conflicts reported; hints follow scope changes; pop clears prefix buffers; display cells handle CJK | PASS |
| REQ-07 | App shell, routing & session | `TuiApp`/`TuiAppState`, `HomeRoute`, `TuiRouteRequest`/`Intent`/`Push`/`Pop`/`Replace`/`Outcome`/`Apply`/`Pipeline`, `TuiOverlayScope`, `TuiSessionScope`/`TuiSessionContext` | Deep link `tasks/123` matches longest prefix with argument; home stays beneath; push/pop/replace outcomes; app vs route overlay lifetime; pop at root and `onExitAtRoot` | PASS |
| REQ-08 | Commands, policies & flashes | `TuiCommand`, `TuiCommandRegistry`, `CommandState` variants, `CommandRunPolicy`, `FlashKind`/`FlashNotice`/`FlashNotifier` | Idle→running→success/failure transitions; `ignore`/`queue` policies; failure returns null with typed state and flash; cancel resolves null; registry deduplicates and clears | PASS |
| REQ-09 | Ports & loopback streams | `Binding`/`BindingState`, `RequestPortBinding`/`StreamPortBinding`/`RepositoryBinding`, `TuiRequestPort`/`TuiStreamPort`, `HttpStreamStatus`/`HttpBackoff`/`HttpStreamResponse`/`HttpStreamTransport`/`IoHttpStreamTransport`/`HttpStreamSource`/`HttpStreamException` | Binding states load/update/fail and retain last value; backoff caps; loopback SSE delivers payloads and tracks `lastEventId`; 400 emits typed `HttpStreamException` | PASS |
| REQ-10 | Terminal capabilities, clipboard & URLs | `TuiColorDepth`/`TuiCapabilities`/`TerminalCapabilities`, `TuiClipboardException`, `osc52Sequence`/`copyToClipboard`, `TuiGlyphs`/`osc8`, `UrlOpener`/`ProcessUrlOpener`/`ProcessStarter`/`openerCommand` | `NO_COLOR` and `TERM=dumb` downgrade; OSC 52 base64 encoding and invalid targets; clipboard failure typed; OSC 8 control-char sanitization; fake `ProcessStarter` opens once and rejects `javascript:` without spawning | PASS |
| REQ-11 | Unicode display width & wrapping | `DisplayUnit`, `displayWidth`, `clip`, `clipTail`, `pad`, `fit`, `wrap`, `displayUnits` | Wide glyphs count 2; combining marks zero-width; clip/clipTail/pad/fit never split wide glyphs or exceed target; wrap preserves words and hard-splits long tokens | PASS |
| REQ-12 | Widgets: display, tables, nav & lists | `Table`, `DataTable`/`DataTableColumn`/`DataTableCell`, `Progress`, `Container`, `Scrollable`, `GridView`, `SelectableList`, `TreeStatus`/`TreeView`, `TabBar`/`TabPage`/`TabView`, `LinkText`, 19 `nocterm_plus` re-exports | Tables and data tables render populated/empty states and activate rows; grid/progress/scrollable/lists render; tree expand/collapse; tab switch by digit; link open/yank keys | PASS |
| REQ-13 | Widgets: split panes & log viewer | `SidebarDetail`, `SplitPane`/`SplitPaneSizing`/`SplitPaneFocus`, `LogSeverity`/`LogLine`/`LogLineParser`/`LogLineParsers`/`LogBuffer`/`LogViewer` | Log buffer evicts oldest; parsers cover severities and malformed JSON fallback; split panes resize/clamp/collapse/restore; streamed logs render | PASS |
| REQ-14 | Widgets: forms, overlays, flash & chrome | `TuiTextField`/`TuiFormField`/`TuiFormController`/`TuiFormScope`/`TuiForm`, `MultiSelect`, `NumberStepper`, `FlashController`/`FlashHost`/`FlashMessage`/`FlashSeverity`, `MouseTarget`/`WheelDirection`, `KeyHintBar`/`KeyHintEntry`, `StatusBar`/`StatusItem`/`TuiSeverity`, `CommandBuilder`, `OverlayHostController`/`OverlayHost`/`OverlayEntry`/`OverlayKeyHandler`/`ConfirmDialog` | Form blocks submit when invalid and submits when valid; multi-select toggles/commits; stepper clamps; rapid flashes queue/dismiss; wheel forwarding; confirm dialog pops on Enter | PASS |
| REQ-15 | Pub.dev compliance & operator console | `example/pubspec.yaml`, `example/main.dart`, `example/bin/zuraffa_tui_example.dart`, `example/test/example_verification_test.dart`, `OperatorConsoleScreen` | `publish_to: none`, `path: ../`, zero `dependency_overrides`; runner exits 0 with `ALL CHECKS PASSED`; console verified deterministically (selection, action menu, confirm, fake command, ticker) | PASS |

## Operator console

```sh
dart run example/main.dart
# j/k move · a actions · r run · c clear log · q quit
```

`OperatorConsoleScreen` takes `commandDelay`, `tickInterval` and `autoTick`, so
tests run it deterministically (`autoTick: false`, `commandDelay:
Duration.zero`). The console uses only in-memory fakes: a fake task list, a
fake async sync command, a fake ticker and a log viewer. `example/tool/
operator_console_check.dart` drives the packed example through the same surface.

Each console piece maps to a `zuraffa_tui` surface (see the package README's
walkthrough). Render a bare screen or build a widget:

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

await ZuraffaTui.run(const AppScreen());

final list = SelectableList(
  items: const ['alpha', 'beta'],
  initialIndex: 0,
  onSelect: (item) {},
);
```

## Known gaps & workarounds

None. All 15 requirements pass and no issues were filed for this build. The
only corrections made were in the example harness itself: deep collection
equality, wide-glyph frame extraction, `bufferOutput = false` for the loopback
SSE server, frame-relative mouse coordinates, and Enter as a key press rather
than typed letters.

No package or library source is modified by this example.
