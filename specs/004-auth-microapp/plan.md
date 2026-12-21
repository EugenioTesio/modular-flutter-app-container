# Implementation Plan: Auth Micro App, Its Core Example, and `core_kit`

**Branch**: `004-auth-microapp` | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/004-auth-microapp/spec.md`

## Summary

This plan builds the first micro app on Foundations and Core, and the package that brings it to every other host.

1. **`auth_microapp`, in its own repository**, a submodule of the container at `auth-microapp`. It depends on Flutter and Foundations `v0.7.0` only, and follows clean architecture: domain, data, and presentation, with a composition root, `AuthMicroApp` ([R1–R4](research.md#r1-repositories-branches-and-release-order)). It owns sign-in, the tokens, and the session's lifetime:
   - **Session**: kept as one versioned JSON value under its single stored key, `auth.session`, in the secure store Core gives it ([R6](research.md#r6-the-stored-session-one-key-versioned-json)). Published as a `Stream<SessionState>` that replays the current state to each new listener once the restore has run, and never closes, so Core's startup retry can listen again ([R5](research.md#r5-the-session-stream-replay-on-listen-wait-for-the-restore-never-close)).
   - **API call interceptor** (`AuthApiCallInterceptor`, the internal implementation of Foundations' `ApiCallInterceptor`, given to hosts as `apiCallInterceptor`): writes `Authorization` into the call's headers. It renews within 30 seconds of expiry with one renewal at a time, rotates the refresh token with a sliding lifetime, and discards a renewal that answers after its session ended, by epoch. On a `401`, it renews and asks Core for one retry ([R22](research.md#r22-the-api-call-interceptor-contract-in-foundations)) ([R7](research.md#r7-time-expiry-and-the-renewal-margin), [R8](research.md#r8-the-api-call-interceptor-one-renewal-at-a-time-and-late-renewals-discarded)).
   - **Expiry check** (`checkSessionExpiry()`): ends the session when the refresh token has expired. A host runs it on every return to the foreground; `core_kit`'s lifecycle watcher does that ([R9](research.md#r9-the-lifecycle-watcher-lives-in-core_kit-the-expiry-check-stays-in-the-auth-micro-app)).
   - **Sign-out**: ends the session on the device first, then revokes. Other micro apps reach it through `/auth/v1/sign-out` ([R10](research.md#r10-sign-out-end-the-session-on-the-device-first-then-revoke)).
   - **Remote data source**: a contract shaped like an OAuth 2.0 token response, with one implementation in this feature, which the auth micro app owns and registers in `Injector.I` under its id; hosts never pass one. The demo has two accounts, usernames that reproduce a locked account, an unreachable backend, and a server error, and stateless tokens that renew across restarts. Startup refuses it in production ([R11](research.md#r11-the-demo-data-source)).
   - **Sign-in screen**: built from Design System 0.4.0 components. A separate button shows or hides the password, because `DsTextField` has no suffix slot. Its form state is grouped `switchable_state`, and its English texts are hand-written, because `gen-l10n` would add `intl` ([R12](research.md#r12-the-sign-in-screen), [R13](research.md#r13-texts-without-intl)).
2. **Its example** (`example/`), an Android and iOS app. It starts Core `v0.4.0` as an example host with every capability and Core's default telemetry, and wires the auth micro app by hand the way `.withAuth()` does, with its own copy of `core_kit`'s lifecycle watcher, and lists the auth micro app's interceptor as it is. It adds a sample micro app that shows the identity, sends a test call to a `.invalid` address so Core's log shows the masked token, and signs out ([R16](research.md#r16-the-auth-micro-apps-example)).
3. **`core_kit`, a package inside Core's repository**, at `packages/core_kit/` (in the container, `core/packages/core_kit/`). It's built after `auth_microapp` `v0.1.0`, and released as `core_kit-v0.1.0`, a tag in Core's repository. It re-exports Core and the auth micro app, and adds `CoreConfiguration(...).withAuth()`. That call puts the auth micro app first, connects its stream and sign-in path, puts `core_kit`'s lifecycle watcher outermost among the app wrappers, the top-level widget the App Shell gets, and adds the auth micro app's API call interceptor, as it is, last among the API interceptors. It refuses a conflicting configuration ([R9](research.md#r9-the-lifecycle-watcher-lives-in-core_kit-the-expiry-check-stays-in-the-auth-micro-app), [R17](research.md#r17-core_kit)).
4. **The container**: the `auth-microapp` submodule at its `v0.1.0` commit, the `core` pointer moved to `core_kit-v0.1.0`, and a line in `CLAUDE.md` naming `core_kit` as the adapter between the auth micro app and Core's host hooks ([R20](research.md#r20-container-changes)). Foundations and the Core package change only for Equatable and the API call interceptor contract (Foundations `v0.7.0`, Core `v0.3.0`); after that, Core's repository gains only `packages/core_kit/`, an analyzer exclusion, and a README section ([R1](research.md#r1-repositories-branches-and-release-order)).

## Technical Context

**Language/Version**: Dart 3.13 (`sdk: ^3.13.0`) and Flutter 3.47 stable (`flutter: ">=3.47.0"`), as Foundations and Core require. This machine has Dart 3.13.7 and Flutter 3.47.9.

**Primary Dependencies** (full tables in [contracts/public-surface.md](contracts/public-surface.md)):

- `auth_microapp` at runtime: the Flutter SDK, and `foundations` by git tag `v0.7.0`, which brings `design_system` 0.4.0, `switchable_state` 0.2.0, and `equatable` 3.0.0 ([R21](research.md#r21-entities-models-and-mappers-equatable-through-foundations)). No `intl`, `clock`, or `flutter_localizations` ([R2](research.md#r2-dependencies-and-developing-before-the-tags-exist)).
- The example: `auth_microapp` by path, `core` by git tag `v0.4.0`, and `switchable_state_riverpod` ^0.2.0.
- `core_kit` at runtime: the Flutter SDK, `core` by path (`../..`, the Core of the same commit), and `auth_microapp` by git tag `v0.1.0`. A git-ignored `pubspec_overrides.yaml` points to `../../../auth-microapp` until the tag exists. Hosts depend on `core_kit` by git, with `path: packages/core_kit` and a `core_kit-vX.Y.Z` ref, in place of `core`.
- Development: `flutter_test`, `flutter_lints` ^6.0.0, `fake_async` ^1.3.3, `yaml` ^3.1.4, and `switchable_state_riverpod` ^0.2.0. The auth micro app also has `core` by git tag `v0.4.0`, so its tests run it on the real Core, and `switchable_state_bloc` ^0.2.0, so the keeper and publisher tests also run on Cubit ([R5](research.md#r5-the-session-stream-replay-on-listen-wait-for-the-restore-never-close)). No package needs plugin doubles: tests register in-memory stores through `CoreConfiguration.overrides`.

**Storage**: the auth micro app's secure store from Core (the iOS keychain, or Android's keystore-backed storage), under one declared key, `auth.session`, holding versioned JSON ([data-model.md](data-model.md#stored-session-key-authsession-fr-032-fr-034-fr-036)). The demo data source keeps its retired and revoked tokens in memory only. `core_kit` and the example store nothing.

**Testing**:

- `flutter test` everywhere, with every test in Gherkin notation (FR-064).
- **`auth_microapp`**:
  - Tests that need a host start the real Core as an example host, with Core's own telemetry recording every output and in-memory stores registered through `CoreConfiguration.overrides`. Unit tests pass Core's telemetry classes directly.
  - `test/support/` keeps only what Core can't provide: an in-memory secure store that can fail on demand, a controlled clock, the scripted data source, and a probe micro app ([R18](research.md#r18-test-strategy)).
  - Time comes from a controlled `now` and `fake_async`.
  - A scripted, test-only data source runs the domain and presentation suites a second time (SC-007).
  - The widget tests run Flutter's accessibility guidelines and a 200% text-scale overflow check.
  - A privacy suite searches every recorded output for passwords, tokens, and usernames (SC-005).
- **`core_kit`**: it starts the real Core with `.withAuth()`, in-memory stores through `overrides`, and a loopback `HttpServer` as the base address ([R18](research.md#r18-test-strategy)).
- **Manual device checks**: restarts, the keychain, autofill, a screen reader, and the largest text size ([quickstart V8](quickstart.md#v8-device-checks-manual)).

**Target Platform**: iOS and Android. The example is created for both, at the minimum versions Core's plugins require.

**Project Type**: two Flutter library packages, plus container changes. `auth_microapp` is in a new repository, with an example app; `core_kit` is a package inside Core's existing repository.

**Performance Goals**:

- The first session state within 1 second of `initialize` (SC-004). The restore is one secure-store read and a JSON decode, with no network.
- Sign-out reaches the sign-in screen within 2 seconds, whether or not revocation answers (SC-012).
- Exactly 1 renewal for any number of concurrent calls (SC-008).

**Constraints**:

- 2 runtime dependencies in `auth_microapp`, and 0 imports of Core (FR-005, SC-006).
- 0 passwords, tokens, or usernames in any output (FR-058, SC-005).
- Foundations changes only to deliver `equatable` (`v0.6.0`) and add `ApiCallInterceptor` (`v0.7.0`), and Core only to move its Foundations pin (`v0.2.0`), run that contract (`v0.3.0`), and register the host's state adapter in `Injector.I` (`v0.4.0`). 0 changes to Design System 0.4.0, and to Core's `lib/`, `pubspec.yaml`, and `test/` after `v0.4.0` (FR-066, SC-011).
- 0 analyzer and `dart doc` issues in both packages, the example, and Core (FR-062).
- The demo data source never runs in the production environment (FR-031).

**Scale/Scope**:

- About 8 public types in `auth_microapp` and 3 in `core_kit`.
- About 25 internal types across the auth micro app's layers.
- 1 route, 1 stored key, and 1 inter-module endpoint.
- Consumers: the example now; the App Shell, Home, Accounts, and Transfers through `core_kit` in their own features.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is still the unfilled template, so there are no ratified principles. As in the Foundations and Core plans, this plan uses provisional gates, taken from the architecture rules of specs 001–003 and the conventions in `CLAUDE.md`:

| # | Provisional gate (source) | Pre-research | Post-design |
|---|---------------------------|--------------|-------------|
| G1 | Micro apps depend on Foundations only, never on Core, `core_kit`, or another micro app (spec 003 FR-002, this spec's FR-005) | PASS | PASS: `auth_microapp` has 2 runtime dependencies, Flutter and Foundations. Core is only a development dependency, for its tests, and no file under its `lib/` imports it. At runtime, only its example and `core_kit` know Core. Architecture tests check both packages ([V2](quickstart.md#v2-dependency-and-layer-audit-fr-005-fr-007-fr-052-sc-006)). |
| G2 | Foundations holds contracts, Core implements them, micro apps implement only the contracts they offer (CLAUDE.md "Where implementations live", FR-008) | PASS | PASS: the auth micro app implements `MicroApp`, `DataEndpointProvider`, and Foundations' `ApiCallInterceptor`, the contract a micro app offers hosts for their API calls (R22), plus its own `AuthRemoteDataSource`. It implements no Foundations capability. `core_kit` implements an app wrapper, the host hook it adapts the auth micro app's expiry check to. `CLAUDE.md` records both (FR-057). |
| G3 | No tokens in Foundations or Core; the auth micro app owns them (spec 003 R28) | PASS | PASS: tokens live only in the auth micro app's keeper and secure store, and reach a call only through the headers map the check writes into ([R8](research.md#r8-the-api-call-interceptor-one-renewal-at-a-time-and-late-renewals-discarded)). |
| G4 | Foundations and the Core package change only to deliver Equatable and the API call interceptor contract, and to give micro apps the host's state adapter (FR-066) | PASS | PASS: Foundations `v0.6.0` re-exports `equatable` and Core `v0.2.0` moves its pin to it, by the user's decision of 2026-12-16 ([R21](research.md#r21-entities-models-and-mappers-equatable-through-foundations)). Foundations `v0.7.0` adds `ApiCallInterceptor`, and Core `v0.3.0` runs it in place of its own `CoreApiInterceptor`, by the user's decision of 2026-12-17 ([R22](research.md#r22-the-api-call-interceptor-contract-in-foundations)). Core `v0.4.0` registers the host's state adapter in `Injector.I`, so `AuthMicroApp()` takes none, by the user's decision of 2026-12-21 ([R23](research.md#r23-the-hosts-state-adapter-in-injectori)). Everything else needed exists since `v0.5.0` and `v0.1.0`: `sessionChanges`, `signInPath`, `appWrappers`, `apiInterceptors`, and `copyWith`. `core_kit` sits beside Core in its repository, not inside Core's package, so Core's `pubspec.yaml` gains nothing and Core never depends on a micro app. The one gap, a suffix slot in `DsTextField`, is met with a separate button ([R12](research.md#r12-the-sign-in-screen)). |
| G5 | No mocked backend in hosts (spec 003 FR-079) | PASS | PASS: the demo data source belongs to the auth micro app, replaces only its own backend calls, and is refused in production. The example's test call goes to a `.invalid` address, not a fake server ([R16](research.md#r16-the-auth-micro-apps-example)). |
| G6 | Public API dartdoc in the house style; `public_member_api_docs` and `comment_references` on; 0 analyzer and `dart doc` issues (CLAUDE.md, FR-062) | PASS | PASS: Core's analysis options in both packages and the example. Core's own options exclude `packages/**`, so `core_kit` is analyzed on its own. The contracts give each public type's role summary, with no spec IDs ([R19](research.md#r19-development-files-quality-and-documentation)). |
| G7 | Naming: `…Exception` types in `lib/src/exceptions/`, "type" not "kind", "exception" not "failure", names scoped to their feature, no loose helpers (CLAUDE.md, FR-065) | PASS | PASS: `AuthException` (`AuthExceptionType`), `AuthDemoDataSourceInProductionException`, and `CoreKitAuthConflictException` (`CoreKitAuthConflictType`), one file each. Constants sit on `AuthAnalyticsEvents` and `AuthMicroApp` ([R14](research.md#r14-exceptions-and-names)). |
| G8 | Tests in Gherkin notation (CLAUDE.md) | PASS | PASS: every suite in [quickstart V4 and V9](quickstart.md#v4-the-auth-micro-apps-suites-us2us5-us7-sc-003-sc-004-sc-007-sc-008-sc-010-sc-012). |
| G9 | Privacy: no credentials or personal data in logs, analytics, crash reports, or the console (CLAUDE.md, FR-058) | PASS | PASS: `toString` overrides on every secret-holding type, warnings that name causes by type, analytics with no username, and the SC-005 audit ([R15](research.md#r15-privacy-logs-and-analytics), [V5](quickstart.md#v5-privacy-audit-fr-058fr-061-sc-005)). |
| G10 | Clean architecture with enforced layers (FR-007) | PASS | PASS: domain, data, and presentation, with the import rules of [R3](research.md#r3-clean-architecture-layout-and-the-test-that-enforces-it) checked by a test. |

There are no violations, so Complexity Tracking is empty.

**Recommendation**, repeated from the earlier plans: ratify a constitution (`/speckit-constitution`), so these gates become binding.

## Project Structure

### Documentation (this feature)

```text
specs/004-auth-microapp/
├── plan.md              # This file
├── research.md          # Phase 0: decisions and rationale
├── data-model.md        # Phase 1: entities, fields, rules, states
├── quickstart.md        # Phase 1: runnable validation scenarios
├── contracts/           # Phase 1: public API and behavior contracts
│   ├── public-surface.md
│   ├── auth-micro-app.md
│   ├── remote-data-source.md
│   ├── sign-in-screen.md
│   ├── core-kit.md
│   └── example-host.md
├── checklists/
│   └── requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source code: the `auth-microapp/` submodule (repository `modular-flutter-app-auth-microapp`)

```text
auth-microapp/
├── pubspec.yaml                     # name: auth_microapp; flutter + foundations v0.7.0 only
├── analysis_options.yaml            # Core's rules
├── README.md                        # what it owns, host wiring, demo accounts and usernames, running the example
├── CHANGELOG.md  CLAUDE.md  .gitignore  .github/pull_request_template.md
├── lib/
│   ├── auth_microapp.dart           # public exports (contracts/public-surface.md)
│   └── src/
│       ├── auth_micro_app.dart      # composition root: AuthMicroApp
│       ├── domain/                  # entities, events, mappers, AuthSessionRepository, AuthSessionKeeper, use cases
│       ├── data/                    # AuthRemoteDataSource, AuthDemoRemoteDataSource, the models
│       │                            #   (AuthTokenModel, AuthUserModel, AuthStoredSessionModel), local store,
│       │                            #   repository implementation (models become entities there)
│       ├── presentation/            # sign-in screen and form state, AuthApiCallInterceptor,
│       │                            #   session publisher, sign-out endpoint provider, analytics event names
│       ├── l10n/                    # AuthLocalizations and its English table
│       └── exceptions/              # AuthException, AuthDemoDataSourceInProductionException
├── test/
│   ├── architecture/                # dependency rules, layer rules, no Core import under lib/
│   ├── domain/  data/  presentation/  micro_app/
│   ├── privacy/                     # the SC-005 audit
│   └── support/                     # AuthTestHost (the real Core), AuthTestStore, ControlledClock,
│                                    #   ScriptedRemoteDataSource, the probe micro app
└── example/                         # contracts/example-host.md
    ├── lib/                         # main.dart, ExampleAuthLifecycleWatcher, ExampleScreens, sample/
    ├── test/                        # startup and wiring tests
    └── android/  ios/
```

### Source code: `core/packages/core_kit/` (a package in Core's repository, `modular-flutter-app-core`)

```text
core/                                # the existing submodule; Core's package at the root stays as released
├── analysis_options.yaml            # + packages/** in the excludes, as Foundations does
├── README.md                        # + a section that points hosts that need sign-in to core_kit
└── packages/
    └── core_kit/
        ├── pubspec.yaml             # name: core_kit; flutter + core (path ../..) + auth_microapp v0.1.0
        ├── analysis_options.yaml  README.md  CHANGELOG.md  CLAUDE.md
        ├── lib/
        │   ├── core_kit.dart        # re-exports core and auth_microapp; CoreKitAuth; the conflict exception
        │   └── src/
        │       ├── core_kit_auth.dart
        │       ├── core_kit_auth_lifecycle_watcher.dart
        │       └── exceptions/core_kit_auth_conflict_exception.dart
        └── test/
            ├── architecture/  with_auth/  lifecycle/  integration/
            └── support/             # sample_host_startup.dart, sample micro apps, in-memory store;
                                     #   the loopback server is Core's own, imported by relative path
```

### Container changes

```text
.gitmodules                          # + auth-microapp (branch = main)
auth-microapp                        # submodule pointer at v0.1.0
core                                 # pointer moves from v0.1.0 to core_kit-v0.1.0; Core's package is unchanged
CLAUDE.md                            # "Where implementations live": core_kit's role (FR-057)
specs/004-auth-microapp/             # this feature's documents
```

**Structure Decision**:

- The auth micro app gets a new repository, with its package at the root, because the spec makes it a module with its own releases (FR-001).
- `core_kit` is a package inside Core's repository, by the user's decision (FR-051). It ships with the Core it wraps, which it reaches by path, and has its own `core_kit-vX.Y.Z` tags, so it adds no repository or submodule and needs no Core release.
- Inside the auth micro app, the clean-architecture layers are folders of one package, enforced by an import test. Separate packages would add runtime dependencies (FR-005).
- The example lives in the auth micro app's repository and depends on it by path. `core_kit` has no example; its tests prove the integration.
- `test/` mirrors `lib/src/`, so each user story maps onto a few folders.

## Cross-Repository Dependencies and Risks

| Item | Impact | Mitigation |
|------|--------|-----------|
| The auth micro app's GitHub repository didn't exist. | Nothing could be pushed, tagged, or added as a submodule until it did. | Creating it was the first implementation step, and it is outward-facing: the user approved `gh repo create`, public, under the same account, and it was created on 2026-12-15. `core_kit` needs no repository ([R1](research.md#r1-repositories-branches-and-release-order)). |
| `core_kit` needs `auth_microapp` `v0.1.0`. | `core_kit` can't release first. | Build the auth micro app and its example to release first. `core_kit` develops against a git-ignored `pubspec_overrides.yaml` until the tag exists ([R2](research.md#r2-dependencies-and-developing-before-the-tags-exist)). |
| A host that depends on both `core` and `core_kit`. | Pub can't resolve Core at its own tag next to the Core that `core_kit` brings from another commit (checked on 2026-12-15). | Hosts that need sign-in depend on `core_kit` in place of `core` (FR-053). `core_kit`'s README shows the one dependency, and Core's README points hosts there ([R2](research.md#r2-dependencies-and-developing-before-the-tags-exist)). |
| Core's `flutter analyze` would reach into `packages/core_kit/`. | Core's analysis would fail before `core_kit` resolves its own dependencies. | Core's `analysis_options.yaml` excludes `packages/**`, as Foundations does; `core_kit` is analyzed on its own ([R19](research.md#r19-development-files-quality-and-documentation)). |
| Core subscribes to the session stream before the auth micro app initializes, and its retry re-listens to the same stream object. | A naive single-subscription stream throws on retry, or emits before the restore. | The publisher waits for the restore on each listen, replays the current state, and never closes. A `core_kit` integration test retries a failed startup ([R5](research.md#r5-the-session-stream-replay-on-listen-wait-for-the-restore-never-close)). |
| `DsTextField` 0.4.0 has no suffix slot. | The show/hide control can't sit inside the field. | A tertiary `DsButton` under the field meets FR-017 with no Design System change. A suffix slot can come with a later Design System release ([R12](research.md#r12-the-sign-in-screen)). |
| `gen-l10n` needs `intl`. | Generated translations would break the 2-dependency rule. | Hand-written `AuthLocalizations`, English only ([R13](research.md#r13-texts-without-intl)). |
| The demo's refresh tokens carry their expiry and are validated without stored state. | After a restart, a token retired or revoked in an earlier run is accepted again until it expires. | Accepted in the spec's assumptions: the demo remembers retired and revoked tokens only while the app runs, and production refuses it. |
| The example's test call goes to a `.invalid` address. | It always ends in `noConnectivity`, so no success response is shown. | Intended (FR-050): the call still goes through Core's whole request path, and the log shows the masked token. |
| Device behavior (keychain, autofill, screen readers, restarts) can't be proven in unit tests. | A platform problem could pass CI. | Manual checks in [quickstart V8](quickstart.md#v8-device-checks-manual) on both platforms before the auth micro app's release. |

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

No violations. The accepted duplication of one small piece, the lifecycle watcher, in the example and in `core_kit` is a spec assumption, not a gate violation.
