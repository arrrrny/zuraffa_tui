The **Theater Replay CLI** is the companion command-line tool shipped with `zuraffa_tui` that opens a **read-only, three-pane terminal UI** for replaying a feature's TDD journal — its behavior cards, cycle-log timeline, and generation receipts. This page is a beginner-oriented, step-by-step guide to invoking the command, understanding what it prints, and diagnosing the most common failures. It deliberately stops short of the internal screen layout and machine-contract internals, which are covered in [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout) and [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract).

Sources: [bin/zuraffa_tui.dart](bin/zuraffa_tui.dart#L1-L29), [README.md](README.md#L45-L51)

## What the Theater Replay CLI Is

The CLI is a single Dart executable named `zuraffa_tui` that today carries exactly one subcommand, `theater`. Its job is to visualize the receipts and the cycle-log for one feature as an interactive terminal UI, and it is **read-only by construction**: everything it renders is derived from `.zfa/receipts/` and `specs/<feature>/tdd/`, with no mutation and no separate state. Because it never writes, you can run it freely against a real project without fear of corrupting the journal.

Sources: [bin/zuraffa_tui.dart](bin/zuraffa_tui.dart#L7-L20), [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L1-L23)

The command is exposed two ways. As the package's own binary you invoke it with `dart run`, and as part of the larger `zfa` toolchain it is aliased to `zfa tdd theater`. Both resolve to the same `TheaterCommand` implementation.

| Invocation form | Example | When to use it |
| --- | --- | --- |
| Package binary | `dart run zuraffa_tui:zuraffa_tui theater specs/004-login-ui` | You depend on `zuraffa_tui` directly |
| `zfa` alias | `zfa tdd theater 004-login-ui` | You work inside the full Zuraffa CLI |

Sources: [README.md](README.md#L45-L51), [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L64-L74)

## Prerequisites

Before you run the command, confirm three things. First, you need the **Dart SDK 3.11 or newer**, which is the version constraint declared by the package. Second, your project must contain a feature journal under `specs/<feature>/tdd/` (an `artifacts.json` registry, a `test-list.md`, and a `cycle-log.md`) plus a `.zfa/receipts/` store — the command loads these read-only and fails honestly if they are missing. Third, and most importantly, you must run it from a **real interactive terminal (a TTY)**; the TUI cannot render on piped or redirected output.

Sources: [pubspec.yaml](pubspec.yaml#L13-L23), [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L109-L117)

## Invoking the Command

The full syntax is `theater <feature> [--project <dir>] [--json]`. The `<feature>` argument is required; if you omit it the command raises a usage error that names the requirement. The `--project` flag (aliased `--project-root`) points at the project root, and when omitted the command walks up to find the nearest `pubspec.yaml` or `specs/` anchor.

Sources: [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L48-L58), [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L80-L85)

Feature resolution is forgiving about the `specs/` prefix but strict about shape. A leading `specs/` is stripped so `specs/004-login-ui` and `004-login-ui` resolve to the same feature. However, the remainder must be a **single directory segment** — any embedded slash, backslash, `.`, or `..` is rejected as a usage error rather than traversed, which keeps the command from escaping the specs tree.

Sources: [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L87-L103)

The following flowchart traces the exact decision path the command takes from argument parsing to the final summary line. Each branch corresponds to a distinct outcome you may observe when running it.

```mermaid
flowchart TD
    A[Parse arguments] --> B{Feature id present?}
    B -- No --> U1[Usage error: exit 64]
    B -- Yes --> C[Strip optional specs/ prefix]
    C --> D{Single path segment?}
    D -- No --> U2[Usage error: exit 64]
    D -- Yes --> E[Resolve project root]
    E --> F[Load journal read-only]
    F -- TheaterException --> X1[Print error + summary, exit 1]
    F -- OK --> G{stdout is a TTY?}
    G -- No --> X2[Print refusal + summary, exit 1]
    G -- Yes --> H[Run TheaterScreen TUI]
    H -- Engine error --> X3[Print error + summary, exit 1]
    H -- Closed --> S[Print summary: result=opened, exit 0]
```

Sources: [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L80-L191)

## What You See: The Three-Pane Layout

On a TTY the command hands the terminal to `nocterm` and renders `TheaterScreen`, a standalone minimal TUI. The layout has three regions: a **left pane** of scrollable spec annotation cards (one per registered behavior), a **right pane** that shows the cycle-log timeline and switches to a receipt or an evidence diff on selection, and a **bottom status line** with live counts and the key map. A header bar across the top names the feature and marks the view as read-only.

Sources: [lib/src/theater/theater_screen.dart](lib/src/theater/theater_screen.dart#L1-L28), [lib/src/theater/theater_screen.dart](lib/src/theater/theater_screen.dart#L76-L156)

```mermaid
flowchart LR
    subgraph Theater["TheaterScreen (read-only)"]
        H[Header: feature name]
        L[Left pane: behavior spec cards]
        R[Right pane: timeline / receipt / cycle diff]
        S[Bottom: status line + key map]
    end
    H --- L
    H --- R
    L -->|activate behavior| R
    S --- L
    S --- R
```

Sources: [lib/src/theater/theater_screen.dart](lib/src/theater/theater_screen.dart#L120-L181)

## Keyboard and Mouse Controls

The screen is driven entirely from the keyboard, with mouse clicks as a shortcut. `Tab` (or the left/right arrows) moves focus between the behavior list and the timeline; the up/down arrows move the selection within the focused pane; `Enter` activates the selection; `?` opens the classifier verdict; and `q` quits. Activating a behavior expands its card and drives the right pane to that behavior's receipt, while activating a cycle shows its evidence diff.

| Key / action | Effect |
| --- | --- |
| `↑` / `↓` | Move selection in the focused pane |
| `Tab` or `←` / `→` | Switch focus between behaviors and timeline |
| `Enter` | Activate selection (expand card / open cycle diff) |
| `?` | Open the classifier-verdict overlay |
| `Esc` / `Backspace` | Return the right pane to timeline mode |
| `q` | Quit the TUI |
| Mouse click | Activate a behavior card or a timeline row |

Sources: [lib/src/theater/theater_screen.dart](lib/src/theater/theater_screen.dart#L447-L536), [lib/src/theater/theater_screen.dart](lib/src/theater/theater_screen.dart#L396-L423)

## The Machine Contract: The Summary Line

Regardless of which path the command takes, it prints exactly one machine-readable summary line as the **final line of stdout** — after the TUI closes on a TTY, or immediately on any early-exit path. The line has a fixed shape: `theater: feature=<f> behaviors=<n> cycles=<m> receipts=<k> result=<opened|non-tty|error>`. This makes the command safe to script: you can always parse the last line to learn the outcome.

Sources: [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L19-L22), [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L193-L205)

| `result` value | Meaning |
| --- | --- |
| `opened` | The TUI ran and closed normally (exit 0) |
| `non-tty` | stdout was not an interactive terminal (exit 1) |
| `error` | The journal failed to load or the TUI engine failed (exit 1) |

Sources: [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L38-L46)

## Exit Codes and Troubleshooting

The command uses a small, predictable set of exit codes. Use this table to map what you observed to the fix.

| Symptom | Exit code | `result` | Fix |
| --- | --- | --- | --- |
| Missing feature id | 64 | — | Add a feature: `theater 004-login-ui` |
| Path-shaped feature id | 64 | — | Pass a single directory name, not a path |
| Unknown feature | 1 | `error` | Run `ls specs/`, then `zfa tdd init <feature>` |
| Missing/empty registry | 1 | `error` | Run `zfa tdd gen <behavior-id> --feature` |
| Non-TTY stdout | 1 | `non-tty` | Run from a real terminal |
| TUI engine failure | 1 | `error` | Re-open; if it persists run `zfa doctor` |
| Normal close | 0 | `opened` | Nothing — success |

Sources: [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L117-L191), [test/src/theater/theater_command_test.dart](test/src/theater/theater_command_test.dart#L153-L237)

## Non-TTY Behavior (CI and Piped Output)

If you run the command in CI or pipe its output, it will **refuse to start the TUI** rather than hang or corrupt the stream. It prints an actionable message telling you the TUI requires an interactive terminal, then prints the summary line with `result=non-tty` and exits 1. This is the same TTY-guard discipline the runtime applies everywhere, and it is verified by the acceptance tests, which drive the real CLI under a piped stdout and assert both the message and the exact summary line.

Sources: [lib/src/theater/theater_command.dart](lib/src/theater/theater_command.dart#L135-L160), [test/src/theater/theater_command_test.dart](test/src/theater/theater_command_test.dart#L77-L93)

## The Read-Only Guarantee

The theater never writes to your project. The acceptance suite proves this end to end by hashing the entire fixture project — including `specs/`, `lib/`, `test/`, and `.zfa/` — before and after a run and asserting the trees are byte-identical with no new files. You can therefore run the replay as often as you like during development without side effects.

Sources: [test/src/theater/theater_command_test.dart](test/src/theater/theater_command_test.dart#L133-L151), [test/src/theater/theater_fixture.dart](test/src/theater/theater_fixture.dart#L1-L19)

## Next Steps

Now that you can run the replay, continue with the pages that explain what it does under the hood and how the pieces fit together: read [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract) for the full contract and verdict envelope, then [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout) for the pane-by-pane rendering. If you are new to the runtime itself, return to [Rendering Your First Screen](3-rendering-your-first-screen) to see how ordinary (non-theater) screens are built, and consult [Installation and the Mono-Version Policy](5-installation-and-the-mono-version-policy) for environment setup.