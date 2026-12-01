A `Binding` is the seam between a domain source — a repository, a `StreamUseCase`, or a one-shot `UseCase` — and the screen that must render it. This page documents the **model** that seam is built on: the sealed `BindingState<T>` family that a screen switches over exhaustively, and the abstract `Binding<T>` base class that owns exactly one piece of mutable state and propagates domain values into it without a developer-written listener, controller, or duplicate data store. The three concrete subclasses that plug real sources into this model are the subject of [Stream, Repository, and UseCase Binding Implementations](13-stream-repository-and-usecase-binding-implementations); here the focus is the state machine, the lifecycle contract, and the cancellation plumbing that every binding inherits.

Sources: [binding.dart](lib/src/binding/binding.dart#L1-L19), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L17)

## The Renderable State Model

The model's first principle is that **the UI never holds a parallel copy of the domain value**. A screen reads `binding.state.value` directly; there is no second field on the screen mirroring what the repository already knows. To make that safe, the state a binding exposes is not a loose bag of nullable fields but a **sealed family** of four named states, so a screen's `build` method can `switch` over them exhaustively with no `else` fallback. This is the SC-004 guarantee: the renderable state and the domain value are the same object, observed through a typed lens.

The four states form a small, deliberate lattice. `initial` is the cold start — no value, no failure, no in-flight refresh. `value` is a loaded success with the failure cleared. `inFlight` is a refresh in progress that **retains the previous value** so the screen never blanks to a spinner when it already has data. `failure` is a renderable error that **also retains the previous value**, which is the FR-007 rule that a failure must never destroy the last good render.

```mermaid
stateDiagram-v2
    [*] --> initial
    initial --> inFlight: refresh starts
    initial --> value: first success
    initial --> failure: first failure
    value --> inFlight: refresh starts
    value --> failure: failure (value retained)
    inFlight --> value: success
    inFlight --> failure: failure (value retained)
    failure --> inFlight: refresh starts
    failure --> value: success (failure cleared)
    value --> value: success
```

Each state is constructed through a named factory — `BindingState.initial()`, `BindingState.value(v)`, `BindingState.inFlight(previous)`, `BindingState.failure(f, previousValue: previous)` — and the class is `@immutable` with value equality over all four fields (`value`, `failure`, `isInitial`, `isInFlight`). That equality matters: a screen that rebuilds on `setState` can compare old and new states cheaply, and `toString` renders a human-readable tag for each variant, which is what makes a failure state legible in a log without a debugger.

Sources: [binding.dart](lib/src/binding/binding.dart#L31-L114)

| State | `value` | `failure` | `isInitial` | `isInFlight` | Screen meaning |
|---|---|---|---|---|---|
| `initial()` | `null` | `null` | `true` | `false` | Nothing loaded yet — show a cold-start placeholder |
| `value(v)` | `v` | `null` | `false` | `false` | Loaded — render `v` |
| `inFlight(prev)` | `prev` (nullable) | `null` | `false` | `true` | Refreshing — keep rendering `prev`, optionally a subtle indicator |
| `failure(f, prev)` | `prev` (nullable) | `f` | `false` | `false` | Render `prev` if present, plus the failure surface |

## The Binding Base Class

`Binding<T>` is abstract and holds **no data store of its own**. Its single mutable field is `_state`, initialized to `BindingState<T>.initial()`, exposed read-only through `state` and the convenience getter `value`. Everything a subclass does to change what the screen sees funnels through three `@protected` mutators, and each one keeps the "no parallel copy" invariant intact:

- `emitValue(v)` sets `BindingState.value(v)` and calls the `onValue` hook.
- `emitFailure(f)` sets `BindingState.failure(f, previousValue: _state.value)` — the previous value is threaded in automatically — and calls `onFailure`.
- `markInFlight()` sets `BindingState.inFlight(_state.value)` so a refresh never discards the last good value.

The `onValue` and `onFailure` methods are the **only** integration points a subclass needs. Their default bodies are no-ops; a concrete binding either overrides them or accepts callbacks through its constructor. This is what lets a screen wire a binding to `setState(() {})` in one line — the binding owns the state transition, the screen owns the re-render, and neither duplicates the other's data.

```mermaid
classDiagram
    class Binding~T~ {
        <<abstract>>
        -BindingState~T~ _state
        +BindingState~T~ state
        +T? value
        +CancelToken cancelToken
        +Future~void~ mount()
        +void dispose()
        #void emitValue(T)
        #void emitFailure(AppFailure)
        #void markInFlight()
        +void onValue(T)
        +void onFailure(AppFailure)
    }
    class BindingState~T~ {
        <<sealed>>
        +T? value
        +AppFailure? failure
        +bool isInitial
        +bool isInFlight
        +bool hasValue
        +bool hasFailure
    }
    Binding~T~ --> BindingState~T~ : exposes
```

Sources: [binding.dart](lib/src/binding/binding.dart#L116-L206)

## Lifecycle and Cancellation

A binding has a two-phase lifecycle that mirrors the screen that owns it. `mount()` is called once when the screen mounts and returns a `Future` that completes when the subscription is fully established; `dispose()` is called once when the screen unmounts and is `@mustCallSuper` so subclasses cannot forget to tear down their subscription. `dispose()` cancels the binding's own `CancelToken` with the reason `'Binding.dispose'`, which is the signal every in-flight `UseCase.call` is expected to observe.

Cancellation is **hierarchical**. The `Binding` constructor accepts an optional `parentCancelToken` and immediately calls `_cancelToken.linkTo(parent)`. Because `CancelToken.linkTo` registers the child in the parent's `_children` list and cancels the child synchronously if the parent is already cancelled, a single `parentToken.cancel('user quit')` at the session root cascades into every binding beneath it. This is the FR-009 edge case "in-flight input with CancelToken" resolved at the data layer: the screen does not have to enumerate its bindings to shut them down.

| Concern | Mechanism | Guarantee |
|---|---|---|
| Establish subscription | `mount()` returns a `Future` | Completes when the source is attached |
| Tear down | `dispose()` cancels `_cancelToken` | In-flight `UseCase.call` observes cancellation |
| Parent shutdown | `linkTo(parentCancelToken)` | Parent cancel cascades to child |
| Already-cancelled parent | `linkTo` cancels child immediately | No subscription starts against a dead session |
| Repeated disposal | `dispose()` is idempotent | Safe to call from multiple unmount paths |

Sources: [binding.dart](lib/src/binding/binding.dart#L124-L181), [cancel_token.dart](</Users/arrrrny/.pub-cache/hosted/pub.dev/zuraffa-7.6.1/lib/src/core/cancel_token.dart#L42-L99>)

## How a Value Becomes a Render

The end-to-end path is short enough to hold in one picture. A domain source emits a `Result<T, AppFailure>`; the concrete binding folds it — `result.fold(emitValue, emitFailure)` — into the base class mutator; the mutator updates `_state` and fires the `onValue`/`onFailure` hook; the hook calls `setState`; the screen's `build` switches over `binding.state` and renders the matching variant. The `Result.fold` contract is what makes the two-way routing uniform: success and failure are two arms of the same call, never separate code paths that could drift.

```mermaid
flowchart LR
    A[Domain source] --> B[Result T, AppFailure]
    B --> C{fold}
    C -->|success| D[emitValue]
    C -->|failure| E[emitFailure]
    D --> F[BindingState.value]
    E --> G[BindingState.failure]
    F --> H[onValue hook]
    G --> I[onFailure hook]
    H --> J[setState]
    I --> J
    J --> K[build switches over state]
```

The test suite pins each link in this chain. It verifies that a successful stream propagates every value with no developer listener and no TUI-local store; that an injected error yields a renderable failure while the last successful value is retained and the cancel token stays active (the source is not auto-disposed); that `dispose()` both unsubscribes from the stream and cancels the token; and that a parent `CancelToken` cancellation propagates to the child. These are the executable form of the model described above.

Sources: [stream_usecase_binding_test.dart](test/src/binding/stream_usecase_binding_test.dart#L11-L151), [result.dart](</Users/arrrrny/.pub-cache/hosted/pub.dev/zuraffa-7.6.1/lib/src/core/result.dart#L44-L46>)

## Where to Go Next

The base model is source-agnostic; the three concrete bindings that instantiate it against real domain objects — `StreamUseCaseBinding`, `RepositoryBinding`, and `UseCaseResultBinding`, including the idempotent `start()` / `refresh()` distinction — are documented in [Stream, Repository, and UseCase Binding Implementations](13-stream-repository-and-usecase-binding-implementations). For how the use cases and repositories these bindings observe are resolved in the first place, see [Dependency Injection Resolution](11-dependency-injection-resolution); for the screen side that consumes `binding.state` inside `build`, see [Declarative and Stateful Screens](9-declarative-and-stateful-screens).