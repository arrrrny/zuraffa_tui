A terminal UI has failure modes that a conventional application never encounters: stdout may be a pipe rather than a screen, the native terminal engine may be absent, and the physical terminal may change size mid-render. Zuraffa TUI treats these not as crashes to be avoided but as **contracts to be surfaced** — each edge case becomes a named, catchable exception carrying an actionable message. This page explains the exception hierarchy rooted at `TuiException`, the `TtyGuard` that enforces the non-interactive-terminal contract, the `ResizeHandler` that absorbs resize events, and the parallel guard the Theater CLI applies to itself. The governing requirement is **FR-009**: the plugin must degrade gracefully rather than hang or corrupt output, and the tests that pin this behavior are tagged **SC-006**.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L1-L13), [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L8-L19)

## The Exception Family

The entire edge-case surface is unified under a single base class so that callers can catch every terminal-environment failure with one handler. `TuiException` implements `Exception` directly, is `const`-constructible, and carries two fields: a human-readable `message` and an optional `cause` object that preserves the underlying failure. Its `toString()` override appends the cause in parentheses only when one exists, which keeps log lines clean while retaining diagnostic depth when it matters.

```mermaid
classDiagram
    class Exception {
        <<dart core>>
    }
    class TuiException {
        +String message
        +Object? cause
        +toString() String
    }
    class TuiNonTtyException {
        <<piped stdout>>
    }
    class TuiEngineInitException {
        <<nocterm unavailable>>
    }
    Exception <|.. TuiException
    TuiException <|-- TuiNonTtyException
    TuiException <|-- TuiEngineInitException
    TuiException .. TuiResizeException : "documented only"
```

The diagram above encodes a subtlety worth stating plainly: the library doc comment enumerates **three** edge-case subclasses — `TuiNonTtyException`, `TuiEngineInitException`, and `TuiResizeException` — but only the first two exist as actual class declarations in the source. `TuiResizeException` is referenced in the documentation block yet never declared; resize is instead absorbed silently by `ResizeHandler`, which matches the doc's own parenthetical that resize "usually silently reflows." Treat the resize exception as a reserved name, not a constructible type.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L3-L12), [tty_guard.dart](lib/src/edge/tty_guard.dart#L17-L32), [tty_guard.dart](lib/src/edge/tty_guard.dart#L40-L52)

| Type | Constructible | Role | Typical trigger |
|---|---|---|---|
| `TuiException` | Yes (base) | Catch-all for the family | Any subclass instance |
| `TuiNonTtyException` | Yes | Refuse to start on piped/redirected stdout | `app \| tee log.txt`, CI runners |
| `TuiEngineInitException` | Yes | Native engine could not claim the terminal | Missing native libs, unsupported platform |
| `TuiResizeException` | No (doc only) | Reserved name; resize reflows silently | Never thrown by the current code |

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L6-L9), [tty_guard.dart](lib/src/edge/tty_guard.dart#L40-L52), [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L51-L56)

## The TTY Guard

`TtyGuard` is a `const` value type with no state — it is a pure predicate over the process's stdout, which makes it trivially testable and safe to construct inline at any call site. Its `isTty()` method deliberately applies **two** checks rather than one: `stdout.supportsAnsiEscapes` and `stdout.hasTerminal`. The dual check exists because the first can lie on certain platforms, so a piped invocation such as `zuraffa_tui_app | tee log.txt` is still correctly detected as non-interactive. The method returns `false` at the first failing check, short-circuiting without side effects.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L54-L69)

The `requireTty()` method is the enforcing wrapper: it calls `isTty()` and, on failure, throws a `const TuiNonTtyException` whose message names both the requirement ("interactive terminal") and the remediation ("Run from a real terminal, or redirect stderr only"). Apps that would rather degrade than abort are explicitly told to call `isTty()` directly and branch themselves — the guard supports both the strict and the lenient policy without forcing either.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L71-L82)

```mermaid
flowchart TD
    A["ZuraffaTui.run(rootScreen)"] --> B["const TtyGuard().requireTty()"]
    B --> C{"isTty()"}
    C -- "supportsAnsiEscapes == false" --> X["throw TuiNonTtyException"]
    C -- "hasTerminal == false" --> X
    C -- "both true" --> D["nocterm.runApp(wrapped)"]
    X --> E["caller catches TuiException"]
    D --> F["terminal owned by nocterm"]
```

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75), [tty_guard.dart](lib/src/edge/tty_guard.dart#L65-L82)

## Wiring the Guard into the Lifecycle

The guard is not merely available — it is **mandatory on the boot path**. `ZuraffaTui.run` resolves its optional `di`, `theme`, and `keys` arguments to defaults, then invokes `const TtyGuard().requireTty()` as a bare statement before any engine work begins. Because the call sits above the `nocterm.runApp` handoff, a non-TTY process fails fast with a structured exception instead of entering an event loop it can never render into. The runtime's own doc comment restates the contract: non-TTY yields `TuiNonTtyException`, engine-init failure yields `TuiEngineInitException`, and both are catchable as `TuiException`.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L36-L40), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L55-L74)

The test suite pins this wiring from two directions. The unit test asserts that `isTty()` is consistent with `stdout.hasTerminal`, that `requireTty()` throws with a message mentioning "interactive" or "tty", and that `TuiNonTtyException` is assignable to `TuiException`. The pure-Dart init test (SC-006) re-asserts the same contract under `dart test` — where stdout is typically piped — and additionally constructs a `TuiEngineInitException` with a `cause` to prove the cause survives into `toString()`.

Sources: [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L11-L57), [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L48-L72)

## The Resize Path

Resize is handled by inversion of the exception model: instead of throwing, `ResizeHandler` maintains a list of `void Function(int cols, int rows)` listeners and relays new dimensions to each. The runtime owns the actual SIGWINCH subscription inside nocterm's `StdioBackend`; `ResizeHandler` is the abstraction that lets screens register interest without depending on nocterm internals. `relayResize` iterates over a **copy** of the listener list (`List.of(_listeners)`), so a listener that removes itself during dispatch cannot corrupt the iteration. Typical listeners call `setState(() {})` on their owning screen to trigger a reflow.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L85-L119)

| Concern | `TtyGuard` | `ResizeHandler` |
|---|---|---|
| State | None (`const`) | Mutable listener list |
| Failure policy | Throw `TuiNonTtyException` | Silent reflow via listeners |
| Listener API | N/A | `addListener` / `removeListener` / `hasListeners` |
| Iteration safety | N/A | Dispatches over `List.of(...)` copy |
| Test coverage | A15 / U31, U33 | A16 / U32 |

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L57-L119), [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L59-L106)

The resize tests confirm the contract behaviorally: `relayResize(120, 40)` delivers both dimensions and increments a call counter, a second relay to a very small `20x5` terminal still delivers (proving no minimum-size guard exists at this layer), and `removeListener` stops further callbacks while flipping `hasListeners` to `false`.

Sources: [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L60-L105)

## The Parallel Guard in the Theater CLI

The Theater replay command applies the same FR-009 discipline but **inlines** the check rather than importing `TtyGuard`, because it runs as a CLI that must also emit a machine-readable summary line and a verdict envelope. It computes `stdout.supportsAnsiEscapes && stdout.hasTerminal` directly, and on failure prints an actionable message, records `TheaterOutcome.nonTty`, sets the verdict's `exitClass` to `'non-tty'` with a remediation string, and exits `1`. Engine startup is wrapped in a generic `try/catch` that maps any `nocterm.runApp` failure to `TheaterOutcome.error` — the CLI does not construct `TuiEngineInitException`, it reports the raw error text instead.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L135-L160), [theater_command.dart](lib/src/theater/theater_command.dart#L162-L185)

| Dimension | `ZuraffaTui.run` path | Theater CLI path |
|---|---|---|
| Guard form | `TtyGuard().requireTty()` | Inline `supportsAnsiEscapes && hasTerminal` |
| Non-TTY signal | Throws `TuiNonTtyException` | Prints + `exitCode = 1` + verdict `non-tty` |
| Engine failure signal | `TuiEngineInitException` (by contract) | Generic catch → `TheaterOutcome.error` |
| Machine contract | None | Final `theater:` summary line |
| Exit code | Caller-defined | `1` on any failure |

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L59-L75), [theater_command.dart](lib/src/theater/theater_command.dart#L138-L190)

The CLI's outermost wrapper adds one more layer: `bin/zuraffa_tui.dart` catches `UsageException` from the argument runner, writes it to stderr, and sets `exitCode = 64` — the conventional sysexits usage-error code. This is a separate concern from the TTY family but completes the CLI's failure taxonomy.

Sources: [zuraffa_tui.dart](bin/zuraffa_tui.dart#L15-L28)

## Catching the Family in Practice

Because every edge-case type inherits from `TuiException`, application code needs only one handler to cover the terminal-environment failures it can encounter at boot. The recommended shape is to wrap the `ZuraffaTui.run` call, catch `TuiException`, print `e.message` to stderr, and exit non-zero — while optionally branching on `isTty()` beforehand if a non-interactive fallback is preferable to an abort. The `cause` field is the place to look when the message alone is insufficient, since `toString()` already surfaces it inline for logs.

Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L17-L32), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L36-L40)

## Where to Go Next

The resize behavior described here is the entry point to [Terminal Resize Handling](19-terminal-resize-handling), which covers how reflow propagates through the widget tree. For the boot sequence that the guard protects, see [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle). The Theater CLI's machine contract and verdict envelope are detailed in [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract), and the SC-006 assertions that pin graceful degradation are catalogued in [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests).