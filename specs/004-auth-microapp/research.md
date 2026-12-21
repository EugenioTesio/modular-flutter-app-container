# Phase 0 Research: Auth Micro App, Its Core Example, and `core_kit`

Every open question in the plan's Technical Context is resolved here. Each entry gives the decision, the reasoning, and the alternatives considered. It builds on spec 003's [R28](../003-core-module/research.md#r28-session-input-and-core_kit) and [session contract](../003-core-module/contracts/session.md), and on the Foundations `v0.5.0` and Core `v0.1.0` sources as tagged. Since 2026-12-16 the feature builds on Foundations `v0.6.0` and Core `v0.2.0`, which add only Equatable ([R21](#r21-entities-models-and-mappers-equatable-through-foundations)). Versions are as of 2026-12-14: Flutter 3.47.9 and Dart 3.13.7 on this machine.

## R1. Repositories, branches, and release order

- **Decision**:
  - One new public repository, for the auth micro app, under the same account as the other modules. `core_kit` lives in Core's existing repository:

    | Repository | Submodule path | Package | Contents |
    |------------|----------------|---------|----------|
    | `modular-flutter-app-auth-microapp` (new) | `auth-microapp` | `auth_microapp` | the package at the root, and its example app in `example/` |
    | `modular-flutter-app-core` (exists) | `core` | `core_kit` | a package in `packages/core_kit/`, beside Core's package at the root, with no example app |

  - The auth repository was created on 2026-12-15, after the user approved it. It starts with a `main` that holds only the development files (R19).
  - The feature's work goes on a `004-auth-microapp` branch in the auth repository, and later in Core's repository for `core_kit`, each merged by pull request, as spec 003 did in `core`.
  - Release order:
    1. Foundations `v0.6.0`, then Core `v0.2.0`, which only deliver Equatable ([R21](#r21-entities-models-and-mappers-equatable-through-foundations)), then Foundations `v0.7.0` and Core `v0.3.0`, which add and run the API call interceptor contract ([R22](#r22-the-api-call-interceptor-contract-in-foundations)), then Core `v0.4.0`, which registers the host's state adapter in `Injector.I` ([R23](#r23-the-hosts-state-adapter-in-injectori));
    2. `auth_microapp` `v0.1.0`, once its tests and its example pass;
    3. `core_kit-v0.1.0`, a tag on Core's `main` once `core_kit`'s pull request merges. Core's package doesn't change after `v0.4.0`, so `core_kit` gets no Core release of its own;
    4. the container, in one pull request on `004-auth-microapp`: the `foundations` pointer at `v0.7.0`, the `auth-microapp` submodule at its release commit, the `core` pointer moved to `core_kit-v0.1.0`, and the `CLAUDE.md` change (R20).
- **Rationale**:
  - The submodule path follows the existing `home-microapp`, `accounts-microapp`, and `transfers-microapp`.
  - `core_kit` is in Core's repository by the user's decision (2026-12-15): "core_kit is an internal core package project", then "inside core package, add a packages folder and a core_kit subfolder". It ships with the Core it wraps, which it reaches by path (R2), so one dependency gives a host a matching pair.
  - Spec 003 R28 kept `core_kit` out of Core so that Core never depends on a micro app. A separate package in the same repository keeps that: Core's `pubspec.yaml` gains nothing.
  - Tags with the `core_kit-` prefix let `core_kit` release without a Core release, and keep Core's `vX.Y.Z` tags meaning Core's package. The user confirmed this scheme on 2026-12-16: "Keep core_kit tags".
  - `core_kit` can't pin `auth_microapp` before its tag exists, and the container pins released commits only (FR-002, FR-004).
- **Alternatives considered**:
  - `core_kit` in its own repository, `modular-flutter-app-core-kit`, at the submodule path `core-kit`. This was the first plan. Rejected by the user (2026-12-15).
  - `core_kit`'s code inside Core's package, under Core's `lib/`. Rejected in spec 003 R28: Core would then depend on a micro app.
  - A Core release, such as `v0.2.0`, for each `core_kit` release. Rejected by the user (2026-12-16): Core's package doesn't change, and Core's version would then mean two things.
  - A pub workspace declared in Core's root `pubspec.yaml`. Rejected: it changes Core's `pubspec.yaml`, and Core and `core_kit` would share one lockfile (FR-066).
  - The auth micro app and `core_kit` in one repository. Rejected by the spec: the auth micro app is a module of its own that depends on Foundations alone.

## R2. Dependencies, and developing before the tags exist

- **Decision**:

  | Package | Runtime dependencies | Development dependencies |
  |---------|----------------------|--------------------------|
  | `auth_microapp` | `flutter` (SDK), `foundations` by git tag `v0.7.0` | `flutter_test`, `flutter_lints` ^6.0.0, `fake_async` ^1.3.3, `yaml` ^3.1.4, `core` by git tag `v0.4.0` (the host the tests start), `switchable_state_riverpod` ^0.2.0, `switchable_state_bloc` ^0.2.0 (the keeper and publisher tests also run on Cubit, R5) |
  | `auth_microapp` example | `auth_microapp` by path (`..`), `core` by git tag `v0.4.0`, `switchable_state_riverpod` ^0.2.0 | `flutter_test`, `flutter_lints` |
  | `core_kit` | `flutter` (SDK), `core` by path (`../..`), `auth_microapp` by git tag `v0.1.0` | `flutter_test`, `flutter_lints`, `fake_async`, `yaml`, `switchable_state_riverpod` |
  | a host that needs sign-in | `core_kit` by git, with `path: packages/core_kit` and a `core_kit-vX.Y.Z` ref, in place of `core` | |

  - `foundations` `v0.5.0` and `core` `v0.1.0` exist on GitHub (checked 2026-12-14). Core pins the same Foundations tag, so one copy resolves everywhere. On 2026-12-16 both move, to `v0.6.0` and `v0.2.0`, to deliver Equatable (R21), and on 2026-12-17 again, to `v0.7.0` and `v0.3.0`, for the API call interceptor contract (R22). On 2026-12-21 Core moves once more, to `v0.4.0`, to give micro apps the host's state adapter (R23). Until those tags exist, git-ignored `pubspec_overrides.yaml` files point Core to `../foundations`, and the auth micro app and its example to the Foundations and Core checkouts beside them.
  - `core_kit` reaches Core by path, `../..`, so it always builds against the Core of its own commit. A host that depends on `core_kit` by git gets that Core with it: pub resolves the path inside the same repository and ref (checked with `dart pub get` on 2026-12-15).
  - A host that also depends on `core` at its own tag fails to resolve, because pub sees two sources for `core` (checked on 2026-12-15). So a host depends on one or the other (FR-053).
  - Until `auth_microapp` `v0.1.0` exists, `core_kit` develops against a git-ignored `pubspec_overrides.yaml` that points `auth_microapp` to `../../../auth-microapp`, as Core did with Foundations (spec 003 R2). Core's `.gitignore` already ignores that file at any depth. The release removes nothing from `pubspec.yaml`; the override file is never committed.
  - An architecture test in each package reads its `pubspec.yaml` with `yaml` and fails on any other runtime dependency (FR-005, FR-052, SC-006). In the auth micro app it also fails when a file under `lib/` imports Core; its tests may.
  - Core is a development dependency of the auth micro app only. A package never resolves its dependencies' development dependencies, so `core_kit`, which depends on both, sees no cycle. When Core releases a new version, the auth micro app moves this pin with it.
- **Rationale**: the auth micro app is a micro app, so at runtime it may see Foundations only. Its tests run it on the Core it ships in (R18). `flutter_localizations` is not needed (R13), and neither are `intl` or `clock` (R7).
- **Alternatives considered**:
  - `package:clock` for testable time. Rejected: a third runtime dependency (R7).
  - `intl` and `flutter gen-l10n` for texts. Rejected: the generated code imports `intl` (R13).
  - Copying Foundations' test support into the auth micro app's tests: fakes of the 12 capabilities, a reference injector over `get_it`, and a reference inter-module registry. This was the first plan. Rejected in the tasks review (2026-12-15): it re-implements what Core already does, and a micro app tested on fakes never meets Core's scoped stores, declared keys, telemetry, router, or guard.

## R3. Clean-architecture layout, and the test that enforces it

- **Decision**: `lib/src/` holds four layers and two shared folders. The arrows are the only allowed imports.

  ```text
  presentation ──▶ domain ◀── data
        ▲                       ▲
        └──── auth_micro_app.dart (composition root) ────┘
  exceptions/ and l10n/ may be imported by any layer that needs them.
  ```

  | Folder | Holds | May import |
  |--------|-------|------------|
  | `domain/` | entities (`AuthTokens`, `AuthSession`, `AuthCredentials`, `AuthSessionEndReason`), the session events (`events/`), the mappers (`mappers/`, R21), the `AuthSessionRepository` contract, the `AuthSessionKeeper`, and the use cases | itself, `exceptions/`, `package:foundations/foundations.dart` for `Result`, `UserIdentity`, and `Equatable`, `dart:async`; `domain/mappers/` alone also imports `data/models/` |
  | `data/` | the `AuthRemoteDataSource` contract and the demo data source (`data_sources/`), the models `AuthTokenModel`, `AuthUserModel`, and `AuthStoredSessionModel` (`models/`), the local store (`local/`), and the repository implementation (R21) | `domain/`, `exceptions/`, Foundations, `dart:*` |
  | `presentation/` | the sign-in screen and its form state, the API call interceptor, the session publisher, and the sign-out endpoint provider | `domain/`, `exceptions/`, `l10n/`, Foundations, Flutter |
  | `l10n/` | `AuthLocalizations` and its English table (R13) | Flutter |
  | `exceptions/` | `AuthException`, `AuthDemoDataSourceInProductionException` | Foundations |
  | `auth_micro_app.dart` | `AuthMicroApp`, the composition root | everything |

  - `test/architecture/layer_rules_test.dart` parses every `import` and `export` in `lib/src/**` and fails when:
    - a `domain/` file imports `data/`, `presentation/`, `l10n/`, `package:flutter/` (other than through Foundations), or any package other than Foundations. The one exception: a `domain/mappers/` file may import `data/models/`, and nothing else under `data/`;
    - a `presentation/` file imports anything under `data/`;
    - any file imports `package:core`, `package:core_kit`, or a micro app package (FR-005, FR-007, SC-006).
  - The data source contract, `AuthTokenModel` with `AuthUserModel`, and the demo data source are public. The auth micro app owns its data source (FR-009), but tests in other packages, such as `core_kit`'s, register a stand-in under the contract's type. The domain types and `AuthStoredSessionModel` stay internal.
- **Rationale**:
  - The spec makes the layers a scope constraint (FR-007). Keeping the presentation layer on the domain only is what lets a second data source change 0 presentation files (SC-007).
  - The exceptions live in `lib/src/exceptions/` by house rule, so the shared folder is allowed everywhere rather than moved into `domain/`.
- **Alternatives considered**:
  - Separate packages per layer, VGV style. Rejected: the spec asks for one `auth_microapp` package with 2 runtime dependencies, and the layers are small.
  - The data source contract in `domain/`. Rejected: the spec places it in the data layer (FR-023), and the repository contract is the domain's port.

## R4. `AuthMicroApp`, the composition root

- **Decision**:
  - `final class AuthMicroApp implements MicroApp`, constructed by the host before Core starts:
    - `AuthMicroApp({DateTime Function() now = DateTime.now})`. It takes no state adapter: `initialize` reads the one the host gives Core from `Injector.I`, where Core `v0.4.0` registers it, and the keeper makes its session state store with it (R5, R23). The host passes no data source (FR-009);
    - `static const microAppId = 'auth'` and `static const signInRoutePath = '/auth/sign-in'`.
  - It builds the long-lived parts in its constructor, so a host can read them before `CoreBootstrap.run`: the session keeper with its session state store, the publisher's stream, and the API call interceptor. It builds the parts that need the context in `initialize`, which reads `Injector.I.get<MicroAppContext>(instanceName: microAppId)!`.
  - The four pieces a host passes to Core, in Flutter and Foundations types only (FR-012):

    | Member | Type | Goes to |
    |--------|------|---------|
    | `sessionChanges` | `Stream<SessionState>` | `CoreConfiguration.sessionChanges` |
    | `signInPath` | `String` (`/auth/sign-in`) | `CoreConfiguration.signInPath` |
    | `checkSessionExpiry()` | `Future<void> Function()` | run by `core_kit`'s lifecycle watcher, first in `CoreConfiguration.appWrappers` (R9) |
    | `apiCallInterceptor` | `ApiCallInterceptor` (Foundations) | listed as it is, last in `CoreConfiguration.apiInterceptors` (R22) |

  - `initialize`, in order:
    1. read the context;
    2. register the data source in `Injector.I` under `auth` with `registerSingleton`, and keep what it returns, `final authRemoteDataSource = Injector.I.registerSingleton<AuthRemoteDataSource>(…)`: for now `AuthDemoRemoteDataSource(accessTokenLifetime: 60 s, refreshTokenLifetime: 5 min, now: now)`. When one is already registered, Core's injector leaves it and returns it (FR-009);
    3. throw `AuthDemoDataSourceInProductionException` when `appInfo.environment` is `production` and that data source is an `AuthDemoRemoteDataSource` (FR-031);
    4. build the local store, the repository with that data source, and the use cases over the context's capabilities;
    5. restore the session and complete the keeper's restore (R5).
  - `dispose` stops the lifecycle checks, cancels pending timers, drops the context, and marks the keeper as not restored. It never closes the session stream (R5).
- **Rationale**:
  - Foundations' container calls `initialize()` with no parameters and rethrows what it throws, so Core shows its "startup failed" screen with the exception's details in non-release builds. Throwing is a wiring mistake, the case the house rules allow.
  - The type check sits in the composition root, the one place allowed to know data implementations, so neither the domain nor the presentation layer learns about the demo.
  - The data source is the auth micro app's own (user, Phase 3 review: "The host shouldn't have to provide this datasource as it is auth's microapp ownership… use Injector to inject the impl"). Registering it in `Injector.I` follows the DI design, where a micro app registers its own types under its id. The composition root keeps the instance `registerSingleton` returns and passes it to the repository, so `Injector.I` stays out of the data and domain layers (user, Phase 3 review: "use final authRemoteDataSource Injector.I.get<AuthRemoteDataSource>. Get rid of _AuthInjectedRemoteDataSource", then "Injector.I.registerLazySingleton<AuthRemoteDataSource> returns the instance, so this line isn't needed"). `registerLazySingleton` returns `void` in `InjectorAbstraction`, so the registration is an eager `registerSingleton`, which returns `T`; building the demo eagerly costs nothing that matters. Tests register theirs first, from a test-only micro app listed before the auth micro app (`test/support/auth_test_data_source_micro_app.dart`); the auth micro app's registration then does nothing.
- **Alternatives considered**:
  - A flag on the data source contract, such as `allowedInProduction`. Rejected: it puts a demo concept into the contract that a real backend implements.
  - Refusing in `.withAuth()`. Rejected: the example wires by hand, and the refusal must hold for every host (FR-031).
  - Passing the data source to `initialize`. Not possible: Foundations' `initialize` takes no parameters.
  - A data source passed to `AuthMicroApp`'s constructor, by the host. Rejected by the user in Phase 3 review: the data source is the auth micro app's.
  - For tests, letting `CoreConfiguration.overrides` pre-register a micro app's own types in examples, which today it drops with a warning. Rejected: it needs a Core release.
  - Resolving the data source at every call, through a private delegate, so a test could replace it with `override: true` after Core starts. Built first, then removed at the user's request; tests register first instead.

## R5. The session stream: replay on listen, wait for the restore, never close

- **Decision**:
  - `AuthSessionPublisher` (presentation) builds one `Stream<SessionState>` with `Stream.multi`, held for the life of the `AuthMicroApp` object. Each listen:
    1. waits for the keeper's current restore to complete, because Core subscribes in its startup step 6, before any micro app initializes;
    2. adds the state held in the keeper's session state store, `Authenticated(identity)` or `Unauthenticated()`;
    3. forwards every later change of that store, through the store's `listen`, until the listener cancels.
  - The keeper is split in two (user, 2026-12-16: "Split the keeper"):
    - **The published state** is `sessionState`, a `StateStore<SessionState>` that the keeper makes with the host's adapter, `stateAdapter.create<SessionState>(const Unauthenticated())`, in `createSessionState`, the first time the auth micro app initializes (R23). It owns the store for the auth micro app's whole life, never closing it; read before `createSessionState`, `sessionState` throws a `StateError`, and everything that reads it waits for the restore first. It holds the identity and no token. Only the keeper writes it; auth screens may `watch` or `select` it.
    - **The tokens and the epoch** stay plain private fields of the keeper: `current`, with the tokens, and `epoch`, which discards late renewals (R8).
    - `detach` clears `current` without writing the store, so the store keeps `Authenticated` until `publishEnded` writes `Unauthenticated`. `completeRestore` writes the restored state into the store before it completes `restored`.
  - The stream never closes, not even on `dispose`. Core treats the end of the stream as a warning (session rule S5 of spec 003), so closing it would print a spurious warning at every teardown.
  - After `dispose`, the keeper's restore future is replaced by a new, uncompleted one. When Core's startup retry listens again, the listener waits for the next `initialize` to restore, then gets the current state (FR-033, FR-037, US3 scenario 7).
  - The keeper publishes a state only when it differs from the one the store holds, which the store's `replace` already ensures, and one state per sign-in, sign-out, expiry, and rejection. A renewal publishes nothing, unless its answer brings a changed identity for the same user id (R8).
  - `Stream.multi` lets two listeners follow it at once. The spec's "one listener at a time" is what Core needs; allowing more costs nothing and keeps tests simple.
- **Rationale**:
  - Core's retry re-runs startup with the same `CoreConfiguration`, so it listens to the same `Stream` object again. A plain single-subscription controller throws on the second listen.
  - Waiting for the restore makes the first event the restored session, signed out included, which is the contract Core relies on for its 5-second wait.
  - The session is app state: made at launch and held while the app runs. A store gives it the product's one state contract, and the host's choice of library, without a hand-written broadcast controller.
  - The tokens stay out of every store. A host's `StateObserver` gets `onChange(state, previous, next)` for every store its scope makes, and with the Cubit adapter each store is a real `Cubit`, which the global `Bloc.observer` sees with its values.
  - A store's listeners run inside the write on most adapters, and shortly after it on Cubit, through its stream. The order of the states is the same, and the epoch check stays synchronous, so the keeper and publisher tests run on both the Riverpod and the Cubit adapters.
- **Alternatives considered**:
  - A new `StreamController` per `initialize`, exposed through a getter. Rejected: the host reads `sessionChanges` once, before Core starts, and passes that object.
  - A broadcast stream. Rejected: it doesn't replay the current state to a new listener.
  - The whole keeper, tokens included, as one store. Rejected: the host's state observers would see the tokens, which never leave the auth micro app (spec 003 R28).
  - An `AppState` declaration read from the root `StateScope`. Rejected: its store is made on the first read through a `BuildContext`, under the scope Core builds, while the host reads the session stream before `CoreBootstrap.run`, Core subscribes in startup step 6, and the API call interceptor and the use cases run with no context.
  - The keeper's own broadcast controller, the first design. Replaced on 2026-12-16 by the store, at the user's request.

## R6. The stored session: one key, versioned JSON

- **Decision**:
  - The auth micro app declares one stored key, `auth.session`, in `storedKeys`, and keeps the whole session in it as JSON:

    ```json
    {
      "version": 1,
      "access_token": "…",
      "access_token_expires_at": "2026-12-14T10:15:00.000Z",
      "refresh_token": "…",
      "refresh_token_expires_at": "2026-12-14T10:20:00.000Z",
      "user": { "user_id": "u-1f6c0a2e", "display_name": "Ada Demo", "email": "ada@example.com" }
    }
    ```

  - `AuthStoredSessionModel` is that JSON, with `fromJson` and `toJson`, and `AuthStoredSessionMapper` converting it to and from `AuthSession` (R21). `AuthSessionLocalStore.read()` decodes it: a store that can't be read or a value that isn't a JSON object gives `unreadable`, a `version` other than `1` gives `unknownFormat`, and a `FormatException` from the model, for a missing, empty, or mistyped field, gives `incomplete`. The restore logs that type by name, never with the value (FR-034, US3 scenario 3).
  - The keys are snake_case, like the token response. Format `1` hadn't been released when they changed from camelCase on 2026-12-16, so the version stays `1`.
  - Expiries are stored as UTC ISO-8601 instants, computed when the answer arrived (FR-032). The identity keeps only `userId`, `displayName`, and `email`; `phoneNumber` and `customProperties` are never stored or published.
- **Rationale**:
  - One write replaces the whole session, so a crash between writes can't leave half a session. A delete is one call too.
  - The version field makes a later format change an "unknown format" that signs the user out cleanly, instead of a misread.
- **Alternatives considered**:
  - One key per field. Rejected: several writes per renewal, and a partial session after a failed write.
  - Encrypting the value inside the secure store. Rejected: Core's secure store is already the keychain or the Android keystore.

## R7. Time, expiry, and the renewal margin

- **Decision**:
  - The current time comes from a `DateTime Function() now` given to `AuthMicroApp` (default `DateTime.now`) and passed down to the use cases and the demo data source's checks. Tests pass a controlled function, and drive delays with `fake_async`.
  - An access token is valid for a call when it expires more than 30 seconds after `now()` (the spec's renewal margin). A refresh token is expired when its expiry is at or before `now()`.
  - The device clock is trusted. A clock changed by hand moves expiries, as the spec accepts.
- **Rationale**: `package:clock` would be a third runtime dependency, and `fake_async` alone doesn't move `DateTime.now`. A function parameter is the smallest seam.
- **Alternatives considered**: a `Clock` interface in the domain. Rejected as heavier than a function type for one call.

## R8. The API call interceptor: one renewal at a time, and late renewals discarded

- **Decision**:
  - The internal `AuthApiCallInterceptor` implements Foundations' `ApiCallInterceptor` (R22). Its `onRequest(call, handler)` writes the `Authorization` header into `call.headers`, then calls `handler.next(call)`, or stops the call with `handler.reject(exception)`. It never returns a token, so a token reaches only the outgoing call (FR-040). It remembers, in an `Expando<int>` keyed by the call, the session epoch in which it gave each call a token.
  - Rules before the call, in order:
    1. `owner == 'auth'`: go on unchanged (FR-039).
    2. Wait for the current restore.
    3. Signed out: go on without a token.
    4. Refresh token expired: end the session with reason `expired`, and stop the call with `ApiException(type: unauthorized)`.
    5. Access token valid beyond the margin: set `Authorization: Bearer <access token>`.
    6. Otherwise renew, then set the new access token.
  - **One renewal at a time**: the renew use case keeps one in-flight `Future`. Every call that needs a renewal while one runs awaits the same future (FR-039, SC-008).
  - **Session epochs**: the keeper increments an epoch on every sign-in and every session end. A renewal records the epoch when it starts. When its answer arrives under a different epoch, the session it belonged to has ended, by sign-out, expiry, or another user's sign-in. Then the check:
    - discards the answer and stores nothing;
    - revokes the tokens the answer brought, without waiting;
    - stops every call waiting on it with `unauthorized` (clarification 2026-12-14, Story 5 scenario 6).
  - **Renewal answers**:
    - Success: store the new access token and its expiry, and the new refresh token and its full expiry when the answer brings one (rotation with a sliding lifetime, clarification 2026-12-14). With no refresh token, keep the current one and its expiry.
    - An identity with the same `userId` and different details replaces the stored identity and publishes `Authenticated(newIdentity)`. An identity with a different `userId` is treated as a rejection.
    - `tokenRejected`, `invalidCredentials`, or `accountLocked`: end the session with reason `rejected`, and stop the call with `unauthorized`.
    - `unreachable`: stop the call with the renewal's `ApiException` when it carries one, else `noConnectivity`, and keep the session. The next call tries again.
    - `backendError`: stop the call with the renewal's `ApiException` when it carries one, else `serverError`, and keep the session.
  - A renewal whose new tokens can't be written to the secure store keeps them in memory for this run, with the warning and handled error of FR-036.
  - **A `401` after the call** (`onError`, user, 2026-12-17: "Renew and retry once"). The exception goes on with `handler.next` unless the call is another micro app's, failed with `unauthorized`, isn't already a retry, and got its token from this interceptor in the current epoch. Then:
    1. Refresh token expired: end the session with reason `expired`, and pass the `401` on.
    2. The session's access token is no longer the one the call carried, because another call renewed it: `handler.retry()`, with no renewal.
    3. Otherwise renew, through the same one-at-a-time renewal. Success: `handler.retry()`, and Core sends the call again, through `onRequest`, with the new token. A rejected renewal ends the session; it, an unreachable one, and a discarded one pass the `401` on.
- **Rationale**:
  - Writing into the call's headers keeps the token inside the auth micro app and the outgoing call. Core sends `ApiCall.headers` as they are.
  - The epoch is the simplest way to tie a renewal to the session that started it, without cancelling futures the data source doesn't support.
- **Alternatives considered**:
  - Returning the header value to the adapter. Rejected: the token would pass through code outside the auth micro app.
  - Cancelling the renewal on sign-out. Rejected: the data source contract has no cancellation, and a real backend may have answered already.

## R9. The lifecycle watcher lives in `core_kit`; the expiry check stays in the auth micro app

- **Decision** (user, plan review 2026-12-14: the App Shell uses it as a top-level widget, so check whether it can be in `core_kit`. It can):
  - **The auth micro app** exposes `Future<void> checkSessionExpiry()`. It waits for the current restore and asks the expiry check use case whether the refresh token has expired. If it has, the session ends with reason `expired`: the stored session is deleted and `Unauthenticated()` is published (FR-038). It renews nothing, never throws, and does nothing when signed out. Time in the background ends nothing on its own (clarification 2026-12-14). The auth micro app holds no widget for the app's lifecycle.
  - **`core_kit`** holds `CoreKitAuthLifecycleWatcher`, an internal `StatefulWidget` that owns an `AppLifecycleListener` and calls `checkSessionExpiry` on every `onResume`. `CoreKitAuthLifecycleWatcher.wrapperFor(auth)` returns the `TransitionBuilder` that `.withAuth()` puts first in `appWrappers`, so it's the outermost wrapper: the top-level widget around every route that Core's hooks allow, inside Core's localization, theme, and brand.
  - **The example** has a copy, `ExampleAuthLifecycleWatcher`, because it doesn't depend on `core_kit`, as with the interceptor adapter (R16).
- **Feasibility check**: `core_kit` may depend on Flutter, Core, and the auth micro app (FR-052). The watcher needs only Flutter's `AppLifecycleListener` and a `Future<void> Function()`, both available there. The rule itself, the token's expiry, stays with the tokens in the auth micro app, so `core_kit` learns nothing about tokens. This is the same split as the API call interceptor: the auth micro app owns the rule, and `core_kit` adapts it to a host hook.
- **Rationale**:
  - The App Shell, and every micro app's example that needs sign-in, get the watcher from the same place as the rest of the wiring.
  - The auth micro app's presentation layer shrinks to its own screen and the interceptor, with no widget that only a host places.
  - `AppLifecycleListener` (Flutter 3.13 and later) is the SDK's own resume hook. Core puts app wrappers inside `MaterialApp.router`'s `builder`, so the watcher lives as long as the app.
- **Alternatives considered**:
  - The watcher in the auth micro app, exposed as a `TransitionBuilder` (this plan's first version). Replaced by the user's review.
  - Wrapping the app in the runner, `CoreBootstrap.run((app) => runApp(Watcher(child: app)), …)`. Rejected: `.withAuth()` changes only the configuration, and `appWrappers` is the hook spec 003 R28 designed for this.
  - Exporting `CoreKitAuthLifecycleWatcher` so the App Shell places it itself. Not needed while `.withAuth()` places it; exporting it later is a non-breaking addition.
  - A `WidgetsBindingObserver` mixin. It works too, but `AppLifecycleListener` names the transition directly.

## R10. Sign-out: end the session on the device first, then revoke

- **Decision**:
  - The sign-out use case keeps one in-flight `Future`, so concurrent sign-outs publish once and revoke once (FR-043). With nobody signed in, it returns at once and publishes nothing.
  - Order (FR-041):
    1. take the current tokens;
    2. advance the epoch;
    3. delete the stored session;
    4. publish `Unauthenticated()`;
    5. log the `auth_session_ended` analytics event with reason `signed_out`;
    6. revoke the tokens through the data source.

    A revocation that doesn't succeed is logged as a warning with its exception type only. A stored session that can't be deleted gets a warning, and the session still ends for this run.
  - `AuthSignOutEndpointProvider` implements `DataEndpointProvider` at `/auth/v1/sign-out`, with no parameters. It answers `InterModuleCommunicationResponse.success(const {})` once step 4 has run, without waiting for the revocation (FR-042, SC-012).
- **Rationale**: publishing before revoking keeps the sign-in screen within 2 seconds even when a real backend hangs, and a revocation can't bring the session back.
- **Alternatives considered**: revoke, then delete, then publish (the plan's first order). Rejected in the spec: a hanging revocation would delay the sign-out.

## R11. The demo data source

- **Decision**: `AuthDemoRemoteDataSource implements AuthRemoteDataSource`, with no network calls (FR-024):
  - **Settings**:

    | Setting | Default | Auth micro app's value | Tests |
    |---------|---------|------------------------|-------|
    | `delay` | 600 ms | 600 ms (the default) | `Duration.zero` |
    | `accessTokenLifetime` | 15 minutes | 60 seconds | per test |
    | `refreshTokenLifetime` | 30 days | 5 minutes | per test |

    The auth micro app's values, which every host gets until a real data source exists, show a renewal within 2 minutes of signing in and a session's end within 10 minutes of the last renewal (FR-028).
  - **Accounts**, in the README (FR-025):

    | Username | Password | User id | Display name | Email |
    |----------|----------|---------|--------------|-------|
    | `ada` | `demo-pass-1` | `u-1f6c0a2e` | Ada Demo | `ada@example.com` |
    | `grace` | `demo-pass-2` | `u-8b41d7c3` | Grace Demo | `grace@example.com` |

  - **Usernames that reproduce outcomes**, with any non-empty password (FR-026): `demo.locked` gives `accountLocked`; `demo.offline` gives `unreachable` with `ApiException(type: noConnectivity)`; `demo.error` gives `backendError` with `ApiException(type: serverError, statusCode: 503)`. Every other combination gives `invalidCredentials`.
  - **Tokens** (FR-030): opaque strings, `demo-at-<22 random base64url characters>` and `demo-rt-<22 random base64url characters>-<expiry in milliseconds since the epoch, base 36>`, from `Random.secure()`. They carry no user id, name, or email.
  - **Renewal** (FR-029):
    - accepts a refresh token in the `demo-rt-` format whose embedded expiry is after `now()`, so it renews after a restart;
    - returns a new access token and a new refresh token with a full lifetime, and retires the one it replaced (rotation);
    - rejects with `tokenRejected` a token that is expired, malformed, retired, or revoked;
    - returns no identity, so the stored one stays.
  - **Revocation**: adds both tokens to an in-memory set, and always succeeds. The retired and revoked sets last only while the app runs, as the spec's assumption says.
  - The refusal in production is the composition root's (R4).
- **Rationale**: an embedded expiry lets the demo honour lifetimes across restarts with nothing stored on its side. The error usernames make every message reachable in the example and in tests without a second implementation.
- **Alternatives considered**: storing issued tokens in the device's general store. Rejected: the demo would need a capability and stored keys of its own, for no visible gain.

## R12. The sign-in screen

- **Decision**:
  - **Layout**, from the Design System components that Foundations re-exports (`design_system` 0.4.0), following the nearest brand (FR-013):
    - `DsPageScaffold`, titled "Sign in", whose body is a `SingleChildScrollView` holding an `AutofillGroup`;
    - a `DsTextField` for the username: `autofillHints: [AutofillHints.username]`, `textInputAction: next`, `autocorrect: false`, `enableSuggestions: false`;
    - a `DsTextField` for the password: `obscureText` while hidden, `autofillHints: [AutofillHints.password]`, `textInputAction: done`, and `onSubmitted` submits;
    - a tertiary `DsButton` below the password, "Show password" or "Hide password", with an eye icon. `DsTextField` 0.4.0 has no suffix slot, so the show/hide control is a separate button. It's a full 48 dp target, and its label says what it will do (FR-017);
    - a `DsInlineMessage` with the error tone, above the fields, for the outcome of the last attempt;
    - the scaffold's `primaryAction`: a `DsButton` "Sign in" with `isLoading` while a sign-in runs, and `onPressed: null` then, so a repeated tap sends nothing (FR-015).
  - **Validation**: an empty username, after trimming, or an empty password gets `errorText` on its own field, and nothing is sent (FR-014).
  - **Outcome messages** (FR-016): `invalidCredentials` and `accountLocked` keep the username and clear the password, while `unreachable` and `backendError` keep both fields. The messages are in [contracts/sign-in-screen.md](contracts/sign-in-screen.md).
  - **State**: `AuthSignInFormState`, an immutable value with field errors, the outcome message type, whether a sign-in is running, and whether the password is visible. It is declared as `AppState.grouped` (`authSignInFormState`), and owned by a `StateScope.group` that the route's builder puts around the screen, so it closes when the user leaves (FR-021). The text controllers stay in the screen's `State`, and the password controller is cleared on dispose (FR-059).
  - **Accessibility** (FR-019):
    - labels come from `DsTextField.label` and the buttons' labels;
    - a new message is announced through its live region, which TalkBack and VoiceOver read when it appears; an explicit `SemanticsService.sendAnnouncement` was dropped on 2026-12-21, because TalkBack read the message twice, and Android 16 deprecates announcements;
    - the guideline checks in the widget tests: `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, and `textContrastGuideline`;
    - an overflow test at `TextScaler.linear(2.0)` on a 320 × 568 surface.
  - **No navigation** (FR-022): on success, the screen only stops its progress. Core's guard leaves the sign-in route when the signed-in state arrives.
- **Rationale**: every control the spec asks for exists in Design System 0.4.0, except a suffix icon, and a separate button meets the requirement without changing the Design System, which would change Foundations (FR-066).
- **Alternatives considered**:
  - A raw `TextField` with a suffix `IconButton`. Rejected: FR-013 requires Design System components.
  - Adding a suffix slot to `DsTextField`. Rejected: it needs a Design System release and a Foundations release.

## R13. Texts without `intl`

- **Decision**: the auth micro app ships a hand-written `AuthLocalizations` class and its `LocalizationsDelegate`, in `lib/src/l10n/`. The English texts are one `const Map<String, String>` in `auth_localizations_en.dart`, the "translation file" of FR-020. `isSupported` answers `true` for English only, and an unsupported locale falls back to English through the delegate's `load`. Every text on the screen and every message comes from it. The keys and texts are in [contracts/sign-in-screen.md](contracts/sign-in-screen.md#texts).
- **Rationale**: Flutter's `gen-l10n` output imports `package:intl`, a third runtime dependency that FR-005 forbids. Core reached the same conclusion for its own screens in spec 003 R22. The texts have no plurals or formatting.
- **Alternatives considered**:
  - `gen-l10n` with ARB files. Rejected: it needs `intl`.
  - Texts passed in by the host. Rejected: they are the auth micro app's own (FR-020).

## R14. Exceptions and names

- **Decision**:
  - `lib/src/exceptions/auth_exception.dart`: `AuthException implements Exception`, with `type` (`AuthExceptionType`: `invalidCredentials`, `accountLocked`, `unreachable`, `tokenRejected`, `backendError`) and an optional `apiException`, the call's own exception when there was one. Its `toString` names only the type and the `ApiException`'s type. Data sources return it in an `Err`. The domain uses it as is: data depends on domain, and the shared folder is allowed everywhere (R3).
  - `lib/src/exceptions/auth_demo_data_source_in_production_exception.dart`: thrown by `initialize` (R4). Its message names `AuthDemoRemoteDataSource` and the production environment.
  - `core_kit/lib/src/exceptions/core_kit_auth_conflict_exception.dart`: `CoreKitAuthConflictException`, with `conflicts` (a `Set<CoreKitAuthConflictType>`: `sessionChanges`, `signInPath`, `authMicroApp`). It's thrown by `.withAuth()`, a wiring mistake, and its message names each conflict (FR-055).
  - Every type is scoped to its feature (`Auth…`, `CoreKit…`), and classifications say "type" (FR-065).
- **Rationale**: one exception type for every backend outcome keeps the data source contract small, and the optional `ApiException` lets the API call interceptor stop a call with exactly the exception the renewal got (US4 scenario 6).
- **Alternatives considered**: separate data-layer and domain exceptions, mapped in the repository. Rejected: the mapping would be one-to-one, and the domain owns the outcomes anyway.

## R15. Privacy, logs, and analytics

- **Decision**:
  - **Never output**: a password, a token, or the username. That covers logs, the console, analytics, crash reports, session states, inter-module answers, messages, and `toString` (FR-058, FR-061). `AuthTokenModel`, `AuthTokens`, `AuthSession`, and `AuthCredentials` override `toString` to show presence only, for example `AuthTokens(access: present, refresh: present)`.
  - **Logs**, through the context's `AppLogger`. Core adds the `auth` owner.

    | Event | Level | Context |
    |-------|-------|---------|
    | Session restored | info | `signedIn`: true or false |
    | Stored session discarded | warning | `cause`: `unreadable`, `incomplete`, `unknownFormat`, or `expired` |
    | Signed in | info | none |
    | Access token renewed | debug | `refreshTokenRotated`: true or false |
    | Late renewal discarded | info | none |
    | Session ended | info | `reason`: `signedOut`, `expired`, or `rejected` |
    | Session not stored, or not deleted | warning, plus a handled error to the crash reporter | `cause`: the `StorageExceptionType` name |
    | Revocation failed | warning | `cause`: the `AuthExceptionType` name |

  - **Analytics**, through the context's `Analytics` (FR-060):

    | Event | Properties |
    |-------|------------|
    | `auth_sign_in_succeeded` | none |
    | `auth_sign_in_failed` | `exception_type`: the `AuthExceptionType` name |
    | `auth_session_ended` | `reason`: `signed_out`, `expired`, or `rejected` |

    The names are static constants on an internal `AuthAnalyticsEvents` class.
  - The user id appears only in the `UserIdentity` published to Core, which Core already uses as the crash reporter's pseudonymous id.
- **Rationale**: Core masks the `Authorization` header that an interceptor sets (checked in `core_api_request_sender.dart`: every header an interceptor changed is masked in the "sent" record). The auth micro app has to keep everything else clean itself.

## R16. The auth micro app's example

- **Decision**:
  - `example/` is a Flutter app for Android and iOS, created with `flutter create --platforms=android,ios`. Its `pubspec.yaml` is as in R2.
  - `lib/main.dart`:
    - reads the environment from `--dart-define=AUTH_EXAMPLE_ENVIRONMENT=development|staging|production`, development by default;
    - creates `AuthMicroApp()`, with no arguments, and gives its `RiverpodStateAdapter` to Core only; the auth micro app reads it from `Injector.I` (R23). The auth micro app brings its own demo data source, with 60-second access tokens and 5-minute refresh tokens (R4);
    - runs `CoreBootstrap.run` with `CoreHostType.example`. It wires the auth micro app the way `.withAuth()` does: first in `microApps`, its stream and sign-in path, `ExampleAuthLifecycleWatcher.wrapperFor(auth)` first in `appWrappers`, and `auth.apiCallInterceptor`, as it is, as the only entry of `apiInterceptors` (FR-047, R22). It passes no telemetry implementations (FR-046).
  - `environmentValues` gives every environment `CoreEnvironmentValues(baseUrl: Uri.parse('https://api.auth-example.invalid'))`. The `.invalid` top-level domain never resolves, so the test call reaches no server and shows a `noConnectivity` exception, after Core has logged the call with its `Authorization` header masked (FR-048, FR-050).
  - `lib/sample/`: `SampleMicroApp` (id `sample`), with one route, `/sample`, that needs sign-in and is the initial location. The screen shows the identity from its session context, sends `GET /me` through its API client and shows the outcome, and signs out by requesting `/auth/v1/sign-out` (FR-048).
  - `lib/example_screens.dart`: the "not found" and "startup failed" builders, with their own English texts (FR-049).
  - `ExampleAuthLifecycleWatcher` is a copy of `core_kit`'s watcher (R9, R17). The duplication is the spec's accepted cost. The interceptor needs no copy: Core runs the auth micro app's `ApiCallInterceptor` directly (R22).
  - The state adapter is `switchable_state_riverpod`, as in Foundations' example.
- **Rationale**: a domain that never resolves gives a deterministic test call with no server to run (FR-050), and still exercises Core's whole request path, the interceptors included.
- **Alternatives considered**:
  - A loopback server inside the example. Rejected: it would be a mocked backend, which spec 003 forbids in hosts (FR-079).
  - Core's inter-module stubs. They don't apply: they stand in for endpoints, not for the API client.

## R17. `core_kit`

- **Decision**:
  - `lib/core_kit.dart` re-exports `package:core/core.dart` and `package:auth_microapp/auth_microapp.dart` unchanged, and exports `CoreKitAuth` and `CoreKitAuthConflictException` (FR-053). Core already re-exports Foundations, so one import gives a host everything.
  - `extension CoreKitAuth on CoreConfiguration` adds `CoreConfiguration withAuth()`:
    1. collects the conflicts: `sessionChanges != null`, `signInPath != null`, or a micro app with id `auth`. If there are any, it throws `CoreKitAuthConflictException` naming each one. Calling `.withAuth()` twice is caught by the same rules;
    2. creates `AuthMicroApp()`, with no arguments. The auth micro app reads the configuration's state adapter from `Injector.I` (R23), and brings its own data source (R4);
    3. returns `copyWith(...)` with:
       - `microApps: [auth, ...microApps]`;
       - `sessionChanges: auth.sessionChanges` and `signInPath: auth.signInPath`;
       - `appWrappers: [CoreKitAuthLifecycleWatcher.wrapperFor(auth), ...appWrappers]` (R9);
       - `apiInterceptors: [...apiInterceptors, auth.apiCallInterceptor]` (FR-054).
  - The auth micro app's interceptor is Foundations' `ApiCallInterceptor`, so it goes into the list as it is: `core_kit` has no adapter (R22). Because it runs last, its `Authorization` replaces any a host interceptor set (US6 scenario 3).
  - `core_kit` lives in `packages/core_kit/` of Core's repository (R1). Its integration tests import Core's own `test/support/loopback_server.dart` by relative path, because both sit in the same commit. The file uses only `dart:` libraries, so nothing is copied.
  - No example app (FR-056). The tests and the README prove the one-call integration. `test/support/sample_host_startup.dart` is the startup code a host writes, and imports only `package:core_kit/core_kit.dart`. An architecture test checks that file's imports (SC-013).
- **Rationale**: an extension on Core's configuration keeps the host's `CoreBootstrap.run` call as it is, as spec 003 R28 designed.
- **Alternatives considered**:
  - `.withAuth(auth: AuthMicroApp(...))`. Rejected: the spec asks for one call that creates it. A later version can add an optional parameter without breaking anyone.
  - Exporting only parts of `auth_microapp`. Rejected: the house style re-exports delivered packages unchanged.

## R18. Test strategy

- **Decision**:
  - **`auth_microapp`** (`flutter test`; every test in Gherkin notation, FR-064):
    - Unit tests (domain, data, the publisher, the interceptor, telemetry) build their objects directly. Their logger, analytics, and crash reporter are Core's `CoreAppLogger`, `CoreAnalytics`, and `CoreCrashReporter`, whose `entries`, `events`, and `reports` streams record every output.
    - Tests that need a host start the real Core: the micro app contract, the screen, the endpoint, the session across Core's retry, and the privacy audit. `test/support/auth_test_host.dart` runs `CoreBootstrap.run` with `CoreHostType.example`, the auth micro app, and a test-only probe micro app with a guarded route. It passes Core's three telemetry classes, and registers in-memory stores through `CoreConfiguration.overrides`: the general `KeyValueStore`, and the auth micro app's `SecureKeyValueStore`. No plugin double is needed. Core reads app information, and its own secure install marker, through plugins that `flutter test` doesn't register. It catches the missing plugin, warns, and goes on with the configuration's environment. The missing plugin's reply arrives on the real event loop, which a widget test doesn't run while it awaits, so awaiting `CoreBootstrap.run` in `testWidgets` never returns (found in Phase 3). The test hosts start Core without awaiting it, and alternate `tester.runAsync(() => Future<void>.delayed(Duration.zero))` with `tester.pump()` until Core hands its app to the runner; then they pump that app. Core's startup retry, and disposing a runtime before a restart, are driven the same way. Everything else, the auth micro app included, stays in the test's fake time, so the first session state reaches Core without its 5-second wait. Running startup inside `tester.runAsync` instead was rejected: the keeper is made in the test's fake zone, so its restore only completed after Core's wait timed out.
    - `test/support/` keeps only what Core can't provide:
      - `AuthTestStore`, an in-memory `SecureKeyValueStore` that can fail a read, write, or delete on demand (Core exports no in-memory store);
      - `ControlledClock`;
      - `ScriptedRemoteDataSource`, the second, test-only data source of SC-007, scripted per test (answers, delays, failed revocations). The domain and presentation suites run against both it and the demo;
      - the probe micro app, which keeps its context so tests can read the session, request the sign-out endpoint, and send calls through Core.
    - Time comes from a controlled `now` function and `fake_async`.
    - The suites: `architecture/` (dependencies, layers, no Core import under `lib/`), `domain/`, `data/` (demo, models, local store, repository), `presentation/` (screen tests with the guideline checks and text scale, API call interceptor including concurrency and late renewals, publisher including the re-listen, endpoint; the keeper and publisher suites run on the Riverpod and the Cubit adapters), `privacy/` (the SC-005 audit: every recorded output of every journey is searched for the demo passwords and every issued token), and `micro_app/` (the contract: id, keys, routes, delegate, initialize, dispose, initialize again through Core's retry, production refusal, and the expiry check).
  - **`core_kit`**: starts the real Core with `.withAuth()` and a sample micro app whose screen needs sign-in. Its stores are in memory, through `overrides`, as in the auth micro app's tests. The suites cover the wiring order, the conflicts, the guard, the session in every micro app, the token on calls (the headers a loopback `HttpServer` receives as the base address, as Core's own API tests do), the lifecycle watcher and the foreground check, sign-out, the refusal in production, and the import check of SC-013. Core's masked call log goes to `dart:developer` through `CoreBootstrap.run`, so Core's own tests prove the masking, and quickstart V7 checks it by hand.
  - **The example**: widget tests start it from `ExampleConfiguration` with the same in-memory overrides, reach the sign-in screen, and check that its wiring matches `.withAuth()`'s order. The device checks (a real keychain, a restart, autofill, a screen reader) are manual steps in [quickstart.md](quickstart.md).
- **Rationale**: Core exists, and its `overrides` hook is documented for exactly this: a micro app's example project or a host's test. Running on the real Core tests what ships: stores scoped to the declared keys, telemetry tagged with the micro app's id, the router and its guard, inter-module registration, and the retry. Fakes stay only where Core has no public equivalent.
- **Alternatives considered**:
  - Fakes of Foundations' capabilities, copied from Foundations' test support. Rejected in the tasks review (R2).
  - Plugin doubles through the plugins' platform interfaces, as Core's own tests do. Rejected: overrides reach the same result without seven development dependencies and a copied file in each package.
  - `mocktail`. Rejected: Core's telemetry streams already record what the privacy audit needs, and it adds a dependency.

## R19. Development files, quality, and documentation

- **Decision**: the auth micro app's repository, and `core_kit`'s folder in Core's repository, copy Foundations' development files and adapt them (FR-003, FR-051):
  - `README.md`: what the package owns, how a host uses it, and, for `auth_microapp`, the demo accounts and usernames, how to run the example, and that a real data source comes later (FR-063);
  - `CHANGELOG.md`, starting at `0.1.0`;
  - `CLAUDE.md`, pointing to the container's conventions;
  - `analysis_options.yaml`, identical to Core's: strict casts, inference, and raw types; `public_member_api_docs`; `comment_references`; and the rest of Core's list;
  - `.github/pull_request_template.md`, in the auth repository only. `core_kit`'s changes go through Core's repository's pull requests;
  - `.gitignore`, which ignores `pubspec_overrides.yaml`, in the auth repository. Core's existing `.gitignore` already covers `packages/core_kit/`.

  Core's repository also gains two small changes outside its package:
  - its `analysis_options.yaml` adds `packages/**` to the excludes, with Foundations' comment, so Core's `flutter analyze` doesn't reach into `core_kit`, which is analyzed on its own;
  - its `README.md` gains a section that points hosts that need sign-in to `core_kit`, and says to depend on it in place of `core`.

  `flutter analyze` and `dart doc --dry-run` report 0 issues in both packages, the example, and Core (FR-062). Every public declaration follows the house dartdoc style, with no spec IDs.
- **Rationale**: the same files and rules keep every module reviewable the same way.

## R20. Container changes

- **Decision**: in the container, on `004-auth-microapp`:
  - `git submodule add -b main <url> auth-microapp`, pinned to its `v0.1.0` commit (FR-002);
  - the `foundations` pointer moved from `v0.5.0` to `v0.7.0` (R21, R22);
  - the `core` pointer moved from `v0.1.0` to `core_kit-v0.1.0` (FR-051). Core's package at that commit is the one released as `v0.4.0`;
  - in `CLAUDE.md`'s "Where implementations live", a bullet saying that `core_kit`, in `core/packages/core_kit/`, adapts the auth micro app to Core's host hooks through `.withAuth()` (FR-057), and `ApiCallInterceptor` among the contracts a micro app may implement (R22);
  - spec 004's files.

  Foundations changes only to deliver Equatable and the API call interceptor contract, and Core also to register the host's state adapter in `Injector.I` (R23). Core's `lib/`, `pubspec.yaml`, and `test/` don't change between `v0.4.0` and `core_kit-v0.1.0` (FR-066, SC-011).
- **Rationale**: the container only records which released commits make up the product.

## R21. Entities, models, and mappers, Equatable through Foundations

- **Decision** (user, 2026-12-16, Phase 2 review):
  - Entities are the bridge between the models that data sources return and the presentation layer. Mappers turn every model into an entity, and back; the repository calls them, so no model reaches the presentation layer.
  - Every data-layer model is named `…Model`, lives in `lib/src/data/models/`, and has `factory X.fromJson(Map<String, Object?>)` and `Map<String, Object?> toJson()`. `fromJson` throws a `FormatException` that names the field, never its value.
    - `AuthTokenModel`, public: an OAuth 2.0 token response, with `access_token`, `expires_in`, `refresh_token`, `refresh_expires_in`, and `user`. The repository maps it to `AuthTokens` and `AuthSession`, because it needs the arrival time and the current session. Its `try` around each data source call turns a throw, including a `FormatException`, into `backendError`.
    - `AuthUserModel`, public: `user_id`, `display_name`, and `email`.
    - `AuthStoredSessionModel`, internal: the stored session (R6). It replaces `AuthStoredSessionCodec`.
  - **Mappers** (user, 2026-12-16, second review: "the fromEntity and toEntity should be in a mapper folder on the domain layer in other to improve separation of concerns"): `lib/src/domain/mappers/` holds `abstract final class`es of static methods, `AuthUserMapper` (`AuthUserModel` ↔ `UserIdentity`) and `AuthStoredSessionMapper` (`AuthStoredSessionModel` ↔ `AuthSession`), each with `toEntity` and `fromEntity`. Models and entities hold no conversion, so neither knows the other. `domain/mappers/` is the one domain folder that may import `data/models/` (R3). The token model's conversion stays in the repository, because it needs the arrival time and the current session.
  - **Equatable and copies** (same review: "Models don't extends from equatable, only entities and all entities should have a copyWith"): only the entities `AuthCredentials`, `AuthTokens`, and `AuthSession` extend `Equatable`, list their fields in `props`, and have `copyWith`. `Equatable` is `@immutable`, so the analyzer rejects a field that isn't final. Models are plain classes with final fields and no equality. Session events, which move to `domain/events/` because they aren't entities, and the auth micro app's exceptions are plain classes with hand-written `==` and `hashCode`, because tests and `Err` results compare them.
  - Every type that holds a token, a password, or personal data keeps its presence-only `toString`: `Equatable.toString` prints every prop in debug builds, and a model's description stays as safe.
  - Equatable comes from Foundations: Foundations `v0.6.0` pins `equatable: 3.0.0` exactly and re-exports it unchanged, as it does `switchable_state`. Core `v0.2.0` moves its Foundations pin to `v0.6.0` and changes nothing else. The auth micro app keeps 2 runtime dependencies (FR-005, SC-006).
- **Rationale**:
  - The user's words: "entities are the bridge between data models (coming from datasources) and the presentation layer. Model should have fromJson y toJson. Entities, extending from equatable o freezed to ensure immutability."
  - The user chose Equatable over freezed, and its re-export from Foundations over a direct dependency.
  - One pinned version reaches every micro app, Core, and every host, which is how Foundations already delivers `switchable_state`.
  - Entities lose their hand-written `==` and `hashCode`, and with them the risk of a field left out of one of them.
  - Mappers keep the conversion code in one place per pair, outside both the model and the entity.
- **Alternatives considered**:
  - freezed with json_serializable. Rejected by the user: it needs code generation, and adds `freezed_annotation` and `json_annotation` at runtime.
  - `equatable` as a direct dependency of `auth_microapp`. Rejected by the user: it would be a third runtime dependency, and each micro app would pin its own version.
  - Keeping the codec, with no stored-session model. Rejected: the stored session is data-layer JSON, so it's a model under the same rule.
  - `toEntity` and `fromEntity` on the models, as first built. Replaced by the user: the model then imports domain entities.
  - Mappers in `data/mappers/`, which keeps the domain free of any `data/` import. Rejected by the user in favor of `domain/mappers/`.
  - Equatable on models, events, and exceptions too, as first built. Replaced by the user: only entities.

## R22. The API call interceptor contract in Foundations

- **Decision** (user, 2026-12-17, Phase 6 review: "The ApiCallInterceptor should be in the Foundations package with onRequest and onError methods (check Dio interceptors). In this package should only live the impl and the core_kit should and the auth_microapp example project should be the ones that attach the interceptors"):
  - Foundations `v0.7.0` adds, in `lib/src/capabilities/api_call_interceptor.dart`:
    - `abstract interface class ApiCallInterceptor`, with `Future<void> onRequest(ApiCall call, ApiCallRequestHandler handler)` and `Future<void> onError(ApiCall call, ApiException exception, ApiCallErrorHandler handler)`;
    - `ApiCallRequestHandler` (`next(call)`, `resolve(response)`, `reject(exception)`) and `ApiCallErrorHandler` (`next(exception)`, `resolve(response)`, `reject(exception)`, `retry()`), the Dio-style handlers (user: "Dio-style handlers"), which Core implements;
    - `ApiCall`, the value Core's `CoreApiCall` was, plus `isRetry`. It holds the method, the resolved address, the owner, and headers whose names compare without case. It holds no body, and its `toString` shows names only.
  - `ApiCallInterceptor` is an interface (user: "Interface, write both"). An interceptor with nothing to do on failure writes `handler.next(exception)`.
  - Core `v0.3.0` takes `List<ApiCallInterceptor>` in `apiInterceptors`, and removes `CoreApiInterceptor` and `CoreApiCall`. Its request sender:
    - runs every `onRequest` in list order after the API headers. `next` goes on, with the call it's given; `resolve` answers without sending; `reject` stops the call, and `onError` doesn't run;
    - runs every `onError` in list order when a sent call fails, with a status error, `noConnectivity`, `timeout`, `invalidResponse`, or `unknown`, never for `invalidRequest`. `next` passes the exception on; `resolve` and `reject` end the chain. `retry` sends the call once more as a new `ApiCall` with `isRetry` set, through every `onRequest` again; a second `retry` passes the exception on, with a warning;
    - stops the call with `unknown` when an interceptor throws or returns without a decision, and ignores a second decision. Each case logs a warning with the interceptor's type only;
    - gives each sending the environment's `callTimeout`, and the `onError` chain the same time again;
    - logs a request record for each sending, the second marked `(retry)`, under one call id.
  - The auth micro app holds only the implementation (R8). `AuthMicroApp.apiCallInterceptor` is typed `ApiCallInterceptor`. The example lists it as it is (`apiInterceptors: [auth.apiCallInterceptor]`), and so does `.withAuth()`, last. `ExampleAuthInterceptor` and `CoreKitAuthInterceptor` don't exist.
- **Rationale**:
  - A contract every micro app can implement belongs in Foundations. With it there, a host lists the auth micro app's interceptor directly, and the adapter that the example and `core_kit` each wrote disappears.
  - `onError` gives interceptors the failed answers they couldn't see before, so a `401` on a token the backend revoked is recovered at once (US4 scenario 8), instead of at the next rejected renewal.
  - Dio's handler style is familiar to Flutter developers, and Core already sends calls through dio.
- **Alternatives considered**:
  - Methods that return their decision, a `Result` from `onRequest` and a sealed decision from `onError`, as Foundations' other contracts report outcomes. Rejected by the user in favor of Dio's handlers.
  - A base class with pass-through methods, like Dio's `Interceptor`. Rejected by the user: Foundations would hold implementation code.
  - Keeping `CoreApiInterceptor` in Core, with an adapter in `core_kit` and the example. Replaced by the user.
  - An interceptor that sends the retry itself, as Dio's do with `dio.fetch`. Rejected: an interceptor never holds the caller's client, and a call sent through the auth micro app's own client would carry the wrong owner.

## R23. The host's state adapter in `Injector.I`

- **Decision** (user, 2026-12-21, Phase 9: "can AuthSessionKeeper get the state adapter from the Injector?", then "Make the change"):
  - Core `v0.4.0` registers `CoreConfiguration.stateAdapter` in `Injector.I`, unnamed, with `registerCoreService`, before any micro app initializes. Like Core's own services, it survives `reset`, and a micro app's override or unregister has no effect and logs a warning that names only the type. Nothing else in Core changes, so `v0.4.0` is compatible with `v0.3.0`.
  - `AuthMicroApp()` takes no state adapter. Its `initialize` reads `Injector.I.get<StateAdapter>()!` right after its context, and passes it to `AuthSessionKeeper.createSessionState`. That makes the session state store the first time only: a later `initialize`, after a restart or a retry, keeps the first store and its listeners.
  - The keeper still exists from the constructor, because hosts read `sessionChanges`, `signInPath`, and `apiCallInterceptor` before Core starts. Its `sessionState` throws a `StateError` before `createSessionState`. Only the keeper and the publisher read it, and both wait for `restored`, which completes inside `initialize`, after the store exists.
  - The auth micro app's host runs Core `0.4.0` or later. Its tests and its example pin Core `v0.4.0`. `AuthTestHost.start` takes the host's adapter, and a test with a recording adapter checks that the auth micro app makes exactly one `SessionState` store with it across a restart.
- **Rationale**:
  - The host gives the adapter once, to Core, and can no longer give the auth micro app a different one from Core's.
  - The example and `.withAuth()` create the auth micro app with no arguments.
  - Any micro app that makes its own state stores reads the host's adapter the same way.
- **Alternatives considered**:
  - Keeping the constructor parameter. Replaced by the user.
  - Registering the adapter with `registerSingleton`: a micro app could replace or remove the host's adapter for everyone. Rejected.
  - Creating the keeper inside `initialize`: `sessionChanges` and `apiCallInterceptor` are read before Core starts, so they would have no keeper to delegate to. Rejected.
