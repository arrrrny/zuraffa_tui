# zuraffa_tui

Nocterm-based terminal-UI runtime for Zuraffa — screens and widgets for
rendering interactive TUIs. Apps that never render a TUI must not depend on
this package; the `--with=tui` generator emits screens that import it.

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
  selectedIndex: 0,
  onSelect: (index) {},
);
```