Not every widget in the Zuraffa library is a Zuraffa widget. Most of the surface exported by the widget barrel is a **pass-through re-export** of nocterm primitives, kept behind a stable local name so upstream drift is a one-file fix. Against that backdrop, three widgets are genuinely implemented in this repository: `Table`, `GridView`, and `Progress`. They are small — 67, 39, and 27 lines respectively — and each is a `StatelessComponent` that composes nocterm primitives into something nocterm does not ship. This page documents their exact composition rules, their parameter contracts, and two places where the doc comments promise behavior the code does not yet deliver.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L1-L35), [table.dart](lib/src/widgets/table.dart#L1-L67), [grid_view.dart](lib/src/widgets/grid_view.dart#L1-L39), [progress.dart](lib/src/widgets/progress.dart#L1-L27)

## Where the Three Widgets Sit in the Library

The barrel file draws the boundary explicitly: everything above the "Zuraffa-specific widget additions" comment is re-exported from `package:nocterm/nocterm.dart`, and everything below it is implemented locally. `Container` is a `typedef` alias and `Scrollable` is a thin wrapper, but `Table`, `GridView`, and `Progress` are the only three that add real rendering logic of their own.

```mermaid
graph TD
    Barrel["widgets.dart barrel<br/>single import for screens"]
    Barrel -->|re-export| Nocterm["nocterm 0.9.0<br/>Text, Row, Column, ListView,<br/>TextField, ProgressBar, ..."]
    Barrel -->|local| Table["Table<br/>Row + Column + Text"]
    Barrel -->|local| GridView["GridView<br/>Row + Column"]
    Barrel -->|local| Progress["Progress<br/>wraps ProgressBar"]
    Barrel -->|local alias| Container["Container = nocterm.Container"]
    Barrel -->|local| Scrollable["Scrollable<br/>wraps SingleChildScrollView"]

    Table --> Nocterm
    GridView --> Nocterm
    Progress --> Nocterm

    Theme["ZuraffaTuiTheme<br/>status: success/warning/error/info"]
    Progress -.->|documented but not wired| Theme
```

The dashed edge is the important one. `Progress` documents that the theme's status colors drive the bar color, but no color is passed at the call site — a gap detailed below. For the shared token vocabulary that the widget layer is meant to consume, see [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary).

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34), [container.dart](lib/src/widgets/container.dart#L1-L9), [scrollable.dart](lib/src/widgets/scrollable.dart#L1-L24), [progress.dart](lib/src/widgets/progress.dart#L3-L7)

## Table: Fixed-Header Grid via Column Width Alignment

`Table` takes a `List<String>` of headers and a `List<List<String>>` of rows, and returns a `Column` whose first child is a header `Row` followed by one `Row` per data row. Alignment is achieved by **padding every cell with `padRight` to its column's computed width**, so all columns are left-aligned and separated only by the padding itself. There is no divider, border, or gutter character between columns. The "fixed header" in the class name means the header is always emitted as the first row of the returned `Column`; the implementation contains no pinning or sticky behavior, so the header scrolls away with the content if the table is placed inside a scrollable.

Sources: [table.dart](lib/src/widgets/table.dart#L3-L14), [table.dart](lib/src/widgets/table.dart#L40-L61), [table.dart](lib/src/widgets/table.dart#L63-L66)

### Column Width Resolution

When `columnWidths` is omitted, each column's width is the **maximum character length across the header label and every cell in that column** — a single pass that seeds the maximum with `headers[i].length` and then scans rows. Supplying `columnWidths` bypasses measurement entirely and uses your values verbatim.

```mermaid
flowchart TD
    A["build(context)"] --> B{"columnWidths == null?"}
    B -->|yes| C["for each column i:<br/>max = headers[i].length"]
    C --> D["scan rows:<br/>if i < row.length and<br/>row[i].length > max"]
    D --> E["max becomes column width"]
    B -->|no| F["use columnWidths[i] as-is"]
    E --> G["padRight every cell to width"]
    F --> G
    G --> H["Column: header Row + data Rows"]
```

Sources: [table.dart](lib/src/widgets/table.dart#L26-L38), [table.dart](lib/src/widgets/table.dart#L55-L60)

### Parameter and Behavior Contract

| Parameter | Type | Default | Effect |
|---|---|---|---|
| `headers` | `List<String>` | required | Column labels; also defines the column count |
| `rows` | `List<List<String>>` | required | Data rows; each inner list maps one cell per column |
| `columnWidths` | `List<int>?` | `null` | Explicit widths; skips auto-measurement |

| Situation | Verified behavior |
|---|---|
| Row shorter than `headers` | Missing trailing cells render as `''`, so the row is padded out |
| Row longer than `headers` | Extra cells are **silently dropped** — the cell loop is bounded by `headers.length` |
| `columnWidths` shorter than `headers` | `widths[i]` is indexed by the header loop, so this raises a `RangeError` |
| Header emphasis | None — `bold: true` is passed but never applied (see below) |
| Overflow | Cells are padded, never truncated; a long value widens the column |

Sources: [table.dart](lib/src/widgets/table.dart#L28-L38), [table.dart](lib/src/widgets/table.dart#L41-L52)

**One caveat worth knowing before you rely on it.** `_paddedCell` accepts a `bold` named parameter and the header loop passes `bold: true`, but the method body only computes `text.padRight(width)` and returns `nocterm.Text(padded)` — the flag is never read, and no `TextStyle` is supplied. Headers therefore render with identical weight to data rows. This is fixable rather than fundamental: nocterm's `Text` constructor accepts a `style` field, so wiring emphasis through `ZuraffaTuiTheme.emphasis.high` would require no new primitives.

Sources: [table.dart](lib/src/widgets/table.dart#L41-L43), [table.dart](lib/src/widgets/table.dart#L63-L66), [basic.dart](~/.pub-cache/hosted/pub.dev/nocterm-0.9.0/lib/src/components/basic.dart#L31-L48), [theme.dart](lib/src/theme/theme.dart#L183-L190)

## GridView: Row-Major Index Mapping for Small Fixed Grids

`GridView` fills items **row-major**: it walks the item index in steps of `crossAxisCount`, builds one `Row` per step, and stacks those rows in a `Column`. The inner loop guards with `i + c < itemCount`, so a partially filled final row simply contains fewer cells — the grid is ragged on the right edge rather than padded with empty slots.

```mermaid
flowchart LR
    subgraph row0["Row 0"]
      I0["item 0"] --- I1["item 1"] --- I2["item 2"]
    end
    subgraph row1["Row 1"]
      I3["item 3"] --- I4["item 4"] --- I5["item 5 (partial)"]
    end
    I0 --> R0["Column"]
    I3 --> R0
```

The class doc is explicit about the tradeoff: `GridView` is **eager** — the whole tree renders every time — and directs you to `nocterm.ListView` for large or unbounded collections because that widget is lazy and virtualized. Treat `GridView` as the small-fixed-grid tool, and reach for `ListView` (re-exported by the same barrel) once item counts grow. The related [Widget Library Overview](16-widget-library-overview) covers the re-exported interactive widgets in full.

Sources: [grid_view.dart](lib/src/widgets/grid_view.dart#L3-L16), [grid_view.dart](lib/src/widgets/grid_view.dart#L27-L38), [widgets.dart](lib/src/widgets/widgets.dart#L25-L27)

**Constraint:** `crossAxisCount` must be `>= 1`. The outer loop advances by `i += crossAxisCount`, so a value of `0` with a non-empty `itemCount` never advances the index. Unlike `Progress`, the constructor carries no `assert` guarding this, so the precondition is caller-enforced only.

Sources: [grid_view.dart](lib/src/widgets/grid_view.dart#L11-L16), [grid_view.dart](lib/src/widgets/grid_view.dart#L30-L36)

## Progress: A Constrained Wrapper over ProgressBar

`Progress` is the narrowest of the three. It forwards `value` and `minHeight: 1` to `nocterm.ProgressBar`, sets the fill and empty glyphs to `█` and `░`, and enforces `0 <= value <= 1` with an `assert` in the initializer list. Because the value is `required` and non-nullable, the **indeterminate mode that upstream supports (a nullable `value`) is not reachable** through the Zuraffa surface — a deliberate narrowing, but a narrowing nonetheless.

Sources: [progress.dart](lib/src/widgets/progress.dart#L3-L26), [progress_bar.dart](~/.pub-cache/hosted/pub.dev/nocterm-0.9.0/lib/src/components/progress_bar.dart#L16-L30)

Two documented behaviors are not implemented, and both are worth planning around:

| Doc comment claim | Verified implementation |
|---|---|
| `width` — "the bar width in characters", default `20` | Never read in `build`; upstream `ProgressBar` has no `width` parameter, so the bar sizes to the parent's layout constraints. Set width by wrapping in a sized parent. |
| Status colors "drive the bar color based on the progress level" | No color is passed. Upstream defaults `valueColor` to nocterm's `TuiThemeData.primary`, not `ZuraffaTuiTheme.status`, and no level-to-color mapping exists in this file. |

Sources: [progress.dart](lib/src/widgets/progress.dart#L5-L16), [progress.dart](lib/src/widgets/progress.dart#L18-L26), [progress_bar.dart](~/.pub-cache/hosted/pub.dev/nocterm-0.9.0/lib/src/components/progress_bar.dart#L30-L47)

The status vocabulary the doc refers to does exist and is fully specified — `TuiStatusColors` carries `success`, `warning`, `error`, and `info`, with GitHub-dark defaults — so the missing piece is the wiring in `Progress.build`, not the tokens themselves.

Sources: [theme.dart](lib/src/theme/theme.dart#L121-L146), [theme.dart](lib/src/theme/theme.dart#L209-L214)

## Composing the Three

All three return a `Column`, which makes them nestable inside the layout primitives the barrel re-exports. A table that exceeds the available height needs an explicit scroll wrapper, since `Table` has no scrolling of its own.

```dart
import 'package:zuraffa_tui/src/widgets/widgets.dart';

Column(
  children: [
    Table(
      headers: ['ID', 'Name'],
      rows: [
        ['1', 'Apple'],
        ['22', 'Banana'],
      ],
    ),
    Progress(value: 0.5), // width comes from the parent constraint
  ],
)
```

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L1-L34), [table.dart](lib/src/widgets/table.dart#L9-L14), [scrollable.dart](lib/src/widgets/scrollable.dart#L7-L22)

## Test Coverage

All three widgets are exercised through `NoctermTester`, which pumps a component tree and asserts against the rendered terminal text. Coverage is smoke-level: it confirms content appears and that column padding occurred, but it does not assert header emphasis, bar width, or bar color — consistent with those behaviors being absent rather than merely untested.

| Test | Widget | Assertion |
|---|---|---|
| `U13` | `GridView` | 3-column, 6-item grid renders `g0`, `g1`, `g2`, `g5` |
| `U14` | `Table` | Headers and cells render; `'1 '` confirms padding to width 2 |
| `U17` | `Progress` | Terminal text is non-empty at `value: 0.5` |

Sources: [list_view_test.dart](test/src/widgets/list_view_test.dart#L74-L97), [list_view_test.dart](test/src/widgets/list_view_test.dart#L99-L126), [list_view_test.dart](test/src/widgets/list_view_test.dart#L128-L142), [list_view_test.dart](test/src/widgets/list_view_test.dart#L1-L6)

## Where to Go Next

With the three Zuraffa-specific widgets in hand, [Widget Library Overview](16-widget-library-overview) fills in the re-exported primitives these compose from, and [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary) covers the token set that `Progress` is documented to consume. To see how the barrel is consumed by a real screen, follow [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout); for the insulation rationale behind the wrapper layer, see [Insulating Apps from nocterm API Drift](8-insulating-apps-from-nocterm-api-drift).