The `theater` command is the only subcommand the `zuraffa_tui` binary carries, and it is engineered as a **contract surface** rather than a mere launcher: every execution path — success, refusal, or failure — terminates with a single machine-readable summary line on stdout, a structured verdict envelope for wrapper tooling, and a deterministic exit code. This page dissects that contract at the implementation level: how `TheaterCommand` is wired into the CLI runner, how feature identifiers are resolved and validated, how the TTY guard is applied inline, and how the acceptance suite enforces the read-only guarantee. The three-pane screen the command renders is covered separately in [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout), and the fixture project that feeds it in [Theater Test Fixtures](23-theater-test-fixtures).

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L1-L23), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L13-L14)

## The Command's Place in the Package

The executable entry point is deliberately minimal: `bin/zuraffa_tui.dart` constructs a `CommandRunner<void>` named `zuraffa_tui`, registers `TheaterCommand` as its single command, and wraps execution in a `UsageException` handler that writes the error to stderr and sets `exitCode = 64` — the conventional sysexits usage-error code. This outer layer is the first rung of the command's failure taxonomy: argument-shape violations never reach the command body at all, they are intercepted by the `args` package and translated into exit 64 by the bin wrapper. The command class itself is exported from the public barrel (`lib/zuraffa_tui.dart`), so downstream packages can embed the same contract surface programmatically rather than shelling out.

Sources: [zuraffa_tui.dart](bin/zuraffa_tui.dart#L15-L28), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26)

Architecturally, `TheaterCommand` is a **thin adapter over core services**: the journal loading (`TheaterData.load`), the verdict envelope machinery (`runWithVerdictEnvelope`, `VerdictContext`), the project-root walk-up (`ProjectRoot.find`), and the JSON flag help text (`kJsonFlagHelp`) all originate from the `zuraffa` core package, while this package contributes only the command shell and the `TheaterScreen` renderer. That dependency direction is the concrete expression of the extraction described in the package overview (zuraffa#393): the TUI runtime owns presentation, core owns the journal contracts.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L25-L36), [README.md](README.md#L16-L22)

## Anatomy of TheaterCommand

`TheaterCommand` extends `Command<void>` from the `args` package and declares three metadata members — `name` (`'theater'`), `description`, and `invocation` (`zfa tdd theater <feature> [--project <dir>]`) — plus an argument parser with exactly two options: `--project` (aliased `--project-root`) for the project root, and a non-negatable `--json` flag whose help text is supplied by core's `kJsonFlagHelp`. The class also holds a `final VerdictContext _verdict` field, constructed eagerly, which serves as the envelope carrier the wrapper reads on exit (SPEC 917/#838). The `run()` override is a one-liner that delegates to `runWithVerdictEnvelope(this, _verdict, _run, featureFromRest: true)` — the `featureFromRest: true` argument instructs the wrapper to treat the first positional argument as the feature id, which is why the command body can read it from `argResults?.rest`.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L48-L78)

```mermaid
classDiagram
    class Command {
        <<args package>>
        +argParser
        +argResults
        +usageException()
    }
    class TheaterCommand {
        +VerdictContext _verdict
        +String name
        +String description
        +String invocation
        +run() Future
        -_run() Future
        -_printSummary() void
    }
    class VerdictContext {
        <<zuraffa core>>
        +VerdictOutcome outcome
        +String exitClass
        +String fix
    }
    class TheaterScreen {
        <<nocterm component>>
        +TheaterSnapshot snapshot
    }
    Command <|-- TheaterCommand
    TheaterCommand --> VerdictContext : "carries envelope"
    TheaterCommand --> TheaterScreen : "renders on TTY"
```

The division of labor between `run()` and `_run()` is the key structural insight: `runWithVerdictEnvelope` owns the cross-cutting concerns (JSON emission, exit-code dispatch, feature extraction from rest), while `_run()` contains only the domain logic — resolve, load, guard, render, summarize. Every early exit inside `_run()` follows the same three-part shape: print a human-readable message, call `_printSummary` with the appropriate `TheaterOutcome`, then populate `_verdict` and set `exitCode = 1`.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L61-L62), [theater_command.dart](lib/src/theater/theater_command.dart#L109-L133)

## Feature Resolution and Project Root

Feature resolution mirrors the `zfa tdd replay` surface with two rules: a leading `specs/` prefix is stripped (so `specs/004-login-ui` and `004-login-ui` are the same feature), and the remainder must be a **single directory segment**. The validation rejects any identifier containing a forward slash, a backslash, or equal to `.` or `..` — a path-traversal hardening measure that is verified exhaustively in the acceptance suite. The project root is either the `--project` flag normalized to an absolute path, or the result of `ProjectRoot.find(anchorDir: 'specs')`, the same walk-up used elsewhere in the toolchain.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L87-L107)

| Input shape | Example | Outcome |
|---|---|---|
| Bare feature id | `004-login-ui` | Accepted |
| `specs/`-prefixed id | `specs/004-login-ui` | Accepted, prefix stripped |
| Embedded slash | `specs/../etc` | Usage error, exit 64 |
| Backslash | `has\backslash` | Usage error, exit 64 |
| Dot / dot-dot | `.` or `..` | Usage error, exit 64 |
| Missing id | (no positional arg) | Usage error naming the requirement |

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L80-L103), [theater_command_test.dart](test/src/theater/theater_command_test.dart#L109-L131)

## The Machine Contract: One Line, Every Path

The machine contract is defined in the command's library documentation as the summary line `theater: feature=<f> behaviors=<n> cycles=<m> receipts=<k> result=<opened|non-tty|error>`, emitted as the **final stdout line on every code path** — after the TUI closes on a TTY, or immediately on any early-exit path. The line is produced by a single private method, `_printSummary`, which formats the snapshot's derived counts (`behaviors.length`, `cycles.length`, `receiptCount`) with null-safe fallbacks to zero, and appends the outcome label from the `TheaterOutcome` enum. Because there is exactly one printing site and every path routes through it, the contract cannot drift: a wrapper can always parse the last non-empty stdout line without knowing which branch executed.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L19-L22), [theater_command.dart](lib/src/theater/theater_command.dart#L193-L205)

The `TheaterOutcome` enum is a closed set of three labels — `opened`, `nonTty` (label `non-tty`), and `error` — each carrying its wire string so the Dart identifier and the machine token cannot diverge. The flowchart below traces every path from argument parsing to the summary line; note that usage errors (exit 64) are the only paths that do *not* print a summary, because they are intercepted by the bin wrapper before the command body runs.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L38-L46)

```mermaid
flowchart TD
    A[Parse arguments] --> B{Feature id present?}
    B -- No --> U1[Usage error: exit 64, no summary]
    B -- Yes --> C[Strip optional specs/ prefix]
    C --> D{Single path segment?}
    D -- No --> U2[Usage error: exit 64, no summary]
    D -- Yes --> E[Resolve project root]
    E --> F[TheaterData.load read-only]
    F -- TheaterException --> X1[Message + summary result=error, exit 1]
    F -- OK --> G{stdout is a TTY?}
    G -- No --> X2[Refusal + summary result=non-tty, exit 1]
    G -- Yes --> H[nocterm.runApp TheaterScreen]
    H -- Engine error --> X3[Message + summary result=error, exit 1]
    H -- Closed normally --> S[Summary result=opened, exit 0]
```

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L80-L191)

## The Verdict Envelope (SPEC 917/#838)

Beneath the human-facing summary line sits a second, structured contract: the **verdict envelope**. The command constructs a `VerdictContext` and hands it to `runWithVerdictEnvelope`, which reads the carrier on exit and — when `--json` is active — emits a machine verdict document. Each failure path populates the context with three fields: `outcome` (a `VerdictOutcome`, distinct from `TheaterOutcome`), an `exitClass` string that classifies the failure for tooling, and a `fix` string carrying remediation guidance. The mapping is path-specific and intentional: journal-load failures and engine failures are `VerdictOutcome.error` with `exitClass = 'error'`, while the non-TTY refusal is `VerdictOutcome.fail` with `exitClass = 'non-tty'` — the distinction lets a wrapper separate "the environment refused" from "the system broke".

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L61-L62), [theater_command.dart](lib/src/theater/theater_command.dart#L124-L131)

| Path | `outcome` | `exitClass` | `fix` guidance |
|---|---|---|---|
| Journal load failure | `error` | `error` | Resolve the journal error (run `zfa tdd run <feature>` first), then re-open |
| Non-TTY stdout | `fail` | `non-tty` | Run from an interactive terminal — the TUI cannot render on piped output |
| TUI engine failure | `error` | `error` | Re-open; if it persists, run `zfa doctor` |
| Normal close | (unset) | (unset) | None — success |

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L117-L190)

## The TTY Guard Discipline

The command applies the tui plugin's FR-009 discipline but **inlines** the check rather than importing `TtyGuard`: it computes `stdout.supportsAnsiEscapes && stdout.hasTerminal` directly. The reason is structural — the runtime's `TtyGuard.requireTty()` signals failure by throwing `TuiNonTtyException`, whereas the CLI must also emit a summary line and populate the verdict envelope before exiting, so a throw-based guard would bypass both contracts. On a non-TTY stdout the command prints an actionable message naming the feature and the loaded behavior count, then emits `result=non-tty` and exits 1 — refusing to hang or corrupt piped output, exactly as the guard family prescribes. The parallel between the two guard forms is analyzed comparatively in [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family).

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L135-L160), [tty_guard.dart](lib/src/edge/tty_guard.dart#L54-L82)

## Exit Codes and the Failure Taxonomy

The command's exit behavior is a small, closed taxonomy that a wrapper can switch on exhaustively. Exit 64 is reserved for usage violations intercepted by the bin wrapper; exit 1 covers every in-command failure (load error, non-TTY, engine error); exit 0 is reserved for a TUI that ran and closed normally.

| Symptom | Exit code | `result` | Fix |
|---|---|---|---|
| Missing feature id | 64 | — (no summary) | Add a feature: `theater 004-login-ui` |
| Path-shaped feature id | 64 | — (no summary) | Pass a single directory name, not a path |
| Unknown feature / missing or empty registry | 1 | `error` | Follow the printed remediation (`ls specs/`, `zfa tdd init`, `zfa tdd gen`) |
| Non-TTY stdout | 1 | `non-tty` | Run from a real terminal |
| TUI engine failure | 1 | `error` | Re-open; if persistent, run `zfa doctor` |
| Normal close | 0 | `opened` | Nothing — success |

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L117-L191), [zuraffa_tui.dart](bin/zuraffa_tui.dart#L22-L27)

## The Read-Only Guarantee

The command is read-only **by construction**: everything it renders is derived from `.zfa/receipts/` and `specs/<feature>/tdd/`, with no mutation and no separate state — the library documentation states this invariant explicitly, and the command body contains no write calls. This is not merely a design aspiration; it is a proven property. Acceptance behavior A6 hashes the entire fixture project — including `specs/`, `lib/`, `test/`, `.zfa/`, and the root — before and after a run using `TreeSnapshot.capture`, and asserts both `before.changedPaths(after)` and `after.changedPaths(before)` are empty, with no new files. A CI runner or a curious developer can therefore execute the replay against a live project without any risk of journal corruption.

Sources: [theater_command.dart](lib/src/theater/theater_command.dart#L12-L17), [theater_command_test.dart](test/src/theater/theater_command_test.dart#L133-L151)

## Acceptance Tests as Executable Contract

The contract is enforced by three acceptance behaviors (A5–A7) that drive the real CLI entry point in-process via `CommandRunner.runCapturing` — a zone-based stdout interceptor that captures `print` output and snapshots the dispatched exit code, since the global `exitCode` is process-global under `dart test`. Because the test harness itself runs with a piped stdout, the suite exercises the honest non-TTY path as its primary surface, which is precisely the path CI and wrapper tooling will observe.

Sources: [theater_command_test.dart](test/src/theater/theater_command_test.dart#L1-L11), [theater_command_test.dart](test/src/theater/theater_command_test.dart#L39-L75)

| Behavior | Contract clause enforced | Key assertions |
|---|---|---|
| A5 | Non-TTY refusal + resolution rules | Actionable message contains "interactive terminal"; final line is the exact summary with `result=non-tty`; exit 1; `specs/` prefix equivalence; path-shaped ids rejected; missing id named |
| A6 | Read-only guarantee | Byte-identical tree snapshots before/after, both directions, no new files |
| A7 | Honest load failures | Unknown feature names the id + remediation; missing cycle-log still loads (`cycles=0`); missing registry names the artifact path; empty registry reports "carries no behavior records" |

Sources: [theater_command_test.dart](test/src/theater/theater_command_test.dart#L77-L237)

The fixture that underpins these tests (`TheaterFixture`) builds a throwaway project seeded through the *real* core writers — `CycleLog.append` for the machine-format cycle log and `GenerationReceipt.toJson` for the receipt store — so the digests and chain lines are byte-exact by construction rather than hand-rolled; its full anatomy is documented in [Theater Test Fixtures](23-theater-test-fixtures).

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L1-L19), [theater_fixture.dart](test/src/theater/theater_fixture.dart#L168-L238)

## Where to Go Next

With the command's contract fully mapped, the natural next step is the surface it renders: [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout) dissects `TheaterScreen` — the behavior cards, the timeline/receipt/cycle right pane, and the classifier-verdict overlay. For the beginner-facing invocation guide — flags, prerequisites, and a troubleshooting table — return to [Running the Theater Replay CLI](6-running-the-theater-replay-cli). To see how the inline TTY check relates to the throw-based guard family, read [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family).