Dependency injection in `zuraffa_tui` is deliberately uneventful: the TUI package **does not own a container**, it borrows yours. Every dependency a screen, binding, or widget needs is resolved through the caller's existing `ZuraffaDIContainer` and the `GetIt` instance behind it, which the specification records as **FR-008**. This page documents that resolution surface end to end — the two-layer type structure, the delegation semantics that make overrides visible, the boot-time `di` parameter that injects the container, and the testing patterns that keep the whole arrangement honest. It stops where the renderable state model begins; for how resolved objects become screen state, continue to [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model).

Sources: [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L1-L20), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L8-L20)

## Architectural Hypothesis: One Container, Two Names

The resolution architecture is a **pure indirection layer over a caller-owned service locator**. The TUI never constructs a container, never registers into a global singleton of its own, and never caches a resolved instance; it only names the resolution surface so that application code has a single, stable call site. The file header states the constraint explicitly — the plugin "does NOT create a separate container" — and the class body confirms it structurally: one `final` field, a `const` constructor, and three one-line delegating methods.

```mermaid
flowchart TD
    A["Application main / composition root"] -->|"registerLazySingleton"| B["ZuraffaDIContainer"]
    B --> C["GetIt instance"]
    A -->|"di: myContainer"| D["ZuraffaTui.run"]
    D -->|"resolvedDi = di ?? ZuraffaDIContainer()"| E["_ZuraffaTuiRoot"]
    E --> F["Root Screen subtree"]
    F -->|"di.get&lt;UseCase&gt;()"| B
    G["TuiDiResolver(container)"] -->|"call / get / isRegistered"| B
    F -.->|"optional wrapper"| G
```

Read the diagram as a one-way ownership chain: registrations flow *up* into the caller's container at composition time, and lookups flow *down* from the widget subtree at build time. `TuiDiResolver` sits beside that chain rather than inside it — it is an optional naming convenience, not a required hop.

Sources: [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L1-L34), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75)

## The Two-Layer Surface: Re-export Plus Resolver

The DI surface is assembled from two mechanisms in a single 54-line file. The first is a **re-export**: `ZuraffaDIContainer` is exported from `package:zuraffa/src/core/module/di_container.dart` with a `show` clause, so TUI consumers need one import (`src/di/tui_di_resolver.dart`) instead of reaching into the core package's internals. The second is the `TuiDiResolver` class itself, a thin wrapper whose stated purpose is to let TUI code name one resolution surface and let tests substitute a fake container without touching `GetIt` directly.

| Member | Signature | Delegates to | Purpose |
|---|---|---|---|
| `container` | `final ZuraffaDIContainer` | — | The caller-supplied container backing every call |
| `TuiDiResolver` | `const TuiDiResolver(this.container)` | — | Const-constructible; never builds its own container |
| `call<T>()` | `T call<T extends Object>()` | `container.getIt<T>()` | Callable-style resolution (`resolver<T>()`) |
| `get<T>()` | `T get<T extends Object>()` | `container.getIt<T>()` | Idiomatic resolution (`resolver.get<T>()`) |
| `isRegistered<T>()` | `bool isRegistered<T extends Object>()` | `container.getIt.isRegistered<T>()` | Pre-flight check before resolving |
| `toString()` | `String toString()` | — | Diagnostics: `TuiDiResolver(container: ...)` |

Because `call` and `get` are literally the same expression, the choice between them is stylistic; both see exactly the registrations the caller made. The barrel file `lib/zuraffa_tui.dart` re-exports the whole DI file, which is why generated screens can resolve dependencies with a single `package:zuraffa_tui/zuraffa_tui.dart` import.

Sources: [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L16-L53), [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L27)

## Resolution Semantics: Delegation Without Shadowing

Three properties define the contract, and each is pinned by a unit test rather than by prose alone. **First, resolution is transparent**: `get<T>()` returns whatever the caller registered, because the call is forwarded verbatim to `container.getIt<T>()`. **Second, there is no shadow copy**: the test asserts `identical(resolver.container, di)` and `identical(resolver.container.getIt, getIt)`, which fails the moment anyone adds a private container field. **Third, nothing is cached**: after an `override: true` re-registration through the caller's container, the very same resolver returns the new value, proving the resolver holds no memoized instance.

| Property | Mechanism | Verification |
|---|---|---|
| Transparent resolution | `container.getIt<T>()` forwarding | `resolver.get<String>()` returns `'hello-from-di'` |
| No shadow container | Single `final` field, `const` ctor | `identical(resolver.container, di)` is `true` |
| No caching | No instance fields beyond `container` | Post-`override` lookup returns `'second'` |
| Registration probe | `GetIt.isRegistered<T>()` | `isRegistered<String>()` is `true` |

The practical consequence is that **lifetime and scope are decided entirely by the caller's registration choice** — singleton, lazy singleton, or scoped — and the TUI layer adds no semantics of its own. This is what makes the resolver safe to construct freely: `const TuiDiResolver(di)` is a value, not a resource.

Sources: [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L36-L49), [tui_di_resolver_test.dart](test/src/di/tui_di_resolver_test.dart#L20-L50)

## Boot-Time Injection Through `ZuraffaTui.run`

The container enters the application through one named parameter. `ZuraffaTui.run` accepts `Screen rootScreen, {ZuraffaDIContainer? di, ZuraffaTuiTheme? theme, KeyBindings? keys}` and applies a **null-coalescing default**: `di ?? ZuraffaDIContainer()`, documented as wrapping `GetIt.instance` by default. The resolved container is then stored on the internal `_ZuraffaTuiRoot` component alongside theme and key bindings, so the caller's graph travels with the widget tree instead of being fetched from a global at each call site.

| `di` argument | Effective container | Intended use |
|---|---|---|
| Caller's `ZuraffaDIContainer` | That exact instance (identity preserved) | Production composition root |
| `null` | Fresh `ZuraffaDIContainer()` over `GetIt.instance` | Samples and quick spikes |
| Test double container | The double, verbatim | Unit and widget tests |

That signature is not merely documented, it is **contract-tested in three places**: the runtime test asserts the exact function type of `ZuraffaTui.run`, the conformance suite repeats the assertion as a cross-app invariant, and the TTY-guard suite uses the same type check to prove that a minimal hand-composed screen requires no entity metadata. A future signature change that adds a required positional argument, or that hides `di`, breaks all three.

```mermaid
sequenceDiagram
    participant App as "main()"
    participant Tui as "ZuraffaTui.run"
    participant Root as "_ZuraffaTuiRoot"
    participant GetIt as "GetIt"
    participant Screen as "Root Screen"
    App->>GetIt: registerLazySingleton(repo)
    App->>Tui: run(rootScreen, di: myContainer)
    Tui->>Tui: resolvedDi = di ?? ZuraffaDIContainer()
    Tui->>Root: build(child, di: resolvedDi)
    Tui->>GetIt: nocterm.runApp(wrapped)
    Root->>Screen: build(context)
    Screen->>GetIt: di.get<ProductRepository>()
    GetIt-->>Screen: registered instance
```

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L9-L75), [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L78-L101), [zuraffa_tui_test.dart](test/src/runtime/zuraffa_tui_test.dart#L10-L32), [conformance_test.dart](test/src/conformance_test.dart#L112-L130), [tty_guard_test.dart](test/src/edge/tty_guard_test.dart#L128-L155)

## Resolving Dependencies in Application Code

The canonical pattern is **register once at the composition root, resolve at the point of use**. Registration happens before `run` on the caller's container; resolution happens inside `build`, or inside a binding constructor that a screen owns. The binding documentation uses exactly this shape — `di.get<WatchProductsUseCase>()` handed to a `StreamUseCaseBinding` — which is the intended seam between DI and data flow.

```dart
// Composition root: the caller owns registration.
final getIt = GetIt.asNewInstance();
final di = ZuraffaDIContainer(getIt: getIt);
await di.registerLazySingleton<ProductRepository>(
  () => InMemoryProductRepository(),
);

// Boot: inject the container, do not let the TUI invent one.
await ZuraffaTui.run(const ProductScreen(), di: di);

// Point of use: resolve through the container (or a TuiDiResolver wrapper).
final resolver = TuiDiResolver(di);
final repo = resolver.get<ProductRepository>();
final useCase = di.getIt<WatchProductsUseCase>();
```

Two habits keep this predictable. Prefer `GetIt.asNewInstance()` over the shared `GetIt.instance` in anything that runs more than once per process, because the default `ZuraffaDIContainer()` binds to the global instance and test isolation depends on not sharing it. And treat `isRegistered<T>()` as the guard for optional dependencies, since an unregistered type surfaces as a `GetIt` lookup failure rather than a Zuraffa-typed error.

Sources: [tui_di_resolver.dart](lib/src/di/tui_di_resolver.dart#L8-L13), [binding.dart](lib/src/binding/binding.dart#L207-L224), [tui_di_resolver_test.dart](test/src/di/tui_di_resolver_test.dart#L9-L18)

## Testing and Overriding Bindings

The test suite for this surface is small by design — 52 lines, three cases — and each case targets a distinct requirement identifier, which makes the DI contract auditable at a glance. The pattern throughout is *construct a fresh `GetIt`, wrap it, resolve, assert*, with no `setUp` teardown because nothing global is ever touched.

| Test case | Requirement | What it proves |
|---|---|---|
| `get<T>()` resolves via the caller-supplied container | A14 / U29 | `get`, `call`, and `isRegistered` all see caller registrations |
| Resolver does not create its own container | U30 | `identical` on both `container` and `container.getIt` |
| Tests may register or override through the same container | A14 | Post-`override` resolution returns the new value; no caching |

The override case is the load-bearing one for test ergonomics: because the resolver is stateless, a test can re-register a fake in the middle of a case and the next `get<T>()` observes it, without rebuilding the resolver or the widget tree. That is the practical payoff of the "pure indirection" design.

Sources: [tui_di_resolver_test.dart](test/src/di/tui_di_resolver_test.dart#L5-L52)

## Boundaries and Non-Goals

The DI layer resolves *objects*; it says nothing about *state*. `Binding` and its `BindingState` family live in `src/binding/binding.dart` and consume resolved use cases without holding a second copy of domain data — that model is documented in [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model) and the three concrete implementations in [Stream, Repository, and UseCase Binding Implementations](13-stream-repository-and-usecase-binding-implementations). Theme and key bindings are injected through the same `run` call but follow independent override rules, covered in [The Shared Theme Vocabulary](14-the-shared-theme-vocabulary) and [Key Actions and Override Precedence](15-key-actions-and-override-precedence).

One exactness note worth carrying into code review: the doc comment on `_ZuraffaTuiRoot` describes wrapping the child in an `InheritedTuiSession` so descendants can call `ZuraffaDIContainer.of(context)`, but the current `build` implementation only returns a `nocterm.Builder` around the child, and no `InheritedTuiSession` or `ZuraffaDIContainer.of` symbol exists in this repository. Until that scope wrapper lands, pass the container explicitly — via `ZuraffaTui.run(di: ...)` plus a `TuiDiResolver` you construct yourself — rather than relying on a context lookup.

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L78-L101), [binding.dart](lib/src/binding/binding.dart#L1-L19), [pubspec.yaml](pubspec.yaml#L16-L23)

## Where to Go Next

With resolution understood, follow the data path: [Bindings and the Renderable State Model](12-bindings-and-the-renderable-state-model) explains how a resolved use case becomes renderable state, and [Stream, Repository, and UseCase Binding Implementations](13-stream-repository-and-usecase-binding-implementations) covers the three concrete binding types. For the boot sequence that injects the container in the first place, see [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle); for the dependency and version policy that fixes `zuraffa: ^7.6.1` and `get_it: ^9.2.1`, see [Installation and the Mono-Version Policy](5-installation-and-the-mono-version-policy).