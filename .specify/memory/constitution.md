# Modular Flutter App Constitution

This is the **global** constitution. It binds every module of the product: Foundations, Core and `core_kit`, the Design System, the App Shell, and every micro app. Each module also has a **local** constitution, `CONSTITUTION.md` at its repository's root, with the rules that only that module needs. [Governance](#governance) says how the two fit together.

MUST and MUST NOT mark rules with no exception other than the ones recorded here, in a local constitution, or in a plan's Complexity Tracking table. SHOULD marks a default that a plan can depart from with a written reason.

## Core Principles

### I. One-Way Dependencies

Dependencies point toward the contracts, never back.

- A micro app's runtime dependencies MUST be Flutter and Foundations only. It MUST NOT import Core, `core_kit`, the Design System package, a state library, or another micro app.
- Only hosts depend on Core: the App Shell and each micro app's `example/`. A host that needs sign-in MUST depend on `core_kit` instead of Core, never on both.
- Core MUST NOT depend on the App Shell or on any micro app. Foundations MUST NOT depend on Core, a micro app, a vendor SDK, or a state-management adapter. The Design System MUST depend on the Flutter SDK alone.
- Every module MUST have an architecture test that fails when a runtime dependency or import breaks these rules.

```mermaid
flowchart TD
    shell["App Shell<br/>(host)"]
    example["Micro app example/<br/>(host)"]
    kit["core_kit<br/>Core + sign-in wiring"]
    core["Core<br/>implementations, bootstrap"]
    auth["Auth micro app"]
    apps["Home, Accounts, Transfers<br/>micro apps"]
    found["Foundations<br/>contracts"]
    ds["Design System"]
    libs["switchable_state<br/>equatable"]

    shell --> kit
    shell --> apps
    example -->|"needs sign-in"| kit
    example -->|"no sign-in"| core
    example --> apps
    kit --> core
    kit --> auth
    core --> found
    auth --> found
    apps --> found
    found -->|"re-exports unchanged"| ds
    found -->|"re-exports unchanged"| libs
```

*Arrows read "depends on at runtime". No arrow points up, and none joins two micro apps. The auth micro app's own example is the one host that wires sign-in into Core by hand, because `core_kit` depends on the auth micro app.*

**Rationale**: isolated features can be built, tested, and released on their own only while no dependency reaches sideways or back.

### II. Contracts in Foundations, Implementations in Core

- Foundations MUST hold contracts and never implement them. Core MUST hold the implementation of every contract it gives micro apps.
- Micro apps implement only what they offer: `MicroApp`, `DataEndpointProvider`, `WidgetEndpointProvider`, and `ApiCallInterceptor`. The App Shell implements the cross-cutting contracts over its vendors. Tests and examples MAY hold fakes in `test/` and `example/`.
- The capability set is fixed at 12. A new capability needs a specification that amends Foundations first. Core and micro apps MUST NOT add one on their own.
- `Injector.I` is the only global. Core initializes it, one bootstrap is live at a time, and a micro app reads its context and capabilities from it under its own id.
- Expected errors MUST be returned as values (`Err` with an `…Exception`). Only wiring mistakes are thrown, and they stop startup with a message that names every culprit.

```mermaid
flowchart LR
    contract["Foundations<br/>Analytics, ApiClient,<br/>AppNavigator, …"]
    impl["Core<br/>implements each contract"]
    vendor["App Shell<br/>implements 4 of them<br/>over Firebase"]
    injector["Injector.I<br/>one entry per micro app id"]
    app["Micro app<br/>uses the contract"]

    impl -. implements .-> contract
    vendor -. implements .-> contract
    vendor -->|"CoreConfiguration"| impl
    impl -->|"registers"| injector
    injector -->|"get, by its own id"| app
    app -->|"sees only"| contract
```

**Rationale**: a vendor, a router, or a storage plugin can be replaced in one place, with no change in any micro app.

### III. Micro Apps Meet Only Through Contracts

- A micro app reaches another one only through a versioned endpoint (`/<microAppId>/v<N>/<name>`) or a route path (`/<microAppId>/…`).
- Payloads, navigation bodies, and results MUST contain only primitive values, lists, and maps. A module's own types MUST NOT cross its boundary.
- Inter-module calls have exactly four statuses: 200, 400, 404, and 500. A consumer MUST handle each of them, including a provider that isn't in the build.
- The provider declares its required parameters, owns its data, and decides who may read it. Internal error details MUST NOT reach a consumer.
- An incompatible change MUST ship under a new version of the address, and the old one stays until its consumers have moved.
- Each storage key belongs to the one micro app that declares it.

```mermaid
sequenceDiagram
    participant T as Transfers (consumer)
    participant C as Core (dispatch)
    participant A as Accounts (provider)
    T->>C: request /accounts/v1/balances
    alt address not registered
        C-->>T: 404 endpoint_not_registered
    else required parameter missing or null
        C-->>T: 400 missing_required_parameters
    else provider is called
        C->>A: handle(parameters)
        alt success
            A-->>C: 200 with primitive data
            C-->>T: 200 with primitive data
        else refused or invalid value
            A-->>C: 400 with an error code
            C-->>T: 400 with an error code
        else item doesn't exist
            A-->>C: 404 with its own error code
            C-->>T: 404 with its own error code
        else provider throws
            A--xC: exception
            Note over C: reported to Accounts' crash reporting
            C-->>T: 500, no details
        end
    end
```

**Rationale**: teams can change what's behind an address freely, because nobody else can see it.

### IV. One Core for Every Host

- The App Shell and every example MUST start through the same `CoreBootstrap.run`. Their startup differs only in the micro app list, the host type, the host's own screens and values, its cross-cutting implementations, `.withAuth()`, and an example's stubs, stand-ins, and overrides.
- Core's defaults MUST need no vendor project, key, or configuration file, and MUST send nothing anywhere.
- Hosts MUST call their environment's real backend. Core offers no mocked responses. The auth micro app's demo data source is the one recorded exception, and it belongs to that micro app.
- The production environment MUST refuse stubs, stand-ins, and demo data sources before the first screen.
- Core MUST NOT contain user-facing texts. The host gives it the screens that need words.

```mermaid
flowchart LR
    subgraph shell["App Shell"]
        s1["every micro app"]
        s2["Firebase implementations"]
        s3["capabilities locked"]
    end
    subgraph example["Micro app example"]
        e1["one micro app"]
        e2["Core's defaults: log only"]
        e3["stubs, stand-ins,<br/>overrides allowed"]
    end
    boot["CoreBootstrap.run<br/>same router, API client, storage,<br/>session, and dispatch"]
    shell --> boot
    example --> boot
```

**Rationale**: an example is worth testing in only if it behaves like the product.

### V. Authentication Belongs to the Auth Micro App

- Only the auth micro app signs users in and out, holds tokens, renews them, and decides that a session has ended.
- Foundations and Core MUST NOT hold a token or an authentication rule. Foundations defines a read-only, identity-only `SessionContext`, and Core builds it from the stream of session states that the host connects.
- Every other micro app reads the session, and asks for sign-out through `/auth/v1/sign-out`. It MUST NOT sign in, change the session, or see a token.
- The access token reaches a backend call only through the auth micro app's `ApiCallInterceptor`, which the host lists last.
- `core_kit` MUST be the only shared package that connects the auth micro app to Core.

```mermaid
sequenceDiagram
    actor U as User
    participant Auth as Auth micro app
    participant Core as Core
    participant App as Any micro app
    participant API as Backend
    U->>Auth: signs in
    Auth->>Auth: stores tokens in its secure store
    Auth-->>Core: Authenticated(identity), no token
    Core-->>App: SessionContext changes
    App->>Core: apiClient.send(request)
    Core->>Auth: onRequest(call)
    Auth-->>Core: next, with the Authorization header
    Core->>API: request
    API-->>Core: 401
    Core->>Auth: onError(call)
    Auth->>Auth: renews once, shared by every waiting call
    Auth-->>Core: retry, at most once
    Core->>API: request with the new token
    API-->>App: result, through Core, without the token
```

**Rationale**: how users sign in can change completely without touching Core or any other micro app.

### VI. Privacy by Default

- Tokens, passwords, and personal data MUST NOT appear in logs, analytics, crash reports, traces, error messages, session states, or `toString`. A type that holds them MUST override `toString`.
- Credentials MUST be masked in every printed line, in every host. A production release build MUST print nothing.
- A user id sent anywhere MUST be opaque and stable, never an email address or a phone number.
- Secure values stay in the platform's secure storage. A reinstalled app MUST start signed out, with none of the earlier secure values, apart from an encrypted iOS backup restored onto the same device.
- Analytics and crash reporting MUST collect nothing until the user agrees. The App Shell owns that choice and applies it inside its implementations.
- Each output that could carry a secret MUST be covered by an automated test that passes known fake secrets through it.

**Rationale**: a leak in one module exposes every user of the product, so the safe behavior can't be optional.

### VII. Clean Architecture in Micro Apps

- A micro app MUST separate `domain/`, `data/`, and `presentation/` under `lib/src/`, with one composition root that implements `MicroApp`.
- The domain imports only itself, `exceptions/`, and Foundations. `domain/mappers/` is the one exception, and also imports `data/models/`. The presentation layer MUST NOT import `data/`.
- **Models** are plain classes that end in `Model`, with `fromJson` and `toJson` only. **Entities** extend `Equatable` and have `copyWith`. **Mappers** convert between them, and only the repository calls them.
- A source that talks to a backend is a `…RemoteDataSource`. The micro app owns it and registers it in `Injector.I` under its own id. The host never chooses it.
- An architecture test MUST check the layers.

```mermaid
flowchart TD
    subgraph presentation["presentation/"]
        ui["Screens, state,<br/>endpoint providers"]
    end
    subgraph domain["domain/"]
        useCase["Use cases"]
        repo["Repository<br/>contract"]
        mapper["…Mapper<br/>toEntity, fromEntity"]
        entity["Entity<br/>Equatable, copyWith"]
    end
    subgraph data["data/"]
        repoImpl["Repository<br/>implementation"]
        source["…RemoteDataSource"]
        model["…Model<br/>fromJson, toJson"]
    end
    ui -->|"calls"| useCase
    useCase -->|"calls"| repo
    repo -->|"returns"| entity
    repoImpl -. implements .-> repo
    repoImpl -->|"calls"| source
    source -->|"returns"| model
    repoImpl -->|"calls"| mapper
    mapper -->|"reads"| model
    mapper -->|"builds"| entity
```

**Rationale**: a backend or a JSON format can change without reaching a screen.

### VIII. One Design System and One State Contract

- Foundations re-exports the Design System, `switchable_state`, and `equatable` unchanged, each at one exact version. Nobody wraps, renames, or pins them again.
- Screens MUST be built from Design System components and tokens, and follow the nearest brand. Literal colors and spacing MUST NOT appear in a screen.
- State MUST go through the `switchable_state` contract. Only the host picks the adapter, and it gives it to Core alone.
- Screens MUST meet these accessibility rules, in light and dark mode: tap targets of at least 48 × 48, contrast of at least 4.5:1 for body text and 3:1 for large text and interface elements, a label on every control, and nothing cut off at 200% text size.
- A subwidget MUST be a widget class. Methods and getters that return a `Widget` are not allowed.
- Every text a micro app shows MUST come from its own translation files.

**Rationale**: the product looks and behaves like one app, and can be rebranded or moved to another state library in one place.

### IX. Tests First, Written as Specifications

- Tests MUST be written before the code they cover, and seen to fail.
- Every test MUST use Gherkin notation: a `// Feature:` header, `group('Given …')`, `test('When …, Then …')`, and `// Given`, `// When`, `// Then` sections.
- Every behavior and acceptance scenario of a specification MUST have at least one automated test. A check that needs a device MUST be listed, with who runs it.
- A micro app's tests that need a host MUST start the real Core, as a development dependency, with in-memory stores registered through `CoreConfiguration.overrides`. `test/support/` holds only what Core can't provide.
- A contract that has a conformance suite MUST be run against every implementation of it.
- A rule about structure SHOULD be an architecture test, so it can't erode unnoticed.

```mermaid
flowchart LR
    spec["Acceptance scenario<br/>Given / When / Then"] --> red["Test written<br/>and failing"]
    red --> green["Code makes<br/>it pass"]
    green --> refactor["Clean up,<br/>still passing"]
    refactor --> gates["Quality gates"]
    refactor -->|"next scenario"| spec
```

**Rationale**: the test suite then reads like the specification, and copies of the platform can't drift from the real one.

### X. Documented and Precisely Named APIs

- Every public declaration MUST have dartdoc in the house style, written in the same change. Public docs MUST NOT contain spec IDs.
- Error types are named `…Exception`, live in `lib/src/exceptions/`, one file each (a sealed base keeps its variants), and names say "exception", never "failure". Classifications say "type", never "kind".
- Names MUST be scoped to their feature and explicit (`queryParams`, not `query`), and MUST NOT borrow a misleading metaphor or a Flutter term with another meaning.
- Helpers are static methods of a class, and MUST NOT repeat what the SDK provides. Libraries aren't split with `part`.
- The result of an `await` goes into a local `final` before it is used. It isn't nested in a `switch`, a condition, an argument, or an `=>` body.

The container's `CLAUDE.md` holds the full templates and examples.

**Rationale**: micro app developers learn the platform from its API docs, and one vocabulary keeps the modules readable as one codebase.

### XI. Explicit Versions and Safe Evolution

- Every module follows semantic versioning and releases through git tags. Below 1.0.0, a breaking change bumps the minor version.
- Modules MUST depend on each other by release tag, never by branch. The exception is `core_kit`, which reaches the Core beside it by path. `pubspec_overrides.yaml` MUST NOT be committed.
- Each release MUST have a changelog entry that names the versions it builds on. A breaking change MUST have migration notes.
- Adopting a breaking release of a re-exported package, or of Foundations, makes the adopting release breaking too.
- A public element MUST be deprecated, naming its replacement, for at least one minor release before it is removed.
- The container MUST pin released commits only.

**Rationale**: with one repository per module, versions are the only thing that says which parts work together.

## Architecture Constraints

### Who owns what

| Module | Folder | Owns | Never contains |
|--------|--------|------|----------------|
| Foundations | `foundations/` | Contracts, value types, `ModularAppContainer`, the `Injector` access point | Implementations, feature models, vendor types |
| Core | `core/` | Every implementation, the bootstrap, the router | Vendor SDKs, tokens, user-facing texts, an example app |
| `core_kit` | `core/packages/core_kit/` | `.withAuth()`, the lifecycle watcher | Session rules |
| Design System | `design-system/` | Brands, tokens, components, the Widgetbook, the lint rules | Knowledge of any app that uses it |
| Auth micro app | `auth-microapp/` | Sign-in, tokens, the session's lifetime | Navigation after sign-in |
| App Shell | `appshell/` | The product's startup, vendors, consent, brand, shell screens | Business features |
| Home, Accounts, Transfers | `<name>-microapp/` | Their feature, its data, routes, and endpoints | Another feature's data |
| Container | this repository | Specifications, this constitution, the pinned versions | Application code |

### The 12 capabilities

Inter-module communication, API client, analytics, crash reporting, logging, feature flags, general storage, secure storage, navigation, session, device permissions, and app information.

### Platform

- Dart 3.13 and Flutter 3.47 or later, for iOS and Android.
- An Android host of Core compiles against API 37, which Core's permissions plugin needs.
- Packages set `publish_to: none`, and are consumed from git.
- Everything runs in one application process. No code or interface definition is downloaded at runtime.

## Development Workflow and Quality Gates

### From idea to release

Specifications live in the container's `specs/`, one numbered folder per feature, even when the code spans several repositories. The feature's branch has the same name in each repository it touches, and is merged by pull request.

```mermaid
flowchart LR
    specify["/speckit-specify"] --> clarify["/speckit-clarify"]
    clarify --> plan["/speckit-plan<br/>Constitution Check"]
    plan --> tasks["/speckit-tasks"]
    tasks --> analyze["/speckit-analyze"]
    analyze --> implement["/speckit-implement"]
    implement --> review["Gates and<br/>pull request"]
    review --> release["Tag and<br/>pin in container"]
    plan -. "violation without<br/>a justification" .-> specify
```

When a feature changes several modules, they are released in dependency order. Modules it doesn't change are skipped.

```mermaid
flowchart LR
    ds["1. Design System"] --> f["2. Foundations"]
    f --> c["3. Core"]
    c --> m["4. Micro apps,<br/>auth included"]
    m --> k["5. core_kit"]
    k --> h["6. App Shell"]
    h --> p["7. Container<br/>submodule pins"]
```

### Constitution Check

Each plan MUST check this constitution and the local constitution of **every module the feature touches**, before research and again after design. Each gate names its principle, such as `Global V` or `Core III`. A violation goes in the plan's Complexity Tracking table, with why it's needed and which simpler option was rejected. A violation with no justification blocks the plan.

### Quality gates

There is no CI, so the author runs these before opening a pull request, in the package and in its example, and reports the results.

| Gate | Passes when |
|------|-------------|
| Static analysis | `flutter analyze` reports 0 issues |
| API documentation | `dart doc --dry-run` reports 0 warnings and 0 errors |
| Tests | `flutter test` passes, architecture and privacy tests included |
| Changelog | The change has an entry, with migration notes when it's breaking |
| Local gates | Everything the module's own constitution adds |

## Governance

### Global and local constitutions

```mermaid
flowchart TD
    global["Global constitution<br/>.specify/memory/constitution.md"]
    subgraph local["Local constitutions: CONSTITUTION.md"]
        f["foundations"]
        c["core<br/>with core_kit"]
        d["design-system"]
        a["auth-microapp"]
        s["appshell"]
        m["home, accounts,<br/>transfers"]
    end
    specs["Specifications and plans"]
    guides["CLAUDE.md, README,<br/>checklists"]
    global -->|"binds"| local
    global --> specs
    local -->|"add and tighten"| specs
    specs --> guides
```

- A local constitution MAY add rules and tighten the global ones. It MUST NOT relax or contradict them. When the two disagree, the global one wins until it is amended.
- An exception to a global rule MUST be written in this document, or recorded in a plan's Complexity Tracking table.
- A local constitution states only what is specific to its module. It MUST NOT repeat a global rule.
- A new module MUST have a local constitution before its first plan.
- Local constitutions sit at `<module>/CONSTITUTION.md`, not under `<module>/.specify/`. The spec-kit scripts treat the nearest `.specify/` folder as the project root, so a second one would hide the container's specifications.
- The Design System's local constitution doesn't mention this one, because that package's documents name no app that uses it. This constitution still binds it.

| Module | Local constitution |
|--------|--------------------|
| Foundations | [foundations/CONSTITUTION.md](../../foundations/CONSTITUTION.md) |
| Core and `core_kit` | [core/CONSTITUTION.md](../../core/CONSTITUTION.md) |
| Design System | [design-system/CONSTITUTION.md](../../design-system/CONSTITUTION.md) |
| Auth micro app | [auth-microapp/CONSTITUTION.md](../../auth-microapp/CONSTITUTION.md) |
| App Shell | [appshell/CONSTITUTION.md](../../appshell/CONSTITUTION.md) |
| Home | [home-microapp/CONSTITUTION.md](../../home-microapp/CONSTITUTION.md) |
| Accounts | [accounts-microapp/CONSTITUTION.md](../../accounts-microapp/CONSTITUTION.md) |
| Transfers | [transfers-microapp/CONSTITUTION.md](../../transfers-microapp/CONSTITUTION.md) |

### Precedence

This constitution supersedes every other practice in the project, and a local constitution comes next. Among specifications, the newest decision wins, so an older requirement that a later one replaced no longer applies. `CLAUDE.md` files, READMEs, and checklists explain how to follow the rules, and MUST be corrected when they disagree with them.

### Amendments

1. Propose the change with `/speckit-constitution`, saying what changes and why.
2. List the modules it affects, and what each one has to change.
3. The project's maintainer approves it by merging its pull request: in the container for this document, and in the module's repository for a local one.
4. A major amendment of this document MUST include a review of every local constitution. A local constitution that names the global version it extends is updated in its module's next change.

### Versioning

Each constitution has its own semantic version:

- **MAJOR**: a principle is removed, or redefined so that compliant work stops being compliant.
- **MINOR**: a principle or section is added, or materially expanded.
- **PATCH**: wording or clarification, with no change in meaning.

### Compliance

- Every plan, task list, and pull request MUST comply. A reviewer rejects a violation that isn't justified.
- `/speckit-analyze` treats a conflict with a MUST as critical. The fix goes in the specification, plan, or tasks, not in a reinterpretation of the rule.
- Code that predates a rule is brought into line when it is next changed.

**Version**: 1.0.0 | **Ratified**: 2026-12-22 | **Last Amended**: 2026-12-22
