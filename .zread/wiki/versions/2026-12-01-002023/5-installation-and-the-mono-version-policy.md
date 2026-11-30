Setting up **zuraffa_tui** is a pure-Dart operation: there is no Flutter SDK requirement, no native build step, and no complex monorepo checkout needed to consume the package. This page explains the exact toolchain prerequisites, how dependencies are declared and resolved, and the **Mono-Version Policy** that keeps `zuraffa_tui` and the core `zuraffa` package locked to the same release version across the entire ecosystem.

Sources: [pubspec.yaml](pubspec.yaml#L1-L23), [PUBLISH.md](PUBLISH.md#L1-L9)

## Why a Dedicated Package and Version Policy Exist
Before installing `zuraffa_tui`, it helps to understand why it exists as a separate package from `zuraffa`. Originally, the terminal UI runtime lived inside the core `zuraffa` package, which forced every Zuraffa application—even headless CLI tools and backend services that never rendered a single terminal frame—to download `nocterm` and roughly twenty-five transitive dependencies (including an `equatable ^2` constraint that conflicted with apps using `equatable ^3`). Extracting the TUI runtime into `zuraffa_tui` (tracked as `zuraffa#393`) solved this dependency bloat: applications that never render a TUI do not depend on `zuraffa_tui`, while applications that do render a TUI add `zuraffa_tui` alongside `zuraffa`.

Sources: [README.md](README.md#L14-L23), [CHANGELOG.md](CHANGELOG.md#L31-L39)

Because `zuraffa_tui` is a companion runtime that directly depends on internal contracts from `zuraffa`, the Zuraffa ecosystem enforces a **Mono-Version Policy**: every package in the Zuraffa fleet shares a single unified version number (currently **`7.6.1`**). Rather than maintaining independent semantic version tracks for each package, the entire fleet is versioned and released in lockstep so that `zuraffa_tui: ^<version>` always resolves against the exact matching `zuraffa: ^<version>`.

Sources: [PUBLISH.md](PUBLISH.md#L3-L9), [pubspec.yaml](pubspec.yaml#L3-L3), [pubspec.yaml](pubspec.yaml#L23-L23)

## Prerequisites and Environment Requirements
Because `zuraffa_tui` targets a **pure Dart** environment (`sdk: ^3.11.0` rather than `flutter`), you only need the standalone Dart SDK and an interactive terminal emulator. Continuous integration verifies this contract across both Linux (`ubuntu-latest`) and macOS (`macos-latest`) using the stable Dart SDK channel.

| Requirement | Constraint / Version | Why It Is Required |
|---|---|---|
| **Dart SDK** | `^3.11.0` (stable channel) | Declared under `environment.sdk` in `pubspec.yaml`; pure Dart without `package:flutter` |
| **Operating System** | macOS or Linux | Verified in the CI test matrix (`ubuntu-latest`, `macos-latest`) |
| **Terminal (stdout)** | Interactive ANSI TTY | `ZuraffaTui.run` calls `TtyGuard.requireTty()` and refuses piped or redirected `stdout` |
| **Rendering Engine** | `nocterm: ^0.9.0` | Pulled transitively as a regular pure-Dart dependency of `zuraffa_tui` |
| **Core Package** | `zuraffa: ^7.6.1` | Pulled as a direct dependency to match the fleet mono-version |

Sources: [pubspec.yaml](pubspec.yaml#L13-L23), [.github/workflows/test.yml](.github/workflows/test.yml#L12-L29), [test/src/pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L32-L46)

## Dependency Resolution Architecture
When you add `zuraffa_tui` to your application and run `dart pub get`, Dart's package manager resolves `zuraffa_tui` and its direct dependencies. The diagram below illustrates how your application's `pubspec.yaml` connects to the package barrel (`package:zuraffa_tui/zuraffa_tui.dart`) and the underlying support libraries.

```mermaid
graph TD
    AppPubspec["App pubspec.yaml<br/>(zuraffa + zuraffa_tui)"] -->|"dart pub get"| PubCache["Dart Package Cache"]
    PubCache --> Barrel["package:zuraffa_tui/zuraffa_tui.dart<br/>(Single Barrel Export)"]
    PubCache --> Nocterm["nocterm: ^0.9.0<br/>(Pure-Dart Terminal Engine)"]
    PubCache --> Core["zuraffa: ^7.6.1<br/>(Core DI, UseCases, Result)"]
    PubCache --> Support["Support Packages<br/>args ^2.7.0, get_it ^9.2.1,<br/>meta ^1.19.0, path ^1.9.1"]
    Barrel --> AppCode["Your Application Code<br/>(Screens, Widgets, Bindings)"]
    Core --> Support
```

Every public type in `zuraffa_tui` is exported through a single barrel file, `lib/zuraffa_tui.dart`. This means your application code needs only one import statement—`import 'package:zuraffa_tui/zuraffa_tui.dart';`—to access the runtime entry point, screen abstractions, widget library, dependency injection resolver, key bindings, theme vocabulary, TTY guard, and theater command.

Sources: [lib/zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L27), [pubspec.yaml](pubspec.yaml#L16-L27)

## Step-by-Step Installation
Installing `zuraffa_tui` in a new or existing Dart CLI application takes three steps. Follow the sequence below to configure your manifest, fetch packages, and verify the installation.

```mermaid
flowchart TD
    A["Step 1: Check Dart SDK<br/>(dart --version >= 3.11.0)"] --> B["Step 2: Add Dependencies to pubspec.yaml<br/>(zuraffa: ^7.6.1, zuraffa_tui: ^7.6.1)"]
    B --> C["Step 3: Run dart pub get"]
    C --> D["Step 4: Import package:zuraffa_tui/zuraffa_tui.dart"]
    D --> E["Step 5: Verify with dart analyze & dart test"]
```

### Step 1: Verify Your Local Toolchain
Open a terminal and confirm that your active Dart SDK version is `3.11.0` or higher:

```sh
dart --version
```

If you are contributing to `zuraffa_tui` itself (rather than consuming it from `pub.dev`), clone the repository and resolve its workspace packages with `dart pub get`. Note that `pubspec.lock` and `.dart_tool/` are excluded via `.gitignore` so that library packages always resolve against their declared semantic version constraints.

Sources: [.gitignore](.gitignore#L1-L5), [README.md](README.md#L53-L61)

### Step 2: Declare Dependencies in `pubspec.yaml`
In your application's `pubspec.yaml`, declare both `zuraffa` and `zuraffa_tui` at the current mono-version (`^7.6.1`). While `zuraffa_tui` declares `zuraffa: ^7.6.1` transitively, explicitly listing `zuraffa` in your application's `pubspec.yaml` ensures your domain models and use cases can import core Zuraffa types at the exact same version.

```yaml
name: my_zuraffa_app
environment:
  sdk: ^3.11.0

dependencies:
  zuraffa: ^7.6.1
  zuraffa_tui: ^7.6.1
```

Sources: [README.md](README.md#L24-L30), [pubspec.yaml](pubspec.yaml#L13-L23)

### Step 3: Fetch Packages and Verify Static Analysis
Run `dart pub get` to download the packages, then run `dart analyze` to verify type resolution:

```sh
dart pub get
dart analyze
```

To run the exact same verification gate used by the project's CI pipeline (which runs `dart pub get`, `dart analyze --fatal-infos`, and `dart test`), execute `./scripts/local_ci.sh` from the repository root. In application code, always import the unified barrel file rather than internal `src/` paths or `package:nocterm` directly; this insulates your app from upstream `nocterm` API drift.

Sources: [.github/workflows/test.yml](.github/workflows/test.yml#L24-L29), [scripts/local_ci.sh](scripts/local_ci.sh#L1-L17), [lib/zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26)

## Inside the Package Manifest (`pubspec.yaml`)
Understanding the entries in `zuraffa_tui`'s `pubspec.yaml` helps beginners diagnose version conflicts and understand which packages are pulled into their application bundle. The table below summarizes every section of the manifest.

| Manifest Section | Entry | Version Constraint | Role in `zuraffa_tui` |
|---|---|---|---|
| `metadata` | `version` | `7.6.1` | Tracks the unified fleet mono-version |
| `environment` | `sdk` | `^3.11.0` | Pure-Dart SDK constraint (no Flutter) |
| `dependencies` | `zuraffa` | `^7.6.1` | Core contracts (`ZuraffaDIContainer`, use cases) |
| `dependencies` | `nocterm` | `^0.9.0` | Pure-Dart terminal rendering engine |
| `dependencies` | `args` | `^2.7.0` | Command-line parser for `bin/zuraffa_tui.dart` |
| `dependencies` | `get_it` | `^9.2.1` | Service locator backing `ZuraffaDIContainer` |
| `dependencies` | `meta` | `^1.19.0` | Dart runtime annotations (`@visibleForTesting`, etc.) |
| `dependencies` | `path` | `^1.9.1` | Cross-platform path manipulation |
| `dev_dependencies` | `lints` | `^6.0.0` | Shared static analysis lint rules |
| `dev_dependencies` | `test` | `^1.33.0` | Dart test runner and matchers |
| `dependency_overrides` | `xml` | `7.1.0` | Fleet-wide pin to prevent transitive XML version drift |
| `executables` | `zuraffa_tui` | — | Exposes `bin/zuraffa_tui.dart` via `dart run zuraffa_tui:zuraffa_tui` |

Sources: [pubspec.yaml](pubspec.yaml#L1-L33), [CHANGELOG.md](CHANGELOG.md#L13-L15), [bin/zuraffa_tui.dart](bin/zuraffa_tui.dart#L7-L20)

## The Mono-Version Policy in Practice
The Mono-Version Policy is a strict operational rule documented in `PUBLISH.md`: **every package in the Zuraffa fleet shares one version number**, and `zuraffa_tui` is always published **after** `zuraffa` so that the core version is already resolvable on `pub.dev`. When a fleet release is cut using `../zuraffa/scripts/update_fleet.sh <version>`, the contributor **must** update the install snippet in `README.md` to match the new release version in the same commit.

```mermaid
sequenceDiagram
    participant Dev as Maintainer
    participant Script as update_fleet.sh
    participant Repo as Repo Manifests & Docs
    participant Pub as pub.dev

    Dev->>Script: Run update_fleet.sh <version>
    Script->>Repo: Bump pubspec.yaml & CHANGELOG.md across fleet
    Dev->>Repo: Update README.md install version in same change
    Dev->>Pub: Publish zuraffa (core) first
    Pub-->>Dev: Core version resolvable on pub.dev
    Dev->>Pub: Publish zuraffa_tui via dart pub publish
```

Beginners consuming `zuraffa_tui` should be aware of one documentation nuance in the repository: `README.md` still shows `zuraffa_tui: ^7.3.8` (from when the package was initially extracted in release `7.3.0`) alongside `zuraffa: ^7.6.1`, whereas the actual current mono-version of `zuraffa_tui` in `pubspec.yaml` and `CHANGELOG.md` is **`7.6.1`**. Following the Mono-Version Policy strictly, always pin both `zuraffa` and `zuraffa_tui` to the same current fleet version (`^7.6.1`).

Sources: [PUBLISH.md](PUBLISH.md#L1-L9), [README.md](README.md#L24-L30), [pubspec.yaml](pubspec.yaml#L1-L23), [CHANGELOG.md](CHANGELOG.md#L1-L28)

### Fleet Mono-Version Release History
The changelog records how `zuraffa_tui` has tracked the fleet's unified version numbers since its initial extraction:

| Release Version | Date | Milestone Summary |
|---|---|---|
| `7.6.1` | 2026-11-20 | `pub.dev` score improvements across the fleet (added `example/README.md`, cleared analyzer infos) |
| `7.6.0` | 2026-11-19 | Fleet release: OTel base migration, `graphql_plus ^5.3.0` adoption, `zorphy ^2.5.1` |
| `7.5.0` | 2026-11-15 | Signal-backed view-state migration template, listener cleanup, dependency upgrades |
| `7.4.2` | 2026-11-13 | Mono-version fleet alignment to `7.4.2`; `xml` override `7.1.0` |
| `7.4.1` | 2026-11-11 | Fleet release `7.4.1`; whole fleet mono-aligned to `7.4.1` |
| `7.3.6` | 2026-11-02 | Mono-version fleet alignment to `7.3.6`; `xml` override `7.1.0` |
| `7.3.2` | 2026-10-31 | Mono-version fleet alignment to `7.3.2` |
| `7.3.0` | 2026-10-28 | Initial release extracted from `zuraffa` `7.3.0` (`zuraffa#393`) |

Sources: [CHANGELOG.md](CHANGELOG.md#L1-L40)

## Visual Project Structure After Installation
When you install `zuraffa_tui`, the package in your pub cache is organized by subsystem responsibility, while your consuming application only needs a minimal layout with `pubspec.yaml`, a `bin/` entry point, and `lib/` screen definitions.

```
my_zuraffa_app/
├── pubspec.yaml                    # declares zuraffa: ^7.6.1 and zuraffa_tui: ^7.6.1
├── bin/
│   └── main.dart                   # calls ZuraffaTui.run(...)
└── lib/
    └── screens/
        └── hello_screen.dart       # extends Screen from package:zuraffa_tui/zuraffa_tui.dart

[Pub Cache: zuraffa_tui-7.6.1/]
├── pubspec.yaml                    # sdk: ^3.11.0, nocterm: ^0.9.0, zuraffa: ^7.6.1
├── bin/
│   └── zuraffa_tui.dart            # CLI entry point for the `theater` command
├── lib/
│   ├── zuraffa_tui.dart            # public barrel file (single import for consumers)
│   └── src/
│       ├── runtime/                # ZuraffaTui.run() entry point
│       ├── core/                   # Screen and StatefulScreen base classes
│       ├── edge/                   # TtyGuard and TuiException hierarchy
│       ├── di/                     # TuiDiResolver and ZuraffaDIContainer re-export
│       ├── binding/                # Domain-to-state bindings
│       ├── input/                  # KeyBindings and KeyAction defaults
│       ├── theme/                  # ZuraffaTuiTheme vocabulary
│       ├── widgets/                # Table, GridView, Progress, Container, Scrollable
│       └── theater/                # TheaterCommand implementation
└── test/                           # conformance, pure-Dart init, and unit tests
```

Sources: [lib/zuraffa_tui.dart](lib/zuraffa_tui.dart#L1-L27), [pubspec.yaml](pubspec.yaml#L1-L33), [README.md](README.md#L24-L40)

## Troubleshooting Installation and Environment Issues
If your installation or first boot fails, check the table below against the runtime's built-in edge-case guards and `pub` resolution rules. At startup, `ZuraffaTui.run` enforces the TTY contract via `TtyGuard.requireTty()` before initializing `nocterm`, throwing a `TuiNonTtyException` with an actionable message if `stdout` is not an interactive terminal.

| Symptom / Error | Root Cause | Resolution |
|---|---|---|
| `TuiNonTtyException` on startup | `stdout` is piped or redirected (`my_app \| tee log.txt`), failing `stdout.supportsAnsiEscapes` or `stdout.hasTerminal` | Run your app directly in an interactive terminal emulator; redirect `stderr` only if logging is needed |
| `TuiEngineInitException` | `nocterm` cannot initialize raw terminal mode on the host OS | Verify you are on a supported POSIX/macOS/Linux terminal without conflicting terminal multiplexers |
| Pub version solving failure | Mismatched `zuraffa` and `zuraffa_tui` versions or conflicting `xml` / `equatable` constraints | Align both `zuraffa` and `zuraffa_tui` to the same mono-version (`^7.6.1`) and keep `xml: 7.1.0` override if required |
| `dart analyze --fatal-infos` failure | Info-level lint warning promoted to a hard error by the CI gate | Resolve the info-level diagnostic so `dart analyze --fatal-infos` exits cleanly |

Sources: [lib/src/edge/tty_guard.dart](lib/src/edge/tty_guard.dart#L54-L83), [test/src/pure_dart_init_test.dart](test/src/pure_dart_init_test.dart#L48-L72), [.github/workflows/test.yml](.github/workflows/test.yml#L24-L29)

## Where to Go Next
Now that your environment and mono-version dependencies are configured, follow this reading progression in the **Get Started** catalog:

1. **[Quick Start](2-quick-start)** — Review the end-to-end setup checklist and minimal boot example.
2. **[Rendering Your First Screen](3-rendering-your-first-screen)** — Build and test your first declarative `Screen`.
3. **[Adding State and Keyboard Input](4-adding-state-and-keyboard-input)** — Add interactivity with `StatefulScreen` and `onKey`.
4. **[Running the Theater Replay CLI](6-running-the-theater-replay-cli)** — Run the installed `zuraffa_tui` executable to replay TDD journals.

When you are ready to explore the **Deep Dive** track, go to **[Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle)** to see how `ZuraffaTui.run` initializes the engine, **[Insulating Apps from nocterm API Drift](8-insulating-apps-from-nocterm-api-drift)** to see why the barrel export shields your app from upstream changes, or **[Local CI and Publishing Workflow](24-local-ci-and-publishing-workflow)** for the complete release and fleet-bump procedure.