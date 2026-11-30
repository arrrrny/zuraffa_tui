The **Theater Test Fixtures** page documents the single reusable test artifact that underpins the entire theater replay test suite: [`TheaterFixture`](test/src/theater/theater_fixture.dart). This fixture is the ground truth against which both the CLI contract (acceptance behaviors A5–A7) and the TUI rendering contract (A1–A4) are verified. Rather than mocking the journal, the fixture constructs a **real, throwaway Dart project on disk** whose artifacts are produced by the *production* writers — so what the tests assert against is byte-for-byte what `zuraffa_tui theater 004-login-ui` renders on a real TTY. This page is scoped strictly to the fixture's design, the on-disk contract it materializes, and how its two consumer suites drive it; the command's machine contract and the three-pane layout are covered separately in [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract) and [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout).

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L1-L19)

## Architectural Role and Design Principles

The fixture exists to satisfy a single, exacting requirement: the theater replay surface must be tested against **honest evidence**, never against invented or hand-written fixtures that could drift from the real format. To that end, `TheaterFixture` is a *project factory* — a private-constructor class whose only public entry point is the static `create` factory. It materializes a complete `specs/<feature>/tdd/` journal, a `lib/`+`test/` subject pair, and a `.zfa/receipts/` store inside a fresh system-temp directory, then hands back a handle exposing typed path getters. The class deliberately seeds its cycle log through the **real `CycleLog.append` writer** and its receipts through the **real `GenerationReceipt.toJson` serializer**, so the schema-1 chain lines and `proof.v1` documents are correct *by construction* rather than by string imitation.

A defining constraint is stated in the fixture's own header: **no `dart test` is ever spawned**, which keeps the fixture *kernel-cache safe* — it can be created and torn down hundreds of times across a suite without polluting the Dart kernel cache or leaking subprocesses. This is why the fixture writes subject and test files as inert bytes (`void main() {}`) whose only job is to be hashed into receipt digests, not executed.

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L1-L33)

The following diagram shows the fixture's position as the shared substrate beneath both consumer suites:

```mermaid
graph TD
    FX["TheaterFixture.create()"]
    FX -->|writes| PROJ["Temp Dart project on disk"]
    PROJ --> REG["specs/004-login-ui/tdd/artifacts.json"]
    PROJ --> TL["specs/004-login-ui/tdd/test-list.md"]
    PROJ --> CL["specs/004-login-ui/tdd/cycle-log.md"]
    PROJ --> SUBJ["lib/ + test/ subject files"]
    PROJ --> RCPT[".zfa/receipts/ (flat + per-feature)"]

    PROJ --> CMD["theater_command_test.dart (A5–A7)"]
    PROJ --> SCR["theater_screen_test.dart (A1–A4)"]

    CMD -->|drives| CLI["TheaterCommand via CliRunner.runCapturing"]
    SCR -->|drives| TUI["TheaterScreen via NoctermTester"]
```

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L33-L78), [theater_command_test.dart](test/src/theater/theater_command_test.dart#L1-L24), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L1-L23)

## The Fixture Factory and Its Configuration

`TheaterFixture.create` is the sole constructor path. It allocates a temp directory prefixed `zfa_theater_fixture_`, writes a minimal `pubspec.yaml`, creates the `tdd/` directory, and then conditionally materializes each artifact group according to four flags. The canonical feature is fixed to the constant `loginUi = '004-login-ui'`, which is the exact exit-criterion invocation `zfa tdd theater 004-login-ui`. The factory returns a `Future<TheaterFixture>` because the cycle-log seeding and receipt hashing perform real async I/O.

| Parameter | Default | Effect when enabled | Effect when disabled |
| --- | --- | --- | --- |
| `featureName` | `'004-login-ui'` | Names the `specs/<feature>/` directory and threads through every artifact | — (structural) |
| `withRegistry` | `true` | Writes `artifacts.json`, `test-list.md`, subject/test files, **and** receipts | Skips the registry, test list, subjects, and receipts — used to assert the missing-registry load error |
| `withCycleLog` | `true` | Seeds `cycle-log.md` through the real `CycleLog.append` (A1 red+green, A2 red) | Leaves no cycle log — every behavior renders `pending`, `cycles=0` |
| `perFeatureReceipts` | `false` | Writes receipts under `.zfa/receipts/<feature>/` (the issue's layout) | Writes receipts to the flat `.zfa/receipts/` store |

The receipts are gated on `withRegistry` because their SHA-256 digests are computed over the real subject bytes; when the registry is skipped, the no-registry path asserts the load error rather than the receipts, so writing them would be meaningless.

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L43-L78)

## The On-Disk Layout Materialized

Every fixture is a self-contained miniature project. The path getters (`featureDir`, `cycleLogPath`, `registryPath`) and the `subjectRel`/`testRel` helpers encode the registry's canonical shape, so tests never hard-code paths — they ask the fixture. The `_snake` helper lowercases and hyphen-to-underscore transforms a behavior id to derive the subject/test filenames.

```
zfa_theater_fixture_XXXX/
├── pubspec.yaml                              # name: theater_fixture, sdk ^3.11.0
├── specs/004-login-ui/tdd/
│   ├── artifacts.json                        # 3-behavior registry (A1/A2/A3)
│   ├── test-list.md                           # canonical 4-column test list
│   └── cycle-log.md                           # seeded via real CycleLog.append
├── lib/src/login/
│   ├── a1_subject.dart                        # "// marker: A1-implemented"
│   ├── a2_subject.dart
│   └── a3_subject.dart
├── test/login/
│   ├── a1_test.dart                           # inert: void main() {}
│   ├── a2_test.dart
│   └── a3_test.dart
└── .zfa/receipts/                             # flat store (proof.v1 docs)
    └── <stamp>-<cmd>-<target>.json
```

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L55-L90), [theater_fixture.dart](test/src/theater/theater_fixture.dart#L154-L166)

The registry is emitted as pretty-printed JSON (`JsonEncoder.withIndent('  ')`) carrying a `feature` header and a `records` array; each record binds a `behavior_id`, its `source_criterion`, the `test_path`/`subject_path` pair, a `runnable_test_name`, and `created`/`created_at` provenance fields. The test list is the canonical four-column markdown table (`id | behavior | traces | state`) with a `loop: outside-in` front-matter header.

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L94-L152)

## The Three-Behaviors Journal

The fixture's semantic core is a fixed three-behavior registry engineered to exercise every rendering branch the theater must handle. Each behavior occupies a distinct point in the red/green/pending lifecycle, and the cycle log is seeded to match — A1 walks *through* the loop, A2 is stuck red, A3 never started.

| Behavior | Criterion | State | Cycle-log evidence | Receipt |
| --- | --- | --- | --- | --- |
| **A1** | FR-001 | green (through the loop) | honest **red** (assertion failure, with failing-assertion evidence) **+ green** (one generation step) | yes — covers subject **and** test |
| **A2** | FR-002 | red | **red only** (load error) | yes — covers subject only |
| **A3** | FR-003 | pending | nothing | no |

```mermaid
stateDiagram-v2
    [*] --> Pending: A3
    Pending --> Red: A2 (load error)
    Red --> Green: A1 (assertion failure -> generation)
    Green --> [*]
```

The A1 red entry is deliberately an *assertion failure* (exit 1, `FailureClass.assertionFailure`) carrying `redEvidence: 'email and password fields render'`, while its green entry records `exitCode: 0`, a single `GenerationStep` (`zfa tdd gen A1 --feature 004-login-ui`), `suiteBaselineFailures: 1`, and `suiteGuardFailures: 0`. A2's lone red is a *load error* (`FailureClass.loadError`) with no failing-assertion evidence — which is precisely why the screen's `?` verdict overlay must honestly report the absence of evidence rather than invent one. A3 has no entries at all, so it renders `pending`.

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L94-L133), [theater_fixture.dart](test/src/theater/theater_fixture.dart#L168-L238)

## Seeding Through the Real Writers (Byte-Exactness)

Two mechanisms guarantee the fixture never drifts from production format. First, the cycle log is written by instantiating the real `CycleLog(featureDir)` and calling `append` with real `CycleLogEntry` objects — the schema-1 tamper-evident chain lines (including the `hash:` link) are therefore emitted by the same code path the CLI uses, not reconstructed by hand. Second, receipts are built as real `GenerationReceipt` objects whose `files` carry `sha256` digests computed via `crypto.sha256` over the *actual* on-disk subject bytes, then serialized with the real `toJson` and named with the `ReceiptStore.save` portable-name shape (colons stripped from the UTC stamp, non-portable command characters underscored).

| Mechanism | Real type used | Guarantee |
| --- | --- | --- |
| Cycle log | `CycleLog.append` + `CycleLogEntry` | schema-1 chain lines & `hash:` links are byte-exact |
| Receipts | `GenerationReceipt.toJson` + `GenerationReceiptFile` | `proof.v1` shape & SHA-256 digests over real bytes |
| Portable filenames | `ReceiptStore.save` naming rule | `<stamp>-<cmd>-<target>.json`, colons stripped |
| Generator version | `version` from `package:zuraffa/src/version.dart` | receipts stamped with the real package version |

Sources: [theater_fixture.dart](test/src/theater/theater_fixture.dart#L24-L31), [theater_fixture.dart](test/src/theater/theater_fixture.dart#L172-L175), [theater_fixture.dart](test/src/theater/theater_fixture.dart#L245-L303)

## Consuming the Fixture

Two suites consume the fixture, and each exercises a different surface of the same on-disk project. The **command suite** drives the real `TheaterCommand` in-process through a `CliRunner` with a zone-intercepted `print`, capturing stdout and the dispatched exit code; because the `dart test` harness pipes stdout (non-TTY), it verifies the honest non-TTY refusal contract, the machine summary line, feature-id validation, and — crucially — the **read-only guarantee** by hashing the whole tree (including `.zfa/` and `specs/`) with `TreeSnapshot.capture` before and after. The **screen suite** loads the real snapshot via `TheaterData.load(feature, projectRoot)` and pumps `TheaterScreen` through nocterm's `NoctermTester`, asserting the three panes, click-to-receipt, click-to-diff, the `?` verdict overlay, and keyboard navigation.

```mermaid
graph LR
    subgraph Command Suite
        C1["TheaterFixture.create()"] --> C2["drive(fx) -> CliRunner.runCapturing"]
        C2 --> C3["assert non-TTY summary + exit 1"]
        C1 --> C4["TreeSnapshot.capture before/after"]
        C4 --> C5["assert byte-identical (read-only)"]
    end
    subgraph Screen Suite
        S1["TheaterFixture.create()"] --> S2["TheaterData.load()"]
        S2 --> S3["NoctermTester.pumpComponent(TheaterScreen)"]
        S3 --> S4["assert panes / receipts / diff / verdict"]
    end
```

The command suite's `withCycleLog: false` and `withRegistry: false` variants are what let it assert the *honest degradation* paths — a missing cycle log yields `cycles=0` with every behavior pending, while a missing (or empty) registry exits 1 naming the artifact and the remediation command. The screen suite reuses `withCycleLog: false` to verify the honest empty pane and the `test: -` / `at: -` dash placeholders for a hand-written cycle row missing fields.

Sources: [theater_command_test.dart](test/src/theater/theater_command_test.dart#L39-L151), [theater_command_test.dart](test/src/theater/theater_command_test.dart#L153-L237), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L21-L71), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L277-L342)

## Lifecycle and Cleanup Discipline

Every consumer follows the same lifecycle contract: create the fixture, register `addTearDown(() => fx.root.delete(recursive: true))` immediately, then drive and assert. This guarantees the temp project is reclaimed even when an assertion fails, keeping the suite hermetic and free of orphaned `zfa_theater_fixture_*` directories. Notably, the fixture is **fully self-contained** — unlike general test helpers such as [`project_root.dart`](test/helpers/project_root.dart) (which resolves the *zuraffa_tui* repo root for tests that read the real package), `TheaterFixture` builds its own isolated temp root and never depends on the ambient working directory, which is what makes it safe to run under parallel `dart test` isolation.

Sources: [theater_command_test.dart](test/src/theater/theater_command_test.dart#L78-L81), [theater_screen_test.dart](test/src/theater/theater_screen_test.dart#L28-L30), [project_root.dart](test/helpers/project_root.dart#L1-L46)

## Where to Go Next

Having understood the fixture substrate, continue to the pages that describe what it feeds: [Theater Command and the Machine Contract](20-theater-command-and-the-machine-contract) for the CLI's non-TTY refusal and summary-line grammar, and [Three-Pane Theater Screen Layout](21-three-pane-theater-screen-layout) for the rendering the screen suite asserts. For the broader quality strategy that frames these fixtures, see [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests) and [Local CI and Publishing Workflow](24-local-ci-and-publishing-workflow).