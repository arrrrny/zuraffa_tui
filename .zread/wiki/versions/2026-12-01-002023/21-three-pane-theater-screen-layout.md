The `TheaterScreen` is the read-only terminal UI that `zfa tdd theater <feature>` opens to replay a feature's TDD journal. This page dissects how that screen is composed — the header strip, the three contract panes (behaviors, evidence, status), the transient selection state that drives them, and the keyboard/mouse routing that ties them together. It is an **Explanation** page: the goal is architectural clarity about *why* the layout is shaped the way it is, not a step-by-step tutorial. The screen holds no persistent state and performs no I/O; it renders exclusively from an immutable `TheaterSnapshot`, which makes the entire layout a pure function of loaded journal data.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L1-L28)

## The Composition: A Vertical Stack of Bands

The screen is a single `nocterm.Column` of three vertical bands — a title strip, a horizontally-split middle region, and a status line — optionally wrapped in a `nocterm.Stack` when the verdict overlay is open. The middle region is a `nocterm.Row` with `CrossAxisAlignment.stretch`, so the left and right panes always share the same height and fill the space between the header and the status bar. The left pane is a fixed-width `SizedBox`; the right pane is an `Expanded`, so it absorbs all remaining horizontal space. This is the structural reason the layout reads as "three panes": the contract names the **Left**, **Right**, and **Bottom** regions, while the header is a thin title band above them.

```mermaid
graph TD
    A["TheaterScreen (StatefulComponent)"] --> B["Column"]
    B --> C["Header strip<br/>blue · feature + (read-only)"]
    B --> D["Expanded → Row (stretch)"]
    B --> E["Status bar<br/>brightBlack · live counts + key map"]
    D --> F["Left pane<br/>SizedBox width=40<br/>Behaviors (spec cards)"]
    D --> G["Right pane<br/>Expanded<br/>Cycle timeline (evidence)"]
    A -.-> H["Stack overlay<br/>when _verdictOpen"]
    H --> I["Positioned top:8 left:30 width:52<br/>[?] classifier verdict"]
```

The whole tree is wrapped in a single `nocterm.Focusable` with `focused: true` and `onKeyEvent: _onKey`, so the screen owns all input regardless of which pane is visually "active." When the verdict overlay is open, the same `Focusable` wraps a `Stack` that layers the full-screen content beneath a `Positioned` overlay panel, preserving the underlying layout while the modal is shown.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L76-L114)

## The Three Contract Panes

Each pane is a bordered `DecoratedBox` (or a colored strip) with a distinct responsibility. The table below maps the contract's three panes to their builders, geometry, and the data each consumes from the snapshot.

| Pane | Builder | Geometry | Renders from snapshot | Title / decoration |
|------|---------|----------|-----------------------|--------------------|
| **Left** — behaviors | `_buildLeftPane` | `SizedBox(width: 40)` | `snapshot.behaviors` (each `TheaterBehavior`) | grey border, "Behaviors (spec cards)" |
| **Right** — evidence | `_buildRightPane` | `Expanded` (fills rest) | `snapshot.cycles` / selected `behavior` / selected `cycle` | grey border, "Cycle timeline (evidence)" |
| **Bottom** — status | `_buildStatusBar` | full-width strip | `behaviors.length`, `greenCount`, `redCount`, `cycles.length`, `receiptCount`, `journal` | brightBlack fill, live key map |

The **left pane** is a `ListView` of behavior cards. Each card is a `GestureDetector` whose `onTap` calls `_activateBehavior`; the card shows a `>` (collapsed) or `v` (expanded) marker, the behavior id, its criterion, and a color-coded status label. Expanding a card appends three dim lines — `desc:`, `test:`, and `subject:` — inline, so the narrow 40-column pane grows vertically rather than opening a separate view. The **right pane** is mode-driven (see the next section). The **bottom status bar** is the live instrument cluster: behavior/green/red counts, cycle and receipt counts, the journal's one-line verdict (or `no journal (pending)`), the current selection with its focused-pane hint, and the key map.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L120-L181)

## The Right Pane's Three Modes

The right pane is not a single view but a switch over `TheaterDetailMode`, an enum with three values — `timeline`, `receipt`, and `cycle`. `_rightPaneChildren` dispatches on `_mode` to one of three builders. This is the mechanism that lets one pane serve three distinct evidence surfaces without ever mutating the underlying snapshot.

```mermaid
stateDiagram-v2
    [*] --> timeline
    timeline --> cycle: activate a cycle row
    timeline --> receipt: activate a behavior
    receipt --> timeline: Escape / Backspace
    cycle --> timeline: Escape / Backspace
    receipt --> receipt: Enter (no-op in receipt mode)
    cycle --> cycle: Enter (no-op in cycle mode)
```

| Mode | Builder | Shows | Key content lines |
|------|---------|-------|-------------------|
| `timeline` | `_buildTimeline` | cycle-log rows in file order | `behaviorId (kind) exit N date` |
| `receipt` | `_buildReceiptView` | the selected behavior's proof | `action:`, `evidence:`, `file:`, plus `#807` backing |
| `cycle` | `_buildCycleView` | the selected cycle's evidence diff | `command:`, `exit:`, `criterion:`, `classification:`, `step:`, `hash:`, `output:` |

The **receipt view** derives its `action:` from the behavior's status (green → `satisfied`, red-only → `red`, none → `pending`) and, when a `#807` generation receipt covers the subject, appends `receipt-file:`, `sha256:`, `recorded:`, and `repro:` lines; otherwise it prints an honest "no #807 receipt covers this behavior yet" placeholder. The **cycle view** renders the recorded evidence diff — command, exit code, criterion, test, optional classification and red-evidence (in yellow), each generation `step:`, the tamper-evident `hash:`, and the captured `output:` split line-by-line. Missing fields render as honest `-` dashes rather than invented values or crashes.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L34-L36), [theater_screen.dart](lib/src/theater/theater_screen.dart#L240-L390)

## Transient State: The Only Mutable Surface

Because the screen is read-only by construction, its entire mutable surface is a handful of selection-and-view fields on `_TheaterScreenState`. Nothing here is persisted; closing and reopening the theater reconstructs all of it from the snapshot. The table enumerates every field and its role.

| Field | Type | Role |
|-------|------|------|
| `_behaviorIndex` | `int` | selected behavior card (left pane) |
| `_cycleIndex` | `int` | selected timeline row (right pane, timeline mode) |
| `_focusLeft` | `bool` | which pane owns the arrow keys |
| `_expanded` | `Set<String>` | ids of expanded behavior cards |
| `_mode` | `TheaterDetailMode` | the right pane's current view |
| `_receiptBehavior` | `TheaterBehavior?` | behavior whose receipt is shown |
| `_cycleDetail` | `TheaterCycle?` | cycle whose diff is shown |
| `_verdictOpen` | `bool` | whether the `[?]` overlay is open |

Two invariants keep the state coherent. First, `_receiptBehavior` and `_cycleDetail` are mutually exclusive — activating a behavior nulls the cycle detail and vice versa — so the right pane never shows a stale mode's payload. Second, the selected index is always read through a clamped getter (`_selectedBehavior`) and clamped on every mutation (`_moveSelection`), so an empty `behaviors` list can never produce an out-of-range access.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L47-L74), [theater_screen.dart](lib/src/theater/theater_screen.dart#L544-L566)

## Input Routing: One Handler, Two Panes

All keyboard input funnels through `_onKey`, which is a priority-ordered ladder. The ordering matters: the verdict overlay intercepts *any* key first (so it is a true modal), then `q` quits, then `Tab`/`?`/`Escape`/`Enter`/arrows each claim their key. Arrow keys are routed by `_focusLeft` — `ArrowUp`/`ArrowDown` move whichever pane is focused, while `ArrowLeft`/`ArrowRight` (and `Tab`) toggle focus between panes. Mouse input is handled separately by the `GestureDetector`s on each card and timeline row, calling the same `_activateBehavior`/`_activateCycle` entry points the keyboard uses.

| Key | Condition | Effect |
|-----|-----------|--------|
| any | `_verdictOpen` | close the overlay |
| `q` | always | `shutdownApp()` |
| `Tab` | always | toggle `_focusLeft` |
| `?` | always | open the verdict overlay |
| `Escape` / `Backspace` | `_mode != timeline` | return right pane to timeline |
| `Enter` | always | `_activateSelection()` |
| `ArrowUp` / `ArrowDown` | always | move the focused pane's selection |
| `ArrowLeft` | `!_focusLeft` | focus the left pane |
| `ArrowRight` | `_focusLeft` | focus the right pane |

Activation is the single place where a click or Enter changes the view. `_activateBehavior` sets the behavior index, toggles that card's membership in `_expanded`, and switches the right pane to `receipt` mode. `_activateCycle` sets the cycle index and switches to `cycle` mode. `_activateSelection` is the keyboard's dispatcher: in the left pane it activates the selected behavior; in the right pane it activates a timeline row *only* when `_mode == timeline`, which is why pressing Enter while a receipt is displayed never accidentally activates a cycle.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L447-L536)

## The Verdict Overlay

Pressing `?` opens a modal classifier verdict for the *left pane's* selected behavior, rendered in a yellow-bordered black panel positioned at `top: 8, left: 30, width: 52`. The panel shows the classification label, an optional remediation hint, and the recorded failing-assertion evidence when present. When the selected behavior has no classified red, the overlay says so honestly — "no classified red recorded for this behavior" — rather than fabricating a verdict. Any key closes it, enforced by the first branch of `_onKey`.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L396-L441)

## Visual Encoding

Color is the layout's secondary information channel, applied through three small static helpers. Status colors map green→green, red→red, pending→yellow; timeline kind colors map green→green, red→red, refactor→cyan, and anything else→white. Selection is shown by a blue fill with white bold text — but the timeline row only highlights when the right pane is focused (`selected && !_focusLeft`), so the two panes never appear simultaneously selected, reinforcing which pane owns the keyboard.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L270-L295), [theater_screen.dart](lib/src/theater/theater_screen.dart#L595-L628)

## How the Layout Is Verified

The acceptance tests drive the real `TheaterScreen` through nocterm's `NoctermTester` at a fixed `110×30` terminal, fed by a snapshot loaded from a real fixture project — so the rendered text is exactly what a TTY shows. The suite pins each pane's contract: A1 asserts all three panes render every behavior and the timeline; A2 taps a behavior card and checks the receipt; A3 taps a cycle and checks the diff; A4 opens the `[?]` verdict; A4b walks the full keyboard-navigation contract across both panes; and the edge-case tests (A1b, A3b) confirm honest empty panes and `-` placeholders rather than invented data.

Sources: [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L25-L170), [theater_fixture.dart](test/src/theater/theater_fixture.dart#L1-L18)

## Where the Screen Fits

The screen is launched by the theater command via `nocterm.runApp(TheaterScreen(snapshot: snapshot), enableHotReload: false)` after a TTY guard, and the machine-readable summary line is printed only after the TUI closes. The snapshot it renders is loaded read-only from `.zfa/receipts/` and `specs/<feature>/tdd/`. To understand the command that launches this layout and the machine contract it emits, read [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract). For the data structures that populate each pane, see [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model). For the test harness that verifies the layout, see [Theater Test Fixtures](23-theater-test-fixtures) and [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests).