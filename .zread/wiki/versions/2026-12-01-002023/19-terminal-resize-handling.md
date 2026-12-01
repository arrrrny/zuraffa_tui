A terminal window is not a fixed canvas. The user can drag a corner, maximize the window, or split a pane at any moment, and every character position your UI assumed may suddenly be wrong. Zuraffa TUI treats this as a normal, expected event rather than an error: a small class named `ResizeHandler` receives the new column and row counts and relays them to whoever cares, and the layout engine recomputes the tree. This page explains that mechanism from the ground up — who owns the operating-system signal, how a new size reaches your screen, which widgets reflow on their own and which stay rigid, and what happens when the terminal becomes genuinely too small. The exception taxonomy that surrounds this mechanism is covered separately in [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family).

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L85-L119), [tty_guard.dart](lib/src/edge/tty_guard.dart#L1-L13)

## Why a Resize Is a First-Class Event

On a graphical platform, the windowing system reports a new size and the toolkit lays out pixels. A terminal is different: the program draws characters into a grid whose dimensions the terminal emulator owns, and when those dimensions change the operating system delivers a **window-change signal** (SIGWINCH on Unix-like systems). Nothing in your Dart code asked for it, and nothing in your code can prevent it. If your screen has already been rendered, the previously correct output is now stale — a status bar pinned to the old right edge is now floating in the middle of a line.

The governing requirement in this codebase is **FR-009**, whose edge-case list names "Terminal too small / resize" explicitly, and the behavior is pinned by acceptance test **A16** with user story **U32**. The design answer is deliberately modest: do not throw, do not crash, and do not try to freeze the geometry — simply tell interested parties the new numbers and let the layout engine do the arithmetic.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L1-L9), [tty_guard.dart](lib/src/edge/tty_guard.dart#L85-L90), [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L59-L62)

## The Two-Layer Model: Signal Owner and Relay

The single most important idea on this page is that **two different layers share the resize path, and only one of them is yours**. Zuraffa TUI does not subscribe to SIGWINCH itself. The underlying nocterm engine does that inside its stdio backend, and `ResizeHandler` is a thin, engine-agnostic relay that sits between that backend and your screen code. The class documentation states this contract directly: the subscription "is owned by nocterm's StdioBackend," and the handler exists so screens can register interest "without depending on nocterm internals."

The diagram below traces one resize event end to end. Read it left to right: the terminal emulator changes size, nocterm notices, your listener is invoked with two integers, and the resulting rebuild re-enters the layout pass.

```mermaid
flowchart LR
    A["Terminal emulator<br/>user drags window"] --> B["nocterm StdioBackend<br/>owns SIGWINCH"]
    B --> C["ResizeHandler.relayResize<br/>(cols, rows)"]
    C --> D["Your listener<br/>void Function(int, int)"]
    D --> E["setState(() {})<br/>on the owning screen"]
    E --> F["nocterm layout pass<br/>tree re-laid out"]
    F --> G["New frame painted<br/>at the new size"]
```

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L85-L115), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L50-L84)

| Layer | Owner | Responsibility | Visible in Zuraffa's public API |
|---|---|---|---|
| Signal source | Terminal emulator | Change the grid dimensions | No |
| Signal subscription | nocterm `StdioBackend` | Detect SIGWINCH, emit a resize signal | No (reached only through `nocterm.runApp`) |
| Relay | `ResizeHandler` | Hold listeners, fan out `(cols, rows)` | Yes |
| Reaction | Your listener | Request a rebuild, cache dimensions | Yes |
| Layout | nocterm layout engine | Recompute the component tree | Partly, via re-exported primitives |

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L88-L94), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L65-L75), [widgets.dart](lib/src/widgets/widgets.dart#L21-L27)

One consequence deserves emphasis for beginners: **nothing inside this repository ever calls `relayResize`.** A repository-wide search finds the class declaration and its unit test, and no production call site. That is not an omission — it is the contract. The runtime hands the whole application to `nocterm.runApp` and nocterm owns the terminal from that point on, so nocterm is the expected caller. Your job is to construct the handler and register interest; the engine supplies the numbers.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75), [tty_guard.dart](lib/src/edge/tty_guard.dart#L106-L115)

## The ResizeHandler API

`ResizeHandler` is a plain, non-`const` class with exactly one field — a list of callbacks — and four public members. There is no inheritance, no engine type in its signature, and no terminal object anywhere in it, which is precisely what makes it testable without a real terminal. The callback signature is `(int cols, int rows)`: columns first, then rows, matching the order the tests assert.

| Member | Kind | Purpose | Beginner note |
|---|---|---|---|
| `addListener(listener)` | Method | Register a callback | Call it once, typically while your screen initializes |
| `removeListener(listener)` | Method | Unregister the same callback | Pass the *same* function reference you registered |
| `relayResize(cols, rows)` | Method | Deliver a new size to everyone | Called by nocterm, not by you |
| `hasListeners` | Getter | Whether anyone is listening | Useful for cheap guards and for test assertions |

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L91-L119)

The one subtle line in the implementation is inside `relayResize`: it iterates `List.of(_listeners)` rather than `_listeners` itself. That copy is a deliberate safety measure. Without it, a listener that calls `removeListener` on itself — a very natural thing to write when a screen is being torn down — would mutate the list mid-iteration and could skip the remaining listeners. The copy costs a short-lived list per resize event, which is negligible next to the correctness it buys.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L111-L115)

Because the class carries no engine types, it is also part of the stable public surface: the package barrel re-exports the entire `tty_guard.dart` file, so `ResizeHandler` is importable from the same place as `ZuraffaTui` and `TtyGuard`. Note also that the handler is **not** registered in the dependency-injection container — the DI resolver is a pure delegation layer over the caller's container and knows nothing about resize — so if several screens need the same handler, you either construct it in one place and pass it down, or register it yourself in your own `ZuraffaDIContainer`.

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26), [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L22-L53)

## Registering Your First Resize Listener

The canonical listener body is a single `setState(() {})`. `TuiScreenState` already wraps your `buildScreen` in a focusable component and re-renders when `setState` is called, so requesting a rebuild is all a resize listener actually needs to do — the layout engine reads the new geometry on the next frame. The handler's own documentation says exactly this: listeners "typically call `setState(() {})` on their owning screen to trigger a reflow."

```dart
class DashboardScreen extends StatefulScreen {
  const DashboardScreen();

  @override
  TuiScreenState createState() => _DashboardState();
}

class _DashboardState extends TuiScreenState<DashboardScreen> {
  final ResizeHandler _resize = ResizeHandler();
  int _cols = 0;
  int _rows = 0;

  @override
  void initState() {
    super.initState();
    _resize.addListener(_onResize);
  }

  void _onResize(int cols, int rows) {
    setState(() {
      _cols = cols;
      _rows = rows;
    });
  }

  @override
  void dispose() {
    _resize.removeListener(_onResize);
    super.dispose();
  }

  @override
  Component buildScreen(BuildContext context) =>
      Text('${_cols}x$_rows');
}
```

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L96-L110), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L55-L84)

| Approach | What you write | Consequence |
|---|---|---|
| Cache the size, then `setState` | Store `cols`/`rows` in fields, rebuild | You can branch on width; costs two integers |
| `setState` only | Empty callback body | Reflows correctly, but you cannot make size-dependent decisions |
| No listener at all | Nothing | Works only if your tree is fully fluid — see the next section |
| Forget `removeListener` | Register, never unregister | A dead screen keeps getting called; the copy in `relayResize` prevents a crash, not a leak |

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L101-L115), [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L88-L105)

The reason the third row is a legitimate option, not laziness, is that most reflow happens without any listener at all. A listener is only required when *your logic* depends on the dimensions. Purely declarative trees re-lay themselves out.

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L76-L89)

## What Actually Reflows: Fluid and Rigid Widgets

When nocterm repaints after a resize, each node in your tree either absorbs the change or does not. **Fluid** nodes negotiate with the available space; **rigid** nodes keep the size they were given and let the surrounding container absorb the difference. The table below classifies the widgets this package exposes, based on how each one computes its extent.

| Widget | Category | How its size is determined | Behavior on a narrow terminal |
|---|---|---|---|
| `Row` / `Column` | Fluid | Lays children along an axis of the available box | Redistributes along that axis |
| `Expanded` | Fluid | Claims the leftover main-axis space | Right pane of the theater shrinks and grows |
| `ListView` / `Scrollable` | Fluid | Takes the available height, scrolls overflow | Content becomes scrollable instead of clipped |
| `SizedBox(width: …)` | Rigid | Fixed constant | Left pane stays 40 columns wide |
| `Positioned(...)` | Rigid | Fixed offsets and width | Overlay stays at its absolute coordinates |
| `Table` | Rigid by content | Columns sized to max-content width | Total width is content-driven, not space-driven |
| `GridView` | Rigid by config | `crossAxisCount` is fixed at construction | Column count never adapts |
| `Progress` | Rigid by config | `width` defaults to 20 characters | Bar length is constant |

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34), [table.dart](lib/src/widgets/table.dart#L22-L28), [grid_view.dart](lib/src/widgets/grid_view.dart#L10-L20), [progress.dart](lib/src/widgets/progress.dart#L9-L16), [scrollable.dart](lib/src/widgets/scrollable.dart#L3-L17)

One asymmetry is worth flagging because it surprises newcomers: the Zuraffa widget barrel re-exports `Text`, `SizedBox`, `Row`, `Column`, `Center`, `Divider`, `Spacer`, `Stack`, and `Scrollbar`, but **not** `Expanded`. The theater screen therefore reaches past the wrapper and uses `nocterm.Expanded` directly. If you want fill-the-remaining-space behavior from within the insulated surface, `Spacer` is the exported alternative; if you need `Expanded` semantics specifically, you follow the theater's pattern and name the nocterm type.

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L23), [theater_screen.dart](lib/src/theater/theater_screen.dart#L81-L85), [theater_screen.dart](lib/src/theater/theater_screen.dart#L228-L239)

## A Worked Example: The Theater Screen

The Theater replay UI is the only substantial screen in the repository, which makes it a useful specimen for reading a resize-sensitive layout. Its root is a `Column` of three parts — header, body, status bar — where the body is an `Expanded` wrapping a `Row` with stretch alignment. That single choice makes the vertical dimension entirely fluid: the header and status bar keep their natural height, and the body absorbs whatever rows remain.

```mermaid
flowchart TD
    R["TheaterScreen.build"] --> C["nocterm.Column"]
    C --> H["Header<br/>natural height"]
    C --> E["Expanded"]
    E --> RW["Row<br/>stretch"]
    RW --> L["SizedBox<br/>width = 40"]
    RW --> RT["Expanded<br/>ListView"]
    C --> S["Status bar<br/>natural height"]
    L --> O["Positioned overlay<br/>top 8, left 30, width 52"]
```

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L72-L114), [theater_screen.dart](lib/src/theater/theater_screen.dart#L120-L181)

Horizontally the picture is mixed, and the constants tell the story. The left pane is pinned at `_leftWidth = 40`, and the verdict overlay is placed at `left: 30` with `width: 52`. Those are absolute column counts, not proportions, so they do not scale — arithmetic on the overlay's own numbers puts its right edge at column 82, and the left pane consumes the first 40 columns regardless of how many exist. The right pane, being the `Expanded` sibling, is what gives and takes. This is a perfectly reasonable design for a developer tool with a known minimum window size, but it illustrates the general rule: **whatever you express as a constant will not reflow.**

Sources: [theater_screen.dart](lib/src/theater/theater_screen.dart#L72-L72), [theater_screen.dart](lib/src/theater/theater_screen.dart#L103-L110), [theater_screen.dart](lib/src/theater/theater_screen.dart#L162-L164)

## The Missing Minimum-Size Guard

FR-009 names "terminal too small" as an edge case, so it is fair to ask where the minimum-size check lives. The verified answer is: **nowhere in this codebase.** A search for minimum-size logic across `lib` and `test` matches only the doc comment that names the edge case. Correspondingly, the library doc comment lists a `TuiResizeException` among the edge-case subclasses, but no such class is ever declared — the name appears once, in that comment, and nowhere else. Resize is absorbed silently, exactly as the comment's own parenthetical promises.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L6-L9), [tty_guard.dart](lib/src/edge/tty_guard.dart#L85-L90)

The test suite pins this absence of a guard rather than a guard itself. The A16 / U32 test relays `120x40`, asserts both values arrive, then relays `20x5` and asserts that this second, absurdly small size is delivered just as faithfully. There is no clamping, no rejection, and no exception — a five-row terminal is a valid input to the relay.

Sources: [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L60-L86)

| Terminal size | What the relay does | What you should expect on screen |
|---|---|---|
| `120 x 40` | Delivers `(120, 40)` — asserted by test | Comfortable; fixed panes fit |
| `80 x 24` | Delivers `(80, 24)` — used as the first relay in the removal test | Fluid regions compress; the theater's right pane narrows |
| `20 x 5` | Delivers `(20, 5)` — asserted by test | No guard triggers; rigid constants exceed the grid |
| Any size | Never throws `TuiResizeException` | That type is documentation-only, not constructible |

Sources: [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L74-L105), [tty_guard.dart](lib/src/edge/tty_guard.dart#L6-L9)

If your application needs a graceful small-terminal experience, that policy is yours to write, and the cached-dimensions pattern above is the hook for it: compare `cols` and `rows` against your own thresholds inside the listener and render a "terminal too small" message instead of your normal tree.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L96-L110), [stateful_screen.dart](lib/src/core/stateful_screen.dart#L62-L83)

## Sizing Checklist

| Situation | Recommended approach | Why |
|---|---|---|
| Layout should simply fit the window | Fluid primitives only; no listener | The layout pass already reflows |
| You branch on width or height | `ResizeHandler` + cached `cols`/`rows` + `setState` | You need the numbers in your own logic |
| A pane must keep a fixed width | `SizedBox(width: …)` | Predictable, but does not scale |
| Content may exceed the height | `ListView` or `Scrollable` | Turns overflow into scrolling |
| Tabular data | Prefer `ListView` of rows for large sets | `Table` sizes to max-content width; `GridView` is documented as the small, fixed-grid option |
| Screen is being destroyed | `removeListener` in `dispose` | Prevents callbacks into a dead screen |

Sources: [widgets.dart](lib/src/widgets/widgets.dart#L21-L34), [grid_view.dart](lib/src/widgets/grid_view.dart#L6-L9), [table.dart](lib/src/widgets/table.dart#L22-L28), [tty_guard.dart](lib/src/edge/tty_guard.dart#L101-L115)

## Where to Go Next

The exception family that surrounds the resize path — `TuiException`, `TuiNonTtyException`, `TuiEngineInitException`, and the documentation-only `TuiResizeException` — is catalogued in [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family). To understand the boot sequence that hands terminal ownership to nocterm in the first place, read [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle). The rebuild mechanism a resize listener relies on is explained in [Declarative and Stateful Screens](9-declarative-and-stateful-screens), the widget-by-widget sizing behavior in [Widget Library Overview](16-widget-library-overview) and [Zuraffa-Specific Widgets: Table, GridView, and Progress](17-zuraffa-specific-widgets-table-gridview-and-progress), and the three-pane geometry used as the worked example here in [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout). The A16 / U32 assertions that pin this behavior are listed in [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests).