The base `Binding<T>` model documented in [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model) is deliberately source-agnostic: it defines the sealed `BindingState<T>` lattice, the `emitValue` / `emitFailure` / `markInFlight` mutators, and the hierarchical `CancelToken` lifecycle, but it never names a concrete domain object. This page documents the three subclasses that instantiate that model against real sources — `StreamUseCaseBinding`, `RepositoryBinding`, and `UseCaseResultBinding` — and the subtle `mount()` versus `start()` contract that separates a long-lived subscription from a one-shot refresh. The through-line is FR-007: a binding observes **one existing domain source** and propagates each result into the screen without a developer-written listener, a controller, or a duplicate data store, while SC-004 guarantees the screen reads `binding.state.value` rather than a parallel copy.

Sources: [binding.dart](lib/src/binding/binding.dart#L1-L19), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L17)

## The Three Concrete Bindings

The three subclasses map one-to-one onto the three shapes a domain source can take. `StreamUseCaseBinding<T, P>` observes a `StreamUseCase<T, P>` — a reactive source that emits a `Stream<Result<T, AppFailure>>` over time. `RepositoryBinding<T>` wraps any raw `Stream<T>` produced by a repository's `watch()` method or a notifier, taking a `source(CancelToken)` factory rather than a use case. `UseCaseResultBinding<T, P>` binds a one-shot `UseCase<T, P>` whose `call` returns a single `Future<Result<T, AppFailure>>`, re-invoked on demand. All three inherit the same `_state` field, the same three mutators, and the same `dispose()`-cancels-token contract; they differ only in *how* they attach to the source and *when* they finish.

```mermaid
classDiagram
    class Binding~T~ {
        <<abstract>>
        +Future~void~ mount()
        +void dispose()
        #void emitValue(T)
        #void emitFailure(AppFailure)
        #void markInFlight()
    }
    class StreamUseCaseBinding~T,P~ {
        +StreamUseCase~T,P~ useCase
        +P params
        +Future~void~ mount()
        +void start()
    }
    class RepositoryBinding~T~ {
        +Stream~T~ Function(CancelToken) source
        +Future~void~ mount()
    }
    class UseCaseResultBinding~T,P~ {
        +UseCase~T,P~ useCase
        +P params
        +Future~void~ mount()
        +void start()
        +Future~void~ refresh()
    }
    Binding~T~ <|-- StreamUseCaseBinding~T,P~
    Binding~T~ <|-- RepositoryBinding~T~
    Binding~T~ <|-- UseCaseResultBinding~T,P~
```

Sources: [binding.dart](lib/src/binding/binding.dart#L116-L206), [binding.dart](lib/src/binding/binding.dart#L208-L397)

| Dimension | `StreamUseCaseBinding<T, P>` | `RepositoryBinding<T>` | `UseCaseResultBinding<T, P>` |
|---|---|---|---|
| Domain source | `StreamUseCase<T, P>` | raw `Stream<T>` via `source(CancelToken)` | one-shot `UseCase<T, P>` |
| Source arity | many values over time | many values over time | exactly one value per call |
| Attach method | `mount()` (`await for`) or `start()` (`listen`) | `mount()` (`listen`) | `mount()` → `refresh()`, or `start()` |
| Re-fetch trigger | none (source pushes) | none (source pushes) | explicit `refresh()` / `start()` |
| Failure path | `Result.failure` folded via `emitFailure` | none in the binding (raw values assumed valid) | `Result.failure` folded via `emitFailure` |
| `start()` idempotence | n/a (each call re-subscribes) | n/a | guarded by `_started` |
| Disposal | cancels `_subscription`, cancels token | cancels `_subscription`, cancels token | cancels token (no subscription) |

Sources: [binding.dart](lib/src/binding/binding.dart#L223-L291), [binding.dart](lib/src/binding/binding.dart#L298-L334), [binding.dart](lib/src/binding/binding.dart#L342-L397)

## StreamUseCaseBinding: Observing a StreamUseCase

`StreamUseCaseBinding` is the reactive workhorse. Its `useCase.call(params, cancelToken: cancelToken)` returns a `Stream<Result<T, AppFailure>>` that the underlying `StreamUseCase` builds by wrapping each `execute` emission in `Result.success` and converting thrown `AppFailure`s (and unexpected errors, via `AppFailure.from`) into `Result.failure` — so the binding never sees a raw throw, only a foldable `Result`. The class exposes **two** attach paths because a stream is usually long-lived. `mount()` uses `await for` and therefore only completes when the stream itself ends; `start()` uses `listen` and returns immediately, keeping the subscription alive until `dispose()`. Both paths `fold` each result into `emitValue` / `emitFailure`, and both short-circuit when `cancelToken.isCancelled` so a cancelled binding stops propagating.

Sources: [binding.dart](lib/src/binding/binding.dart#L208-L259), [stream_usecase.dart](</Users/arrrrny/.pub-cache/hosted/pub.dev/zuraffa-7.6.1/lib/src/domain/stream_usecase.dart#L63-L180>)

The `start()` subscription is configured with `cancelOnError: false` and an `onError` handler that is intentionally a no-op. This is a deliberate FR-007 decision: stream errors are treated as **non-terminal**, so the source stays subscribed and the binding relies on the `StreamUseCase` base class to surface known errors as `Result.failure` values (which flow through `emitFailure`) rather than as stream-level error events. A screen therefore keeps rendering the last good value with a failure surface, and the stream is never torn down by a single bad emission.

Sources: [binding.dart](lib/src/binding/binding.dart#L261-L283), [stream_usecase.dart](</Users/arrrrny/.pub-cache/hosted/pub.dev/zuraffa-7.6.1/lib/src/domain/stream_usecase.dart#L137-L180>)

```dart
final binding = StreamUseCaseBinding<List<Product>, String>(
  useCase: di.get<WatchProductsUseCase>(),
  params: 'electronics',
  onValue: (products) => setState(() {}),
  onFailure: (failure) => setState(() {}),
);
binding.start();          // long-lived; stays subscribed until dispose()
// ...
binding.dispose();        // cancels _subscription and the binding's CancelToken
```

Sources: [binding.dart](lib/src/binding/binding.dart#L215-L222), [binding.dart](lib/src/binding/binding.dart#L285-L290)

## RepositoryBinding: Wrapping a Repository Stream

`RepositoryBinding` exists for the case where the domain source is a repository's `watch()` stream or a notifier rather than a `StreamUseCase`. Instead of a use case plus params, it takes a `source` factory — `Stream<T> Function(CancelToken)` — so the repository can observe the binding's cancellation token when it constructs the stream. `mount()` calls the factory and subscribes with `listen`, emitting each value through `emitValue` under the same `cancelToken.isCancelled` guard. The binding defines **no failure path of its own**: a raw `Stream<T>` carries only domain values, so any error modelling is the repository's responsibility (typically by wrapping its stream in a `StreamUseCase` if `Result`-typed failures are needed). Disposal cancels the subscription and then delegates to `super.dispose()` to cancel the token.

Sources: [binding.dart](lib/src/binding/binding.dart#L293-L334)

| Concern | `RepositoryBinding` behavior |
|---|---|
| Source construction | `source(cancelToken)` invoked once in `mount()` |
| Value propagation | `emitValue(value)` per emission |
| Failure propagation | none — raw stream values are assumed successful |
| Cancellation | `cancelOnError: false`; guard on `cancelToken.isCancelled` |
| Disposal | `_subscription?.cancel()` then `super.dispose()` |

Sources: [binding.dart](lib/src/binding/binding.dart#L298-L333), [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L247-L268)

## UseCaseResultBinding: One-Shot Refresh

`UseCaseResultBinding` inverts the model: it does not observe a stream at all. It invokes a one-shot `UseCase<T, P>` on demand and exposes the latest `Result`, which is exactly what a screen needs when it re-fetches after each dispatched action. `mount()` simply awaits `refresh()`. `refresh()` is the core: it first calls `markInFlight()` so the state transitions to `inFlight` while **retaining the previous value**, then awaits `useCase.call(params, cancelToken: cancelToken)`, re-checks cancellation, and finally folds the result with `result.fold(emitValue, emitFailure)`. The observable state path for the first load is therefore `initial → inFlight → value`, and a failed refresh leaves the last successful value in place with a renderable failure.

Sources: [binding.dart](lib/src/binding/binding.dart#L336-L396), [usecase.dart](</Users/arrrrny/.pub-cache/hosted/pub.dev/zuraffa-7.6.1/lib/src/domain/usecase.dart#L66-L200>)

The class also exposes a synchronous `start()` for generated screens that call it from `initState` where an `async` `mount()` is awkward. `start()` is **idempotent** — a `_started` flag makes any second call a no-op, so repeated `initState`/rebuild invocations cannot trigger concurrent refreshes — and it fires the initial `refresh()` through `unawaited` so a throwing `onValue`/`onFailure` callback surfaces as a normal async error rather than an unhandled `Future<void>`. This mirrors `StreamUseCaseBinding.start()`: both give callers a fire-and-forget entry point that does not block the synchronous lifecycle hook.

Sources: [binding.dart](lib/src/binding/binding.dart#L371-L384), [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L200-L245)

```dart
final binding = UseCaseResultBinding<int, String>(
  useCase: di.get<CountUseCase>(),
  params: 'p',
  onValue: (_) => setState(() {}),
);
binding.start();           // idempotent, fire-and-forget initial load
// later, after a dispatched action:
await binding.refresh();   // initial → inFlight → value | failure
```

Sources: [binding.dart](lib/src/binding/binding.dart#L380-L396)

## mount() versus start(): Two Entry Points

The dual entry points are the single most misunderstood aspect of the concrete bindings, so the decision is worth stating explicitly. `mount()` returns a `Future` that completes when the subscription is *fully established* — which for a stream means when the stream ends, not when the first value arrives. `start()` is synchronous and fire-and-forget, intended for lifecycle hooks that cannot `await`. `UseCaseResultBinding` reconciles the two by making `mount()` await a single `refresh()` (which does complete) while `start()` fires that same refresh unawaited.

```mermaid
flowchart TD
    A[Screen lifecycle hook] --> B{Can you await?}
    B -->|Yes, and source is one-shot| C[await mount]
    B -->|Yes, and source is a stream| D[await mount -- completes only when stream ends]
    B -->|No, synchronous initState| E{Which binding?}
    E -->|StreamUseCaseBinding| F[start -- listen, long-lived]
    E -->|UseCaseResultBinding| G[start -- idempotent, unawaited refresh]
    C --> H[subscription established / value loaded]
    D --> H
    F --> H
    G --> H
```

Sources: [binding.dart](lib/src/binding/binding.dart#L159-L164), [binding.dart](lib/src/binding/binding.dart#L250-L283), [binding.dart](lib/src/binding/binding.dart#L366-L384)

| Entry point | Returns | Completes when | Use when |
|---|---|---|---|
| `mount()` (stream) | `Future<void>` | the stream ends | you can `await` and the stream is finite |
| `start()` (stream) | `void` | immediately | synchronous hook; long-lived subscription |
| `mount()` (result) | `Future<void>` | the single refresh completes | you can `await` the one-shot load |
| `start()` (result) | `void` | immediately | synchronous hook; fires idempotent refresh |
| `refresh()` (result) | `Future<void>` | the refresh completes | explicit re-fetch after an action |

Sources: [binding.dart](lib/src/binding/binding.dart#L250-L259), [binding.dart](lib/src/binding/binding.dart#L265-L283), [binding.dart](lib/src/binding/binding.dart#L366-L396)

## Cancellation and Disposal

Every concrete binding threads its own `cancelToken` into the domain call — `useCase.call(params, cancelToken: cancelToken)` for the two use-case bindings, and the `source(cancelToken)` factory for `RepositoryBinding` — so a `dispose()` (or a parent-token cancellation) propagates into the source and cancels any in-flight work. `StreamUseCaseBinding.dispose()` and `RepositoryBinding.dispose()` additionally cancel their `_subscription` before calling `super.dispose()`; `UseCaseResultBinding` has no subscription to cancel and relies entirely on the token. Because the base constructor calls `_cancelToken.linkTo(parentCancelToken)`, a session-root cancellation cascades into every binding automatically, and an already-cancelled parent prevents any subscription from starting against a dead session (the full mechanism is covered in [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model)).

Sources: [binding.dart](lib/src/binding/binding.dart#L124-L181), [binding.dart](lib/src/binding/binding.dart#L285-L290), [binding.dart](lib/src/binding/binding.dart#L328-L333), [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L95-L150)

## Failure Semantics Across the Three

The three bindings share the base class's retain-on-failure guarantee but differ in where failures originate. The matrix below makes the divergence precise: only the two use-case bindings ever call `emitFailure`, and only `UseCaseResultBinding` marks itself in-flight before a failure can occur.

| Behavior | `StreamUseCaseBinding` | `RepositoryBinding` | `UseCaseResultBinding` |
|---|---|---|---|
| Emits `emitFailure` | yes, on `Result.failure` | no | yes, on `Result.failure` |
| Retains last value on failure | yes | n/a (no failure path) | yes |
| Stays subscribed after failure | yes (`cancelOnError: false`) | yes | n/a (one-shot) |
| Auto-cancels on failure | no | no | no |
| In-flight before result | no | no | yes (`markInFlight`) |

Sources: [binding.dart](lib/src/binding/binding.dart#L250-L283), [binding.dart](lib/src/binding/binding.dart#L320-L326), [binding.dart](lib/src/binding/binding.dart#L390-L396), [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L37-L93)

## Guarantees Pinned by Tests

The test suite pins each behavioral claim to a traceable case, which is the fastest way to see the contract in executable form. The `_FakeStreamUseCase` and `_FakeUseCase` helpers at the bottom of the file delegate to injected functions so both success and failure paths can be simulated uniformly — the result-binding fake even throws the `AppFailure` from `execute` so the base `UseCase.call` wraps it back into a `Failure`, exercising the real fold path.

Sources: [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L271-L301)

| Case | Binding | Guarantee |
|---|---|---|
| A11 / U26 | `StreamUseCaseBinding` | subscribes and propagates each value via `onValue`, no developer listener, no TUI-local store |
| A12 | `StreamUseCaseBinding` | failure exposes a renderable state, retains last value, does not auto-cancel |
| A13 / U25 | `StreamUseCaseBinding` | `dispose()` cancels the token and unsubscribes (`controller.hasListener == false`) |
| A18 | `StreamUseCaseBinding` | parent `CancelToken` cancellation cascades to the binding |
| A11 | `UseCaseResultBinding` | `refresh()` propagates result; `initial → inFlight → value` |
| A12 | `UseCaseResultBinding` | failure retains the last successful value |
| start() | `UseCaseResultBinding` | fire-and-forget initial refresh propagates; second `start()` is a no-op |
| U27 | `RepositoryBinding` | observes a repository stream and disposes cleanly |

Sources: [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L11-L151), [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L153-L268)

## Where to Go Next

With the three concrete bindings understood, the natural next step is to see how the resolved domain objects reach these bindings in the first place — that is the subject of [Dependency Injection Resolution](11-dependency-injection-resolution). To revisit the sealed state lattice and cancellation model these subclasses build on, return to [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model). From there, the look-and-feel layer takes over in [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary), where the rendered `build` output that these bindings ultimately drive is styled.