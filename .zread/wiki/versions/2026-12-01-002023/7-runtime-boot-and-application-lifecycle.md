This page explains how a Zuraffa application moves from process entry to a running terminal UI, and then through orderly shutdown. It focuses on the boot sequence, lifecycle invariants, dependency construction, and the boundary between framework runtime behavior and application root behavior.

## Architectural Hypothesis
The boot architecture is a **thin process adapter over a stateful runtime coordinator**. The executable does not construct widgets or manage state directly; it delegates to `ZuraffaRuntime`, which owns dependency resolution, root creation, binding initialization, and terminal resource cleanup. The lifecycle can be modeled as a one-way state machine with three terminal phases: `unmounted`, `running`, and `stopped`.

```mermaid
flowchart TD
    A[bin/zuraffa_tui.dart main] --> B[ZuraffaRuntime]
    B --> C[construct ZuraffaDependencies]
    C --> D[resolve ZuraffaApp root]
    D --> E[create AppRuntimeBinding]
    E --> F[bind root]
    F --> G[Terminal.initialize]
    G --> H[ZuraffaTheaterApp.runApp]
    H --> I[run root with ZuraffaAppScope]
    I --> J[await done]
    J --> K[stop]
    K --> L[dispose binding]
    L --> M[Terminal.dispose]
```

Sources: [zuraffa_tui.dart](bin/zuraffa_tui.dart#L1-L3), [runtime.dart](lib/src/runtime/runtime.dart#L1-L10), [app_lifecycle.dart](lib/src/runtime/app_lifecycle.dart#L1-L103)

## Process Entrypoint and Runtime Ownership
The process entrypoint is intentionally minimal: `main` creates a `ZuraffaRuntime` and awaits `run`. This means runtime boot is not triggered implicitly by widget construction; it begins only when the executable invokes the runtime coordinator. The same runtime object owns both startup and teardown, which makes the process boundary and the application lifecycle boundary effectively aligned.

The runtime constructor accepts an optional `ZuraffaDependencies` instance and otherwise creates one internally. This preserves a simple default path for applications while allowing tests or advanced composition roots to inject a custom dependency graph before boot. The runtime also stores an optional `ZuraffaApp` root, so root resolution can be deferred until mount.

Sources: [zuraffa_tui.dart](bin/zuraffa_tui.dart#L1-L3), [runtime.dart](lib/src/runtime/runtime.dart#L12-L28)

## Lifecycle State Model
`ZuraffaRuntime` uses `_LifecycleState` to enforce a **single-shot lifecycle**. The valid transition path is `unmounted → running → stopped`; calls to `run` after `running` or `stopped` throw `AppLifecycleException`, and `stop` before mount is a no-op. The private `_mounted` flag is separate from the public state and is used to make binding disposal and terminal cleanup idempotent.

| State | Meaning | Allowed transition |
|---|---|---|
| `unmounted` | Runtime constructed, not yet mounted | `run` to `running` |
| `running` | Root bound and terminal active | `stop` to `stopped` |
| `stopped` | Terminal resources released | none |

Sources: [app_lifecycle.dart](lib/src/runtime/app_lifecycle.dart#L1-L16), [app_lifecycle.dart](lib/src/runtime/app_lifecycle.dart#L30-L34), [app_lifecycle.dart](lib/src/runtime/app_lifecycle.dart#L91-L103)

## Mount Sequence
Mounting is the phase where the runtime turns configuration into an active application graph. The sequence is deterministic: resolve the root from dependency injection if one was not supplied, create `AppRuntimeBinding`, bind the root, initialize the terminal, and hand the bound app to `ZuraffaTheaterApp.runApp`. The `done` future returned by `runApp` becomes the lifecycle’s completion signal.

This ordering matters because the root must be bound before terminal initialization, and the terminal must be initialized before the app can run. The runtime does not catch failures in this sequence; any mount error propagates to the caller and leaves state transition handling to the outer `run` method.

Sources: [runtime.dart](lib/src/runtime/runtime.dart#L37-L48), [runtime.dart](lib/src/runtime/runtime.dart#L50-L75)

## Dependency Graph Construction
The default dependency graph is assembled in layers. `ZuraffaDependencies` first registers core services, then theme, bindings, and finally widgets. Core registration includes the key action registry, focus manager, and theme controller; binding registration adds the runtime binding and the three higher-level binding implementations; widget registration covers the built-in widget set.

| Layer | Representative registrations |
|---|---|
| Core | `ZuraffaKeyActionRegistry`, `FocusManager`, `ZuraffaThemeController` |
| Theme | `ZuraffaTheme`, `ZuraffaThemeColors`, `ZuraffaThemeMetrics` |
| Bindings | `AppRuntimeBinding`, `StreamBinding`, `RepositoryBinding`, `UseCaseBinding` |
| Widgets | `ZuraffaTable`, `ZuraffaGrid`, `ZuraffaProgressBar`, `ZuraffaButton` |

Sources: [dependencies.dart](lib/src/di/dependencies.dart#L7-L72), [dependencies.dart](lib/src/di/dependencies.dart#L74-L112), [dependencies.dart](lib/src/di/dependencies.dart#L114-L137)

## Root Resolution and Application Scope
If no root is injected, the runtime resolves `ZuraffaApp` through `GetIt`. Once the root exists, `bind` stores it and initializes all bindings currently registered in the dependency container. The run phase then wraps the root in `ZuraffaAppScope`, which publishes the `AppRuntimeBinding` and `ZuraffaDependencies` through inherited widgets. This makes runtime services available to the widget subtree without requiring global access from every widget.

Sources: [runtime.dart](lib/src/runtime/runtime.dart#L50-L56), [app_runtime_binding.dart](lib/src/runtime/app_runtime_binding.dart#L5-L13), [app_scope.dart](lib/src/runtime/app_scope.dart#L5-L20)

## Shutdown and Resource Invariants
Shutdown is explicit and ordered. `stop` checks `_mounted`, disposes the binding, resets `_mounted`, and disposes the terminal exactly once. Because `_mounted` is cleared before terminal disposal, repeated stop calls are safe. The binding’s `dispose` method is also idempotent and only disposes the runtime binding when it is the active instance, which prevents accidental teardown of a newer binding generation.

Sources: [runtime.dart](lib/src/runtime/runtime.dart#L77-L89), [app_runtime_binding.dart](lib/src/runtime/app_runtime_binding.dart#L15-L24)

## Operational Summary
The lifecycle is best understood as a **guarded boot pipeline with deterministic teardown**. Applications should treat `run` as the single entry into the runtime, rely on dependency injection for root and service composition, and treat `stop` as the terminal cleanup boundary. For the next step in the architecture track, continue with [Insulating Apps from nocterm API Drift](8-insulating-apps-from-nocterm-api-drift) to see how the runtime’s terminal-facing edges are isolated from upstream API changes.