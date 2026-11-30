This page covers the two operational gates that stand between a change and a released `zuraffa_tui` version: the **local CI runner** (`scripts/local_ci.sh`), which reproduces this repository's GitHub Actions gate on the developer's own machine, and the **publish procedure** (`PUBLISH.md` plus the fleet mono-version policy), which governs how a version actually reaches pub.dev. Both exist for the same structural reason — the hosted gate is not a usable signal here, and the release is a fleet-wide event rather than a per-package one — so they are documented together as one delivery path. The scope is deliberately narrow: what to run, what the runner refuses to fake, how to read its verdict, and the exact ordering a publish must follow. Test *content* is out of scope and lives in [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests) and [Theater Test Fixtures](23-theater-test-fixtures).

## Why the Gate Runs Locally

GitHub Actions is billing-blocked on the private repositories in this fleet: every workflow run terminates in roughly three seconds with **zero steps executed**. A red check produced that way carries no information about the code, so the honest response is to run the identical step set on the local host and treat *that* result as the answer to "is CI green?". The script states this rationale in its own header before any code runs, and it states the design constraint that follows from it: the runner does not duplicate the workflow, it **parses `.github/workflows/*` at run time**, selects the workflow matching the simulated event, and executes its jobs and steps in order. Editing the workflow changes the local run with it, so there is no second copy of the gate to drift.

Sources: [local_ci.sh](scripts/local_ci.sh#L1-L12), [AGENTS.md](AGENTS.md#L153-L173)

The workflow being reproduced is small and explicit. It triggers on pushes to `master`/`main` and on every pull request, cancels superseded runs through a `concurrency` group, and runs a single `test` job across a two-entry operating-system matrix with `fail-fast: false`, so a Linux failure never masks a macOS one. Each matrix leg performs exactly three command steps after the two setup actions: dependency resolution, static analysis with infos promoted to failures, and the test suite.

| Job facet | Declared value | Local consequence |
|---|---|---|
| Triggers | `push` on `master`/`main`, `pull_request` | Default simulated event is `pull_request`; `--event push` selects the same file |
| Matrix | `os: [ubuntu-latest, macos-latest]` | Expanded as a cross product — two job runs, `test [matrix: os=…]` |
| `fail-fast` | `false` | All combinations execute; the runner already continues across combos |
| Setup steps | `actions/checkout@v4`, `dart-lang/setup-dart@v1` (`sdk: stable`) | Checkout is a no-op; setup-dart becomes a local `dart --version` assertion |
| Command steps | `dart pub get`, `dart analyze --fatal-infos`, `dart test` | Executed verbatim through `bash -e -o pipefail -c` |

Sources: [test.yml](.github/workflows/test.yml#L1-L30), [local_ci.sh](scripts/local_ci.sh#L1049-L1062), [local_ci.sh](scripts/local_ci.sh#L1374-L1379)

## The Shape of a Local Run

The runner is a Bash entry point that resolves the checkout root and then hands the entire body to an embedded Python program, so the repository needs no Python tooling installed beyond the interpreter itself. Root resolution is ordered and defensive: an explicit `LOCAL_CI_ROOT` wins, then `git rev-parse --show-toplevel`, then the presence of a sibling `.github/workflows` directory, and finally the script's own directory. That ordering matters because CI's workspace root is the checkout root, and every relative path in the workflow is interpreted against it.

Sources: [local_ci.sh](scripts/local_ci.sh#L58-L70)

The pipeline below is the whole execution model. Note the two decision points that produce a *non*-failure: the context probe, which skips a step that needs GitHub-only data, and the local-only classifier, which downgrades a failure whose every mentioned path is absent from a clean checkout.

```mermaid
flowchart TD
    A["local_ci.sh (bash)<br/>resolve ROOT"] --> B["embedded Python<br/>parse .github/workflows/*"]
    B --> C{"--list ?"}
    C -->|yes| C1["print workflows,<br/>triggers, jobs"] --> Z["exit 0/2"]
    C -->|no| D["pick_workflow(event)<br/>gate-name heuristics"]
    D --> E["expand strategy.matrix<br/>cross product + include/exclude"]
    E --> F["for each job combo:<br/>eval if:, skip windows/container"]
    F --> G["for each step"]
    G --> H{"uses: ?"}
    H -->|yes| H1["checkout → symlink stage<br/>cache/artifact → no-op<br/>setup-* → version assert"]
    H -->|no| I["expand ${{ … }}"]
    I --> J{"unresolved context?"}
    J -->|yes| J1["SKIP + reason"] --> SUM
    J -->|no| K["apt-get → presence probe<br/>clone-over-local → SKIP<br/>cargo cross-target → verdict"]
    K --> L{"--plan ?"}
    L -->|yes| L1["echo command only"] --> SUM
    L -->|no| M["run bash -e -o pipefail -c<br/>stream output, mask secrets"]
    M --> N{"exit 0 ?"}
    N -->|yes| N1["✓ ran"] --> SUM
    N -->|no| O{"--strict off and all<br/>paths CI-absent?"}
    O -->|yes| O1["⚠ LOCAL ONLY"] --> SUM
    O -->|no| P["✗ failed<br/>(or advisory if continue-on-error)"] --> SUM
    SUM["summary + exit 1 if any failure"]
```

Sources: [local_ci.sh](scripts/local_ci.sh#L349-L374), [local_ci.sh](scripts/local_ci.sh#L1028-L1047), [local_ci.sh](scripts/local_ci.sh#L1180-L1233), [local_ci.sh](scripts/local_ci.sh#L1666-L1671)

Workflow selection is heuristic but conservative. The runner collects every file in `.github/workflows`, keeps those whose `on:` triggers include the simulated event, then prefers names that look like a gate (`ci`, `test`, `check`, `build`, `lint`, `analyze`, `dart`, …) and *excludes* names that look like automation around a PR (`release`, `publish`, `label`, `bot`, `review`, `stale`, …). The exclusion is a safety property, not a convenience: running a publish or label workflow locally would call a bot or push a release, which is never what "is CI green?" means. Whenever the choice is not obvious, the runner prints a note naming the file it took and why.

Sources: [local_ci.sh](scripts/local_ci.sh#L1972-L2015), [local_ci.sh](scripts/local_ci.sh#L2122-L2126)

## The Command Surface

Every flag is parsed by hand in `main`, which keeps the interface identical to the documented usage block at the top of the file. There are no positional arguments; an unknown token is an error with exit code 2, and a missing value for a value-taking flag is reported the same way.

| Invocation | Effect |
|---|---|
| `./scripts/local_ci.sh` | Run every job of the selected workflow, in order; stop at first failure |
| `--plan` / `--dry-run` | Print every step and its expanded command; execute nothing |
| `--list` | List workflows with their triggers and job ids, then exit |
| `--job <id>` | Restrict the run to one job id; an unknown id is fatal |
| `--event <name>` | Simulate a different trigger (default `pull_request`) |
| `--workflow <path>` | Force a specific workflow file, bypassing the heuristic |
| `--keep-going` | Do not stop at the first failure; report all of them |
| `--strict` | Count CI-absent (gitignored/untracked) failures as real |
| `-v` / `--verbose` | Echo each expanded command before running it |
| `--allow-outside-clone` | Permit steps that would clone over an existing sibling checkout |
| `-h` / `--help` | Print the embedded documentation |

Sources: [local_ci.sh](scripts/local_ci.sh#L14-L24), [local_ci.sh](scripts/local_ci.sh#L2032-L2066)

Two environment variables extend the surface where the workflow needs credentials. Because a locally blanked secret can turn an infrastructure step red for reasons that have nothing to do with the repository, an operator who *has* the value can supply it for real: `LOCAL_CI_SECRET_<NAME>=…` sets one secret directly, and `LOCAL_CI_SECRETS="<NAME>,…"` reads each listed name from the ambient environment. A listed name with no ambient value is treated as a misconfiguration — it is named at startup and left blanked rather than guessed. Matching is exact first and case-insensitive second, mirroring GitHub's own case-insensitive secret lookup, and the accounting records the name the operator supplied.

Sources: [local_ci.sh](scripts/local_ci.sh#L376-L412), [local_ci.sh](scripts/local_ci.sh#L415-L426)

## What the Runner Refuses to Fake

The runner's credibility rests on a single discipline: when it cannot reproduce something, it **says so and skips**, rather than substituting a plausible-looking value. The startup banner prints the platform mismatch unconditionally, and each category of unreproducible input has an explicit handler with a printed reason.

| Category | Local behaviour | Why it is not silently passed |
|---|---|---|
| Linux-only steps | `apt-get install` becomes a presence probe against `APT_EQUIVALENTS` | The step set is identical; the platform is not |
| `${{ secrets.* }}`, `inputs`, `vars`, `steps`, `needs`, `github.event.*` | Step **skipped** with the unresolved names listed | A guessed value would produce a meaningless verdict |
| `uses:` actions | Toolchain setups become version assertions; checkout/cache/artifact noted as no-ops; anything else skipped by name | Actions cannot execute outside the GitHub runner |
| Windows-runner jobs | Job skipped outright | Not reproducible on a POSIX host |
| `container:` jobs | Run on the host toolchain, with a note | The declared image is not available locally |
| Cargo cross targets | A rustup toolchain carrying *every* target is used via the proxy; otherwise skipped with the `rustup target add` remedy; no rust at all is a **failure** | A missing target is a host fact; a missing toolchain is a repo-blocking error |
| Untracked/gitignored paths | A failure naming only such paths is reported **local-only** | CI checks out the committed tree, so that failure cannot happen there |
| `continue-on-error: true` | Advisory, at step or job level, exactly as in CI | Softening is part of the workflow's declared semantics |

Sources: [local_ci.sh](scripts/local_ci.sh#L26-L56), [local_ci.sh](scripts/local_ci.sh#L1577-L1603), [local_ci.sh](scripts/local_ci.sh#L1607-L1635), [AGENTS.md](AGENTS.md#L175-L211)

The local-only classifier is the most subtle of these, and it is built to avoid both false alarms and false absences. Only lines that *announce* a failure (matched by a `FAIL_HINT` pattern) and the few lines immediately after them are asked which file they concern; scanning every path in the output would count harmless lint infos in tracked files and thereby mask a genuine local-only failure. A fixed noise list (`build`, `.dart_tool`, `node_modules`, `__pycache__`, `.packages`, `.git`, plus editor and database droppings) is excluded from the absent-path set, because a failure naming one of those is a real failure. In this repository the classifier has a concrete subject: `pubspec.lock` is gitignored yet present locally, so it is exactly the kind of path CI's clean checkout does not carry.

Sources: [local_ci.sh](scripts/local_ci.sh#L1717-L1760), [local_ci.sh](scripts/local_ci.sh#L1744-L1752), [.gitignore](.gitignore#L1-L4)

Secrets receive GitHub-grade handling in the other direction. Supplied values are replaced with `***` on every echoed and captured line, so a step that prints its environment — or a tool that logs its credential — writes no token into the transcript. The summary reports which secret *names* resolved for real and which were blanked; values are never printed anywhere in the run.

Sources: [local_ci.sh](scripts/local_ci.sh#L1690-L1714), [local_ci.sh](scripts/local_ci.sh#L1680-L1687)

## Reading the Verdict

The run ends with a one-line tally followed by itemised lists, and the process exit status is the machine-readable form of the same information: `0` only when every executed step passed, `1` otherwise, `2` for usage errors. Because skips and advisories do not affect the exit code, a green local run means "nothing failed", not "everything ran" — the skipped list is part of the result and should be read.

| Summary bucket | Meaning | Affects exit code |
|---|---|---|
| `ran` | Steps executed successfully | No (they passed) |
| `checked` / `targets` | Toolchain versions asserted, rust targets verified | No |
| `skipped` | Steps or jobs not reproducible locally, with reasons | No |
| `advisory` | `continue-on-error` failures and version mismatches | No |
| `local-only` | Failures confined to paths CI's checkout lacks | No, unless `--strict` |
| `failed` | Real failures | **Yes** |

Sources: [local_ci.sh](scripts/local_ci.sh#L1666-L1679), [local_ci.sh](scripts/local_ci.sh#L2154-L2158), [local_ci.sh](scripts/local_ci.sh#L2069-L2071)

Toolchain steps are checked rather than executed, and a version mismatch is advisory for a stated reason: the local `dart` differing from the workflow's pin means results *may* differ, which is a caveat on the run rather than a defect in the repository. A missing tool, by contrast, is a hard failure, because that step would fail in CI too. When the workflow pins `sdk: stable` — as this one does — the assertion is satisfied by any local stable Dart and reported as such.

Sources: [local_ci.sh](scripts/local_ci.sh#L1555-L1573), [test.yml](.github/workflows/test.yml#L21-L23)

The failure modes below are the ones an intermediate developer actually meets, with the remedy the runner itself prints or implies.

| Symptom | Diagnosis | Action |
|---|---|---|
| `no .github/workflows in this repo` | No gate declared | Nothing to reproduce; treat as a repository problem |
| `no workflow … runs on <event>` | Event/trigger mismatch | Pick another `--event`, or pass `--workflow <path>` |
| Step `SKIP … needs GitHub context: …` | Expression unresolvable locally | Supply a real secret, or accept the skip |
| `⚠ local dart is X, workflow pins Y` | Host/CI toolchain drift | Install the pinned SDK; the run is still valid |
| `⚠ … LOCAL ONLY: every path … under <dir>` | Failure confined to untracked paths | Clean the path, or re-run with `--strict` to confirm |
| `SKIP … would clone over an existing local checkout` | Bootstrap step targets a sibling repo | Leave it skipped, or `--allow-outside-clone` deliberately |
| `✗ <tool> is NOT installed` | Missing host toolchain | Install it; CI would fail this step too |
| Exit 2 with `unknown argument` | Typo in the flag | Re-read the flag table above |

Sources: [local_ci.sh](scripts/local_ci.sh#L2074-L2082), [local_ci.sh](scripts/local_ci.sh#L2113-L2115), [local_ci.sh](scripts/local_ci.sh#L1230-L1233), [local_ci.sh](scripts/local_ci.sh#L1267-L1274)

## Publishing: the Mono-Version Contract

Publishing is where this repository stops being independent. `PUBLISH.md` records four facts: the package manager is pub.dev, the package is `zuraffa_tui`, it is published **after** `zuraffa` because it depends on `zuraffa: ^<version>`, and the mechanism is `dart pub publish` from this directory once the matching core version is resolvable. The dependency direction is visible in the manifest itself, where `zuraffa: ^7.6.1` sits alongside `nocterm: ^0.9.0` and the SDK constraint `^3.11.0`.

Sources: [PUBLISH.md](PUBLISH.md#L1-L7), [pubspec.yaml](pubspec.yaml#L13-L23)

The **mono-version policy** overrides per-package versioning: every package in the zuraffa fleet shares one version number, the whole fleet is bumped with `../zuraffa/scripts/update_fleet.sh <version>`, and — critically — whenever a version changes, the install guide in this repository's `README.md` **must** be updated to that release version in the same change. The changelog shows the policy in force: entries at 7.3.6, 7.4.2 and 7.6.0 are described as fleet mono-version alignments rather than feature releases, while the package's own initial release at 7.3.0 is the extraction of the TUI runtime out of the core.

Sources: [PUBLISH.md](PUBLISH.md#L9-L10), [CHANGELOG.md](CHANGELOG.md#L1-L32)

```mermaid
flowchart TD
    A["Fleet decision:<br/>bump whole fleet"] --> B["../zuraffa/scripts/update_fleet.sh &lt;version&gt;"]
    B --> C["Align this pubspec:<br/>version + zuraffa constraint"]
    C --> D["Update README install guide<br/>to the same version<br/>(same change, mandatory)"]
    D --> E["rm -f pubspec.lock<br/>dart pub get"]
    E --> F["Set every caret constraint<br/>to what actually resolved"]
    F --> G["dart pub outdated"]
    G --> H{"Upgrades held back?"}
    H -->|yes| H1["Publish continues<br/>+ file GitHub chore issue"] --> I
    H -->|no| I["Local gate:<br/>./scripts/local_ci.sh"]
    I --> J{"Exit 0 ?"}
    J -->|no| J1["Fix; the gate is the signal"] --> I
    J -->|yes| K["Wait until core version<br/>is resolvable on pub.dev"]
    K --> L["dart pub publish"]
    L --> M["Fleet PR merges via<br/>the forklift pool only"]
```

Sources: [AGENTS.md](AGENTS.md#L239-L279), [AGENTS.md](AGENTS.md#L39-L81), [local_ci.sh](scripts/local_ci.sh#L2154-L2158)

The dependency-bump rule closes the loop between "published" and "actually consumed". The lockfile is what ships, so a `pubspec.yaml` declaring `^7.3.8` next to a resolved `7.4.2` only guarantees the next machine resolves something else — the release just cut is not the release anyone else gets. The prescribed remedy is to delete `pubspec.lock`, re-resolve, and then set every caret constraint to the version the resolver picked. Whatever `dart pub outdated` still reports as held back does **not** block the release; it obliges a GitHub chore issue naming the packages, the current and available versions, and whether a constraint or a transitive pin is holding them. Two corollaries are worth internalising: a `dart pub upgrade` that changes nothing is a signal that the *constraint* is the blocker, and a transitive hold is still chore material even though it is not this repository's constraint to widen.

Sources: [AGENTS.md](AGENTS.md#L239-L266), [AGENTS.md](AGENTS.md#L267-L278)

One verifiable instance of the drift this rule exists to prevent is worth flagging, because it is exactly the failure the mono-version policy names. The manifest declares `version: 7.6.1` and the changelog's newest entry is 7.6.1, while the README install block still pins `zuraffa_tui: ^7.3.8` next to `zuraffa: ^7.6.1`. Under the policy as written, those two lines are required to move together in the release change.

Sources: [pubspec.yaml](pubspec.yaml#L1-L3), [README.md](README.md#L24-L30), [CHANGELOG.md](CHANGELOG.md#L1-L3)

## The Pre-Publish Checklist

The two halves of this page compose into a single ordered gate. The left column is what the local runner proves about the *code*; the right column is what the fleet policy requires about the *version*. Neither substitutes for the other, and the ordering is not interchangeable: analysis and tests must be green before a publish, and the version alignment must be complete before the publish is meaningful.

| Order | Code gate (local CI) | Version gate (fleet policy) |
|---|---|---|
| 1 | `dart pub get` resolves | Fleet bump decided; `update_fleet.sh <version>` run |
| 2 | `dart analyze --fatal-infos` is clean | `pubspec.yaml` version and `zuraffa` constraint aligned |
| 3 | `dart test` passes | README install guide updated in the same change |
| 4 | `./scripts/local_ci.sh` exits 0 | Lockfile re-resolved; caret constraints match reality |
| 5 | Skipped list reviewed, not ignored | `dart pub outdated` reviewed; chore issue filed if needed |
| 6 | — | Core version resolvable on pub.dev, then `dart pub publish` |

Sources: [test.yml](.github/workflows/test.yml#L24-L29), [README.md](README.md#L53-L61), [PUBLISH.md](PUBLISH.md#L6-L10), [AGENTS.md](AGENTS.md#L248-L265)

Two fleet rules constrain *who* performs the final step and *where*. Pull requests are never merged by hand: the forklift pool mints `PR review` → `Apply review fixes` → `Merge PR` and that chain is the only sanctioned path, with the pool's board — not the PR page — as the source of truth for state. And work happens in a throwaway `/tmp` clone, never in `~/Developer`, so a stray checkout can never be mistaken for the primary one. A practical consequence for the local gate: because CI runs the *committed* tree while a working checkout also has untracked paths, the runner prints a note when the tree is dirty, and that note is the cue to commit before trusting a green run as a release verdict.

Sources: [AGENTS.md](AGENTS.md#L39-L81), [AGENTS.md](AGENTS.md#L135-L151), [local_ci.sh](scripts/local_ci.sh#L2151-L2153)

## Where to Go Next

The gate executes tests it does not define, so the natural next reads are the suites themselves: [Conformance and Pure-Dart Init Tests](22-conformance-and-pure-dart-init-tests) for the two contract files that `dart test` runs, and [Theater Test Fixtures](23-theater-test-fixtures) for the replay journals those suites consume. For the version arithmetic behind the publish step, [Installation and the Mono-Version Policy](5-installation-and-the-mono-version-policy) explains the constraint from the consumer's side, and [Running the Theater Replay CLI](6-running-the-theater-replay-cli) covers the one command in this repository that is a developer-facing tool rather than a test.