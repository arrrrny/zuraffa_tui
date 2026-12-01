Every Zuraffa TUI — regardless of which app built it — draws from a single, fixed set of visual tokens. This page documents that vocabulary: the four token classes that compose it, the canonical default palette, the immutability guarantees that make it safe to share, and the single integration point through which it reaches every screen. The vocabulary is the mechanism behind the cross-app consistency requirement (SC-003): two independently built TUIs must look and feel the same because they draw from the same well.

Sources: [theme.dart](lib/src/theme/theme.dart#L1-L8)

## The Four Token Classes
The vocabulary is not a flat list of colors. It is a composition of four `@immutable` value types, each addressing a distinct visual concern. `TuiColor` is the atomic unit — a foreground/background pair with optional emphasis flags — and the other three classes are semantic groupings of `TuiColor` instances. This separation is deliberate: a screen asks for "the high emphasis color" or "the success status color," never for a raw ANSI code, so the entire palette can be re-skinned without touching a single line of screen code.

```mermaid
classDiagram
    class ZuraffaTuiTheme {
        +TuiColor primary
        +TuiColor secondary
        +TuiColor accent
        +TuiColor background
        +TuiEmphasis emphasis
        +TuiSpacing spacing
        +TuiStatusColors status
    }
    class TuiColor {
        +String fg
        +String bg
        +bool bold
        +bool italic
    }
    class TuiEmphasis {
        +TuiColor high
        +TuiColor medium
        +TuiColor low
        +TuiColor muted
    }
    class TuiSpacing {
        +int xxs
        +int xs
        +int sm
        +int md
        +int lg
        +int xl
    }
    class TuiStatusColors {
        +TuiColor success
        +TuiColor warning
        +TuiColor error
        +TuiColor info
    }
    ZuraffaTuiTheme *-- TuiColor
    ZuraffaTuiTheme *-- TuiEmphasis
    ZuraffaTuiTheme *-- TuiSpacing
    ZuraffaTuiTheme *-- TuiStatusColors
    TuiEmphasis *-- TuiColor
    TuiStatusColors *-- TuiColor
```

The diagram above shows the containment hierarchy: `ZuraffaTuiTheme` is the root aggregate, and every leaf is either a `TuiColor` or a group of them (except `TuiSpacing`, which holds raw integers because spacing is measured in character cells, not colors).

Sources: [theme.dart](lib/src/theme/theme.dart#L12-L147)

### TuiColor — the atomic token
`TuiColor` carries four fields: `fg` and `bg` as hex strings (e.g. `#1f6feb`), plus `bold` and `italic` emphasis flags. It implements value equality and a stable `hashCode`, which means two `TuiColor` instances with identical fields are interchangeable — a property the conformance suite relies on. The class is annotated `@immutable` and its constructor is `const`, so a `TuiColor` can be created at compile time and safely shared across threads and isolates.

Sources: [theme.dart](lib/src/theme/theme.dart#L12-L50)

### TuiEmphasis — four levels of text weight
`TuiEmphasis` groups four `TuiColor` instances into a descending hierarchy: `high` for primary headings and active focus, `medium` for secondary headings and labels, `low` for body text, and `muted` for hints and footnotes. The semantics are positional, not aesthetic — a widget that needs "the body text color" asks for `emphasis.low` and automatically inherits whatever the active theme defines, rather than hard-coding a gray.

Sources: [theme.dart](lib/src/theme/theme.dart#L52-L85)

### TuiSpacing — a six-step scale
`TuiSpacing` is the one non-color token group. It defines six integer steps — `xxs` (0), `xs` (1), `sm` (2), `md` (4), `lg` (8), `xl` (16) — measured in terminal character cells. The scale is geometric rather than linear, which keeps padding proportional as the terminal grows. The test suite asserts the ordering invariant `sm < lg`, ensuring the scale stays monotonic even if an app supplies a custom theme.

Sources: [theme.dart](lib/src/theme/theme.dart#L87-L119)

### TuiStatusColors — semantic status channels
`TuiStatusColors` maps four semantic outcomes — `success`, `warning`, `error`, `info` — to `TuiColor` instances. The theme test enforces that all four are distinct by value, encoding the rule that status colors are *semantic, not aesthetic*: a red that happens to equal the error color cannot double as the success color, because downstream widgets branch on the channel, not the hex.

Sources: [theme.dart](lib/src/theme/theme.dart#L121-L147)

## The Aggregate: ZuraffaTuiTheme
`ZuraffaTuiTheme` is the public surface of the vocabulary. Its constructor requires all seven fields — `primary`, `secondary`, `accent`, `background`, `emphasis`, `spacing`, `status` — so there is no such thing as a partially specified theme. The four brand/background colors sit at the top level; the three grouped concerns hang off `emphasis`, `spacing`, and `status`. The class is `@immutable`, `const`-constructible, and implements value equality across all seven fields, which is what allows the conformance test to compare two independently constructed default themes with `equals`.

Sources: [theme.dart](lib/src/theme/theme.dart#L149-L169)

| Field | Type | Role |
|---|---|---|
| `primary` | `TuiColor` | Brand primary color |
| `secondary` | `TuiColor` | Brand secondary color |
| `accent` | `TuiColor` | Selections, focus rings |
| `background` | `TuiColor` | Default background |
| `emphasis` | `TuiEmphasis` | Four text-weight levels |
| `spacing` | `TuiSpacing` | Six-step spacing scale |
| `status` | `TuiStatusColors` | Success / warning / error / info |

Sources: [theme.dart](lib/src/theme/theme.dart#L171-L190)

## The Canonical Default Palette
`ZuraffaTuiTheme.defaultTheme()` is a `factory` returning a `const` instance, so every call yields an equal-by-value theme with no allocation of mutable state. The palette follows GitHub's dark theme so Zuraffa TUIs feel familiar to terminal users. The table below records the exact default values; these are the colors two conforming TUIs will share.

| Token | Foreground | Background | Flags |
|---|---|---|---|
| `primary` | `#58a6ff` | `#0d1117` | bold |
| `secondary` | `#79c0ff` | `#0d1117` | — |
| `accent` | `#1f6feb` | `#0d1117` | bold |
| `background` | `#c9d1d9` | `#0d1117` | — |
| `emphasis.high` | `#f0f6fc` | `#0d1117` | bold |
| `emphasis.medium` | `#c9d1d9` | `#0d1117` | — |
| `emphasis.low` | `#8b949e` | `#0d1117` | — |
| `emphasis.muted` | `#484f58` | `#0d1117` | italic |
| `status.success` | `#3fb950` | `#0d1117` | bold |
| `status.warning` | `#d29922` | `#0d1117` | bold |
| `status.error` | `#f85149` | `#0d1117` | bold |
| `status.info` | `#58a6ff` | `#0d1117` | — |

The spacing scale is fixed at `xxs: 0, xs: 1, sm: 2, md: 4, lg: 8, xl: 16`. Apps may construct a custom `ZuraffaTuiTheme` for branding, but the *token set* is fixed — you can change what `#58a6ff` means, not remove the `primary` slot.

Sources: [theme.dart](lib/src/theme/theme.dart#L192-L215)

## Immutability and Value Equality
All five classes in the vocabulary are `@immutable` and implement `operator ==` plus `hashCode`. `TuiColor` and `ZuraffaTuiTheme` additionally check `runtimeType` in their equality, so a subclass cannot masquerade as a base instance. The theme test verifies three properties: two `defaultTheme()` calls are equal, their hash codes match, and a theme with a different `primary` is not equal. These guarantees are not decorative — the SC-003 conformance suite compares themes by value across independently constructed TUIs, and that comparison only works because equality is structural.

Sources: [theme.dart](lib/src/theme/theme.dart#L34-L49), [theme_test.dart](test/src/theme/theme_test.dart#L43-L62)

## Integration: One Entry Point, One Default
The vocabulary reaches screens through a single optional parameter on `ZuraffaTui.run`. When the caller omits `theme`, the runtime resolves `ZuraffaTuiTheme.defaultTheme()`; when supplied, the caller's instance is used verbatim. The resolved theme is stored on the internal root component and injected into the session scope above the caller's root screen, so every descendant `Screen` sees the same instance.

```mermaid
flowchart TD
    A[Caller invokes ZuraffaTui.run] --> B{theme supplied?}
    B -- no --> C[ZuraffaTuiTheme.defaultTheme]
    B -- yes --> D[Caller's ZuraffaTuiTheme]
    C --> E[_ZuraffaTuiRoot mounts session scope]
    D --> E
    E --> F[Every descendant Screen resolves the same theme]
```

Sources: [zuraffa_tui.dart](lib/src/runtime/zuraffa_tui.dart#L49-L75)

The theme is exported from the package barrel alongside the runtime, so an app that imports `package:zuraffa_tui/zuraffa_tui.dart` gets `ZuraffaTuiTheme` and all four token classes without a second import. The `Progress` widget is the first consumer to document the relationship explicitly: it wraps nocterm's `ProgressBar` so the theme's status semantic colors drive the bar color by progress level, meaning apps never pass raw colors.

Sources: [zuraffa_tui.dart](lib/zuraffa_tui.dart#L17-L26), [progress.dart](lib/src/widgets/progress.dart#L3-L7)

## How the Vocabulary Is Verified
Two test layers lock the vocabulary in place. The unit suite (`theme_test.dart`) checks completeness — every slot is present and non-empty, the spacing scale is ordered, the four status colors are distinct, and equality behaves structurally. The conformance suite (`conformance_test.dart`) goes further: it constructs two independent TUIs, asserts their themes are equal by value, and verifies that overriding key bindings does not perturb the theme. This is the executable form of SC-003 — the shared vocabulary is the invariant, and the tests are its proof.

Sources: [theme_test.dart](test/src/theme/theme_test.dart#L5-L63), [conformance_test.dart](test/src/conformance_test.dart#L36-L59)

## Where to Go Next
The theme vocabulary is the static half of the look-and-feel story; the dynamic half is how keystrokes map to actions and how app-level overrides layer on top of plugin defaults. Continue to [Key Actions and Override Precedence](15-key-actions-and-override-precedence) for the input side of the same override model. For the broader widget surface that consumes these tokens, see [Widget Library Overview](16-widget-library-overview) and [Zuraffa-Specific Widgets: Table, GridView, and Progress](17-zuraffa-specific-widgets-table-gridview-and-progress). To see how the theme is injected at boot, pair this page with [Runtime Boot and Application Lifecycle](7-runtime-boot-and-application-lifecycle).