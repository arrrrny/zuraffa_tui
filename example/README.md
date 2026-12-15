# zuraffa_tui examples

## Operator console (runnable)

[`main.dart`](main.dart) is a complete operator console built from in-memory
fake data — no network, no pool, no Flutter:

```sh
dart run example/main.dart
# j/k move · a actions · r run · c clear log · q quit
```

How each console piece maps to a `zuraffa_tui` surface is documented once, in
the [operator console walkthrough](../README.md#walkthrough-the-operator-console-example)
of the package README.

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
