# zuraffa_tui examples

Nocterm-based terminal-UI runtime for Zuraffa — screens and widgets for
rendering interactive TUIs. Apps that never render a TUI must not depend on
this package; the `--with=tui` generator emits screens that import it.

## Operator console (runnable)

[`main.dart`](main.dart) is a complete operator console built from in-memory
fake data — no network, no pool, no Flutter:

```sh
dart run example/main.dart
# j/k move · a actions · r run · c clear log · q quit
```

What each piece demonstrates:

- **Master-detail** — `SidebarDetail` lays out a `Table` of fake tasks next to
  a detail pane. The selected row is rendered by the caller and
  `Table.onRowClick` keeps mouse selection in sync with the keyboard.
- **Action menu overlay** — `a` pushes an overlay key scope and calls
  `TuiAppState.showOverlay` through `TuiSessionScope.of(context)`; the menu
  floats above the console and its key bindings win over the board scope.
- **Confirm dialog + fake async command** — a `ConsoleCommand` marked
  `confirm: true` opens the confirm overlay; `y` awaits its `Future`, which
  flips a task's state after the injectable `commandDelay`.
- **Streaming log viewer** — a fake ticker (`Timer.periodic`) appends one line
  per tick to the `ListView` log pane.
- **Status bar and hint bar** — the status line reports the last command, and
  the hint bar renders `KeyMap.hints()` for the active scopes, so it changes
  when an overlay opens.

`OperatorConsoleScreen` takes `commandDelay`, `tickInterval` and `autoTick`
so tests can run it deterministically:
`test/src/example/operator_console_test.dart`.

## Render a screen

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

Future<void> main() async {
  await ZuraffaTui.run(const AppScreen());
}
```

## Build a widget

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

final list = SelectableList(
  items: const ['alpha', 'beta'],
  initialIndex: 0,
  onSelect: (item) {},
);
```
