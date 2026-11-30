Every Zuraffa TUI screen is built from the same box of parts. This page is the map of that box: where the widgets come from, how the library is organized, which widget to reach for in a given situation, and the two or three rules that keep a screen looking native to the platform. It is deliberately a map and not a manual — the three widgets Zuraffa builds itself are documented individually in [Zuraffa-Specific Widgets: Table, GridView, and Progress](17-zuraffa-specific-widgets-table-gridview-and-progress).

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L1-L19)

## One Import, Two Provenances

The entire library arrives through a single barrel file. Screen code writes one import and gets twenty public symbols — no direct `nocterm` import is needed anywhere in an app.

```dart
import 'package:zuraffa_tui/src/widgets/widgets.dart';
```

Those twenty symbols have two different origins, and understanding the split is the single most useful thing a beginner can learn about this library. Fifteen of them are **re-exports of `nocterm` widgets** (the upstream terminal-UI engine, pinned at `^0.9.0`), and five are **Zuraffa-native widgets** implemented in this repository. The barrel is not a convenience layer; it is a deliberate insulation boundary, so that when upstream renames or re-signatures a widget, the fix lands in one file here rather than across every screen in every app.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L10-L34), [pubspec.yaml](pubspec.yaml#L22)

The diagram below shows that relationship. Read it top-down: an app screen depends only on the barrel, the barrel fans out to two sources, and the Zuraffa-native branch itself depends on `nocterm` primitives to do its work.

```mermaid
graph TD
    App["Your Screen / StatefulScreen"]
    Barrel["widgets.dart<br/>the single import"]
    Upstream["nocterm ^0.9.0<br/>re-exported as-is"]
    Native["Zuraffa-native widgets<br/>lib/src/widgets/"]

    App --> Barrel
    Barrel --> Upstream
    Barrel --> Native
    Native --> Upstream

    Upstream --> P1["Primitives: Text, Row, Column,<br/>SizedBox, Center, Divider,<br/>Spacer, Stack, Scrollbar"]
    Upstream --> P2["Interactive: ListView, TextField,<br/>Focusable, FocusScope,<br/>Navigator, ProgressBar"]
    Native --> N1["Table, GridView, Scrollable,<br/>Container, Progress"]
```

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34), [table.dart](lib/src/widgets/table.dart#L1-L8), [scrollable.dart](lib/src/widgets/scrollable.dart#L16-L22)

## The Catalog

The table below is the complete public surface. The **Origin** column tells you whether a widget is upstream code passing through (safe to assume it behaves exactly as `nocterm` documents) or Zuraffa code you can read and extend in this repository.

| Widget | Origin | What it is for |
|---|---|---|
| `Text` | nocterm | A line of styled text — the atomic content unit |
| `Row` | nocterm | Horizontal arrangement of children |
| `Column` | nocterm | Vertical arrangement of children |
| `SizedBox` | nocterm | Fixed dimensions or a spacer of known size |
| `Center` | nocterm | Centers its child in the available space |
| `Divider` | nocterm | A horizontal rule between sections |
| `Spacer` | nocterm | Flexible empty space that pushes siblings apart |
| `Stack` | nocterm | Overlapping layers of children |
| `Scrollbar` | nocterm | A visible scrollbar indicator |
| `ListView` | nocterm | Lazy, virtualized scrolling list |
| `TextField` | nocterm | Single-line text input driven by a controller |
| `Focusable` | nocterm | A node that can receive keyboard focus |
| `FocusScope` | nocterm | Groups focusable children and cycles between them |
| `Navigator` | nocterm | Route stack — `home` plus push/pop |
| `ProgressBar` | nocterm | The low-level bar primitive |
| `Container` | Zuraffa | Padding, border, and decoration wrapper |
| `Scrollable` | Zuraffa | Makes one child scroll when it overflows vertically |
| `GridView` | Zuraffa | Fixed-column-count grid for small datasets |
| `Table` | Zuraffa | Fixed-header table with auto-aligned columns |
| `Progress` | Zuraffa | Theme-aware progress bar with a normalized value |

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34), [container.dart](lib/src/widgets/container.dart#L1-L9), [grid_view.dart](lib/src/widgets/grid_view.dart#L10-L16), [table.dart](lib/src/widgets/table.dart#L8-L14), [progress.dart](lib/src/widgets/progress.dart#L8-L10)

## Three Wrapping Strategies

The five Zuraffa-native widgets are not built the same way. There are three distinct techniques, and recognizing them tells you how much freedom you have when you want to change behavior.

A **`typedef` alias** is the lightest possible wrapper — `Container` is literally `nocterm.Container` under a Zuraffa name, so it has zero behavioral difference and zero maintenance cost. A **subclass wrapper** adds a small amount of logic around an upstream widget: `Scrollable` and `Progress` both extend `nocterm.StatelessComponent` and return an upstream widget from `build`, which is where they inject their own defaults. **Composition from primitives** is reserved for widgets upstream does not ship at all: `Table` and `GridView` are assembled entirely from `Row`, `Column`, and `Text`.

| Strategy | Widgets | Upstream dependency | When Zuraffa chose it |
|---|---|---|---|
| `typedef` alias | `Container` | Same type | Only the name needed to match spec vocabulary |
| Subclass wrapper | `Scrollable`, `Progress` | One upstream widget | A default or normalization needed to be added |
| Composition | `Table`, `GridView` | Primitives only | No upstream equivalent exists |

Sources: [container.dart](lib/src/widgets/container.dart#L3-L8), [scrollable.dart](lib/src/widgets/scrollable.dart#L7-L22), [progress.dart](lib/src/widgets/progress.dart#L18-L26), [table.dart](lib/src/widgets/table.dart#L4-L8), [grid_view.dart](lib/src/widgets/grid_view.dart#L4-L10)

## Where the Widgets Live

The widget layer is intentionally flat — six files, no subdirectories, no category nesting. When you add a widget, it goes here and gets one line in the barrel.

```
lib/src/widgets/
├── widgets.dart      # the barrel: one import, twenty exports
├── container.dart    # Container      (typedef alias)
├── scrollable.dart   # Scrollable     (subclass wrapper)
├── progress.dart     # Progress       (subclass wrapper)
├── table.dart        # Table          (composed from primitives)
└── grid_view.dart    # GridView       (composed from primitives)
```

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L29-L34)

The barrel is itself re-exported from the package root, so `import 'package:zuraffa_tui/zuraffa_tui.dart';` gives you the widgets, the `Screen` base class, the theme, and the runtime entry point together. Either import works; the package root is the one generated screens use.

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L8-L26)

## Composing Widgets on a Screen

Widgets are inert data. They do nothing until a `Screen` returns them from `build`, which is the method every Zuraffa TUI developer starts from. The example below nests four widgets from the catalog — `Container`, `Column`, `Text`, and `Table` — into one screen tree.

```dart
import 'package:zuraffa_tui/zuraffa_tui.dart';

class ReportScreen extends Screen {
  const ReportScreen();

  @override
  nocterm.Component build(nocterm.BuildContext context) => Container(
        padding: 2,
        child: Column(
          children: [
            const Text('Daily report'),
            const Divider(),
            Table(
              headers: ['ID', 'Name'],
              rows: [
                ['1', 'Apple'],
                ['22', 'Banana'],
              ],
            ),
          ],
        ),
      );
}
```

Two things are worth noticing. First, nesting is expressed purely by passing children — there is no imperative layout step. Second, `Table` sizes its own columns: when you omit `columnWidths`, each column is padded to the widest content found across the header and all cells, which is why `'1'` renders as `'1 '` beneath the two-character `ID` header.

Sources: [component.dart](lib/src/core/component.dart#L11-L23), [table.dart](lib/src/widgets/table.dart#L26-L38)

If your screen holds mutable state, it extends `StatefulScreen` instead and returns widgets from `buildScreen`. The base class wraps your tree in a `Focusable` automatically, so widgets such as `TextField`, `ListView`, and `FocusScope` receive keystrokes without any extra wiring from you.

Sources: [stateful_screen.dart](lib/src/core/stateful_screen.dart#L55-L84)

## Choosing Between Similar Widgets

Three pairs in the catalog look interchangeable but are not. These are the distinctions beginners most often get wrong.

| Need | Use | Not | Reason |
|---|---|---|---|
| Long list, unknown length | `ListView` | `GridView` | `ListView` is lazy and virtualized; `GridView` renders its whole tree |
| Small fixed grid | `GridView` | `ListView` | Column layout is the point, and the dataset is bounded |
| One child that may overflow | `Scrollable` | `ListView` | `Scrollable` wraps a single child; `ListView` is for collections |
| Tabular data with headers | `Table` | `Row` of `Text` | `Table` aligns columns by measured content width |

Sources: [grid_view.dart](lib/src/widgets/grid_view.dart#L6-L9), [scrollable.dart](lib/src/widgets/scrollable.dart#L3-L6), [table.dart](lib/src/widgets/table.dart#L5-L7)

One caveat to save you confusion early: `Progress` accepts a `width` parameter that defaults to `20`, but its `build` method does not forward it to the underlying bar — the rendered width comes from `nocterm.ProgressBar` and the space the parent gives it. Set `value` (which must be between `0` and `1`, enforced by an assertion) and let layout decide the width.

Sources: [progress.dart](lib/src/widgets/progress.dart#L8-L26)

## Consistency Comes From the Theme

Widgets carry no colors of their own. The look of a screen comes from the shared `ZuraffaTuiTheme` that `ZuraffaTui.run` resolves once at startup and makes available to every descendant screen, which is why two apps built from this library feel like siblings. `Progress` is the clearest illustration: it consumes the theme's status color vocabulary rather than accepting a raw color argument. The full token set, the default palette, and the override rules are documented in [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary).

Sources: [theme.dart](lib/src/theme/theme.dart#L1-L8), [progress.dart](lib/src/widgets/progress.dart#L3-L7), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L57)

## How the Library Is Verified

Widget behavior is locked down by two test files that render real widgets into a virtual terminal of a fixed size and assert on the resulting text. `list_view_test.dart` covers the content widgets — `Text`, `ListView` with keyboard selection, `GridView`, `Table` column alignment, and `Progress` — while `navigation_test.dart` covers the routing and input widgets: `Navigator` rendering its home route, `FocusScope` rendering children, and `TextField` reflecting a controller's value across a re-render. If you add a widget, this is where its test belongs.

Sources: [list_view_test.dart](test/src/widgets/list_view_test.dart#L6-L143), [navigation_test.dart](test/src/widgets/navigation_test.dart#L5-L111)

## Where to Go Next

Continue to [Zuraffa-Specific Widgets: Table, GridView, and Progress](17-zuraffa-specific-widgets-table-gridview-and-progress) for the internals of the three widgets Zuraffa composes itself, including column-width calculation and grid row batching. If you have not yet rendered a screen, work through [Rendering Your First Screen](3-rendering-your-first-screen) first — it puts this catalog to use immediately. To understand why the barrel exists as an insulation layer rather than importing `nocterm` directly, read [Insulating Apps from nocterm API Drift](8-insulating-apps-from-nocterm-api-drift). For the input side of the widgets shown here, see [Focus Management and Key Event Routing](10-focus-management-and-key-event-routing).