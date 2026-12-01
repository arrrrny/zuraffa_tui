Two small but load-bearing test files guard the promises that make Zuraffa TUI a *predictable* toolkit rather than a loose collection of widgets. `conformance_test.dart` proves that any two independently built Zuraffa TUIs share one visual and interaction vocabulary (the **SC-003** cross-app consistency contract), while `pure_dart_init_test.dart` proves the plugin boots from a plain `dart` `main()` with no Flutter SDK and fails *loudly and clearly* when the terminal is unavailable (the **SC-006** pure-Dart init and graceful-degradation contract). Together they are the executable form of the project's portability and consistency requirements — the tests you run to answer "did we accidentally break the promise that every Zuraffa app looks and behaves the same, and still runs anywhere Dart runs?" This page dissects both suites assertion by assertion, then documents the shared test infrastructure that makes them reliable under `dart test`.
Sources: [conformance_test.dart](test/src/conformance_test.dart#L1-L21), [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L1-L20)

## The Two Contracts at a Glance
The two files are deliberately complementary: one guards *consistency across apps*, the other guards *portability of the runtime*. Neither boots a live terminal — both are type-level and value-level assertions that run fast and deterministically in CI. The table below maps each contract to its requirement IDs, the public surface it pins down, and the concrete assertions that enforce it.

| Dimension | SC-003 Conformance | SC-006 Pure-Dart Init |
|---|---|---|
| Core question | Do two apps share one look-and-feel? | Does the plugin run without Flutter, and degrade gracefully? |
| Requirement IDs | A24 (1)–(4), FR-005, FR-006 | A25, A15, A19, FR-009, FR-012 |
| Public surface pinned | `ZuraffaTuiTheme.defaultTheme`, `KeyBindings.defaults`/`merge`, `ZuraffaTui.run` signature | `ZuraffaTui.run`, `TtyGuard`, `TuiNonTtyException`, `TuiEngineInitException`, `pubspec.yaml` |
| Boot required? | No — types constructed directly | No — types resolved + files inspected |
| Failure it catches | An app drifting to a private theme or keymap | A Flutter dependency sneaking in, or a silent hang on piped stdout |

The conformance suite models "two apps" as two independent `(theme, keys)` record pairs constructed the same way real `zuraffa_tui_app` and `another_zuraffa_tui_app` packages would build them, explicitly *not* sharing a reference so the equality check is meaningful.
Sources: [conformance_test.dart](test/src/conformance_test.dart#L22-L34), [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L8-L19)

## Anatomy of the SC-003 Conformance Suite
The conformance suite is a single `group` containing four tests, each pinning one facet of the cross-app contract. The flow below shows how the two simulated apps flow through the four assertions; the runtime is never booted, so the entire suite is pure construction and value comparison.

```mermaid
flowchart TD
    A["Build tuiA and tuiB<br/>(theme + keys, independent)"] --> B["A24 (1)<br/>Shared theme vocabulary"]
    A --> C["A24 (2)<br/>Canonical keyboard defaults"]
    A --> D["A24 (3)<br/>Override precedence"]
    A --> E["A24 (4)<br/>Identical run() signature"]
    B --> B1["theme equality by value<br/>+ full token set present"]
    C --> C1["q/Ctrl+C quit, Enter confirm,<br/>arrows navigate, Tab/Shift+Tab focus"]
    D --> D1["App A overrides quit→Q;<br/>App B keeps defaults"]
    E --> E1["ZuraffaTui.run typed as<br/>Future<void> Function(Screen, {...})"]
```

The suite's opening comment is itself a specification: it enumerates the three conformance obligations (shared theme, canonical keys, one override wins) and states plainly that the runtime is not booted because the test exercises the *type-level contract*, deferring the live boot smoke to a separate runtime test.
Sources: [conformance_test.dart](test/src/conformance_test.dart#L8-L20), [conformance_test.dart](test/src/conformance_test.dart#L36-L128)

### Assertion 1 — One Shared Theme Vocabulary
The first test asserts two things about each app's theme: the two apps' themes are **equal by value** (not by reference, since they may be constructed independently), and the vocabulary is *complete*. Completeness is checked by asserting the runtime type of every token slot — the four brand colors, the four emphasis levels, three spacing steps, and the four status colors — so a future refactor that drops a token fails loudly rather than silently narrowing the vocabulary. Value equality holds because `ZuraffaTuiTheme` and every token class (`TuiColor`, `TuiEmphasis`, `TuiSpacing`, `TuiStatusColors`) implement structural `==` and `hashCode`.
Sources: [conformance_test.dart](test/src/conformance_test.dart#L36-L59), [theme.dart](lib/src/theme/theme.dart#L217-L239)

### Assertion 2 — Canonical Keyboard Defaults
The second test walks both apps' `KeyBindings` and asserts the canonical FR-006 defaults through the `matches(key, action)` query: `q` and `Ctrl+C` quit, `Enter` confirms, the four arrow keys navigate, and `Tab`/`Shift+Tab` cycle focus. Because the assertion is expressed as *behavioral* `matches` calls rather than raw map inspection, it stays valid even if the internal table representation changes — only the observable key-to-action mapping is pinned.
Sources: [conformance_test.dart](test/src/conformance_test.dart#L61-L77), [key_bindings.dart](lib/src/input/key_bindings.dart#L98-L125)

### Assertion 3 — Override Precedence
The third test is the most instructive: it builds a *third* keymap for App A via `KeyBindings.merge(appOverrides: {quit: {'Q'}})` while App B keeps defaults, then asserts the full precedence matrix. App A's `Q` quits and its `q` no longer does; App B's `q` still quits and `Q` does not; and — critically — both apps retain every *unoverridden* default (`Enter` confirms, `Tab` cycles focus in both). A final line re-asserts that overriding keys does not perturb the theme, decoupling the two vocabularies. This mirrors the documented `merge` precedence where app overrides win, plugin overrides replace, and defaults fill the rest.
Sources: [conformance_test.dart](test/src/conformance_test.dart#L79-L109), [key_bindings.dart](lib/src/input/key_bindings.dart#L127-L156)

### Assertion 4 — The Entry-Point Signature Is Fixed
The fourth test pins the public API surface by binding `ZuraffaTui.run` to a local variable and asserting its *static function type*: `Future<void> Function(Screen, {ZuraffaDIContainer? di, ZuraffaTuiTheme? theme, KeyBindings? keys})`. This is a compile-time-shaped contract — if anyone adds a required parameter, renames the return type, or changes a named argument, the `isA<...>()` check fails. It guarantees that a downstream developer can always write `await ZuraffaTui.run(MyRootScreen())` from a pure-Dart `main()`. The `Screen` type is the nocterm-adapting base component, and `ZuraffaDIContainer` is re-exported from Zuraffa core, so the signature is expressed entirely in stable public terms.
Sources: [conformance_test.dart](test/src/conformance_test.dart#L111-L127), [component.dart](lib/src/core/component.dart#L21-L23), [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L20-L20)

## Anatomy of the SC-006 Pure-Dart Init Suite
The pure-Dart suite proves portability and graceful degradation with four tests. Its central mechanism is subtle: the file *loading at all* under `dart test` (rather than `flutter test`) is itself the proof of the pure-Dart contract, and the remaining assertions inspect the resolved public surface, the package metadata, and the TTY guard's behavior.

```mermaid
flowchart TD
    P["findProjectRoot()<br/>(cached, CWD-independent)"] --> T1
    T1["A25: types resolvable<br/>ZuraffaTui.run + TtyGuard"] --> T2
    T2["A25 cont.: pubspec purity<br/>sdk ^3.11.0, nocterm ^0.9.0,<br/>core has no nocterm"] --> T3
    T3["A15: non-TTY stdout<br/>requireTty throws TuiNonTtyException"] --> T4
    T4["A19: engine-init failure<br/>TuiEngineInitException message + cause"]
```

The suite resolves the repository root once at the top of `main()` via the shared `findProjectRoot()` helper, because the pubspec-purity test needs to read *two* pubspecs — the plugin's own and the Zuraffa core checkout it depends on.
Sources: [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L20-L22), [project_root.dart](test/helpers/project_root.dart#L10-L46)

### Assertion A25 — Compiles Under Dart, Not Flutter
The first test asserts that the two load-bearing public types are resolvable: `ZuraffaTui.run` is a `Function`, and `const TtyGuard()` is a `TtyGuard`. The comment makes the reasoning explicit — the mere fact that this file loads under `dart test` proves the plugin has no `package:flutter` / `flutter_test` dependency, and these assertions confirm the public type surface is intact.
Sources: [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L23-L30)

### Assertion A25 (continued) — Pubspec Purity
The second test reads the plugin's `pubspec.yaml` and asserts three facts: the SDK constraint is `sdk: ^3.11.0` (Dart, never `flutter`), `nocterm: ^0.9.0` is a *regular* dependency of the runtime package, and — via the resolved `repoRoot` — the Zuraffa **core** pubspec no longer carries `nocterm` at all (referencing zuraffa #393). This is the architectural guard that keeps the terminal engine a concern of *this* package rather than every downstream consumer of core. The current pubspec confirms all three: `sdk: ^3.11.0`, `nocterm: ^0.9.0` under `dependencies`, and the comment "Pure Dart — no package:flutter (FR-012)".
Sources: [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L32-L46), [pubspec.yaml](pubspec.yaml#L13-L23)

### Assertion A15 — Non-TTY stdout Degrades Loudly
The third test exercises the graceful-degradation path. Under `dart test`, stdout is piped, so `TtyGuard.isTty()` is typically `false` and `requireTty` must throw a `TuiNonTtyException`; the test branches so that on a real terminal (where `isTty()` is `true`) it instead asserts `requireTty()` returns normally. This dual-branch design keeps the test correct whether it runs in CI's piped runner or a developer's interactive terminal. The guard's `isTty()` checks both `stdout.supportsAnsiEscapes` and `stdout.hasTerminal` so piped output is caught even on platforms where the former is unreliable, and `requireTty` throws a `TuiNonTtyException` carrying an actionable "run from a real terminal" message.
Sources: [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L48-L58), [tty_guard.dart](lib/src/edge/tty_guard.dart#L65-L82)

### Assertion A19 — Engine-Init Failure Is Actionable
The fourth test constructs a `TuiEngineInitException` with a message and a `cause`, then asserts the message mentions both `nocterm` and `terminal`, the `cause` is preserved verbatim, and `toString()` surfaces both the message and the underlying cause (`libtinfo`). This pins the FR-009 requirement that a missing native dependency produces an *actionable* error rather than a raw crash. The exception's base `TuiException.toString()` is what appends `(cause: …)`, which is why the assertion on `toString()` containing `libtinfo` holds.
Sources: [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L60-L72), [tty_guard.dart](lib/src/edge/tty_guard.dart#L18-L52)

## The Exception Family That Makes Degradation Testable
Both degradation assertions rely on a single catchable hierarchy. `TuiException` is the base carrying a human-readable `message` and an optional `cause`; `TuiNonTtyException` and `TuiEngineInitException` are thin subclasses that add no fields but give callers a precise type to catch. Because `ZuraffaTui.run` invokes `TtyGuard().requireTty()` before handing control to nocterm, the same exceptions the tests construct in isolation are the ones a real app receives on a bad terminal — the tests and the runtime share one source of truth.
Sources: [tty_guard.dart](lib/src/edge/tty_guard.dart#L17-L52), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L59-L63)

## Shared Infrastructure: Resolving the Project Root
The pure-Dart suite's pubspec test needs a reliable path to the repository root, but under `dart test` the working directory is unreliable and `Platform.script` points at a pre-compiled `.dill` in a temp dir. The `findProjectRoot()` helper solves this with a layered, cached strategy that never guesses: it first tries `Isolate.resolvePackageUri` (CWD-independent), then pure string URI parsing, then `Platform.script.toFilePath()`, then a guarded walk up from CWD (skipping temp paths), then `git rev-parse`, and finally `.dart_tool/package_config.json`. A `_ensureValidCwd()` step recovers the process CWD to a known-good directory if it has been deleted, and a diagnostics buffer is attached to the `StateError` thrown when every strategy fails. The result is cached after the first success so concurrent test files pay the cost once.
Sources: [project_root.dart](test/helpers/project_root.dart#L10-L46), [project_root.dart](test/helpers/project_root.dart#L52-L113)

## How These Tests Execute
Both files are ordinary `package:test` suites, so they run under the same `dart test` gate the CI workflow defines. The GitHub Actions matrix runs `dart pub get`, `dart analyze --fatal-infos`, and `dart test` across `ubuntu-latest` and `macos-latest`, meaning the pure-Dart init contract is verified on two operating systems with the stable Dart SDK. Because these suites never boot nocterm, they need no TTY and pass identically in the piped CI runner — the exact environment the A15 branch is designed to detect.
Sources: [test.yml](.github/workflows/test.yml#L12-L29), [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L48-L58)

## Running the Suites Locally
To reproduce the gate on your own machine, run the whole suite with `dart test`, or scope to a single contract with a name filter. The commands below target each file directly; no Flutter SDK or real terminal is required.

```bash
# Full suite (what CI runs)
dart test

# Just the cross-app conformance contract (SC-003)
dart test test/src/conformance_test.dart

# Just the pure-Dart init + graceful degradation contract (SC-006)
dart test test/src/pure_dart_init_test.dart
```

If you prefer to run the entire CI gate — analyze plus test — exactly as the workflow defines it, the repository ships a local runner that parses the workflow at run time rather than duplicating it; that tooling is documented separately.
Sources: [test.yml](.github/workflows/test.yml#L24-L29), [conformance_test.dart](test/src/conformance_test.dart#L21-L22), [pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L20-L22)

## Where These Contracts Sit in the Test Pyramid
These two files sit at the *contract* layer: they assert types, values, and metadata without booting the runtime. The live boot smoke that the conformance file defers to lives in the runtime test, and the theater replay fixtures exercise the machine contract at a higher level. Understanding the division prevents confusion about why neither file here starts a terminal.

| Layer | File | Boots runtime? | Guards |
|---|---|---|---|
| Contract (this page) | `conformance_test.dart`, `pure_dart_init_test.dart` | No | Cross-app consistency, pure-Dart portability |
| Runtime smoke | `test/src/runtime/zuraffa_tui_test.dart` | No (type contract) | `run` signature acceptance |
| Theater fixtures | `test/src/theater/*` | Fixture-driven | Replay machine contract |

Sources: [conformance_test.dart](test/src/conformance_test.dart#L18-L20), [zuraffa_tui_test.dart](test/src/runtime/zuraffa_tui_test.dart#L8-L33)

## Next Steps
Now that you understand the two foundational contracts, follow the catalog to see the surrounding quality-and-delivery story: read [Theater Test Fixtures](23-theater-test-fixtures) for how replay-based tests exercise the machine contract, then [Local CI and Publishing Workflow](24-local-ci-and-publishing-workflow) for the tooling that runs these suites and ships the package. To understand the exceptions these tests construct, see [TTY Guard and the Exception Family](18-tty-guard-and-the-exception-family); for the theme and keymap vocabularies they pin, see [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary) and [Key Actions and Override Precedence](15-key-actions-and-override-precedence).