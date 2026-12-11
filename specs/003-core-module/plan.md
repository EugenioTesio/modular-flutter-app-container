# Implementation Plan: Core Module for the App Shell and the Micro App Examples

**Branch**: `003-core-module` (spec-kit feature id; git is still on `main`) | **Date**: 2026-12-04 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/003-core-module/spec.md`

## Summary

This plan builds Core: the code that turns Foundations' contracts into working software, and starts both the App Shell and every micro app's example with one bootstrap.

1. **One bootstrap.** A host's `main` runs `await CoreBootstrap.run(runApp, configuration: CoreConfiguration(…))`, before any frame.
   - Core wraps the whole startup in one guarded zone (`runZonedGuarded`), next to Flutter's error hooks, so it captures uncaught errors from its first line, and its `print` hook decides what reaches the console.
   - The cross-cutting implementations exist before the first step: the host's, which the App Shell starts before calling the bootstrap, or Core's defaults. After a configuration check that needs no I/O, Core wipes secure values left by an earlier install, and start listening to the session stream that the host connects, before any micro app initializes.
   - It runs Foundations' `ModularAppContainer` with Core's context factory, closes the endpoint registries, builds a `go_router` router, waits up to 5 seconds for the session's first state, and passes the first screen, or a startup exception screen with retry, to `runApp`.
   - The App Shell and the examples differ only in their micro apps, the App Shell's own implementations of the cross-cutting concerns, and any stand-ins ([R4](research.md#r4-startup-sequence-and-corebootstrap), [R5](research.md#r5-configuration-cross-cutting-implementations-and-per-capability-replacement)).
2. **Cross-cutting implementations as parameters.**
   - `CoreConfiguration` takes four implementations, typed by the Foundations contracts themselves: `analytics`, `crashReporter`, `logger`, and `featureFlags`. One left out gets Core's public default: `CoreAnalytics`, `CoreCrashReporter`, and `CoreAppLogger` log through `dart:developer`, publish each call on a stream, and send nothing, and an empty `CoreFeatureFlags` holds values set in code and notifies their changes ([R29](research.md#r29-cross-cutting-implementations-are-foundations-implementations-amended-by-r31), [R31](research.md#r31-default-telemetry-logs-through-dartdeveloper-with-streams-and-the-console-has-no-options)).
   - The App Shell implements the four with Firebase Analytics, Crashlytics, and Remote Config in its own repository, starts them, and passes them in. Examples pass none. Core depends on no vendor SDK, so no example links Firebase ([R1](research.md#r1-repository-packages-and-sdk), [R2](research.md#r2-how-hosts-depend-on-core)).
   - Core's defaults log every call once, as tagged and masked console lines ([R7](research.md#r7-console-output-one-sink-one-record-per-event-amended-by-r31)); a host's implementation prints only what its vendor prints. Core wraps the implementation in use per micro app, adding `micro_app_id`, and keeps what every host needs: error capture, the route of an uncaught error, quoted-input removal, and the user identifier ([R18](research.md#r18-error-capture-and-crash-report-context)). Consent is the App Shell's, applied inside its implementations. What is specific to Firebase is kept for the App Shell's feature ([R27](research.md#r27-guidance-for-the-app-shells-firebase-implementations)).
3. **Every Foundations contract implemented**, behind per-micro-app facades over shared services, so each record and report names its micro app ([R6](research.md#r6-per-micro-app-facades-over-shared-services)):
   - inter-module communication, with closed registries, traces, and stubs;
   - the router and navigator, with the sign-in guard;
   - the API client: dio as a bare transport under Core's own request sender, with API headers, then the host's API interceptors (`apiInterceptors`), and no token of Core's own: the auth micro app's interceptor, added by `core_kit`, attaches the access token;
   - the app wrappers (`appWrappers`), which Core puts around every route in `MaterialApp.router`'s `builder`, such as the auth micro app's widget that checks the refresh token on each return to the foreground;
   - the session context, built from the stream of session states that the host connects (`sessionChanges`), and given as one instance to every micro app (identity only). Core knows nothing about authentication ([R28](research.md#r28-session-input-and-core_kit));
   - storage limited to declared keys;
   - device permissions through `permission_handler` and `geolocator`;
   - app information.
4. **A Foundations release, `v0.5.0`**, with no session types:
   - the documentation of `SessionContext`, the README's "The session" section, and the CHANGELOG say that Core implements the session context from the stream the host connects, and that the auth micro app owns sign-in, sign-out, and the tokens. `SessionContext`, `SessionState`, and `UserIdentity` are unchanged ([R28](research.md#r28-session-input-and-core_kit));
   - `switchable_state` 0.2.0 in place of 0.1.0. By Foundations' own rules, adopting a breaking `switchable_state` release makes the release breaking, so it bumps the minor version. Foundations' code, tests, and example pass on 0.2.0 with only their versions changed (verified; [R23](research.md#r23-state-management)).
5. **`core_kit` later.** The auth micro app's feature builds `core_kit`, a package in its own repository that re-exports Core and adds `CoreConfiguration(...).withAuth()`. This plan only gives Core what it needs: `sessionChanges`, `signInPath`, `appWrappers`, `apiInterceptors`, and `CoreConfiguration.copyWith` ([R28](research.md#r28-session-input-and-core_kit)). Core knows nothing about what the wrappers and interceptors do.

## Technical Context

**Language/Version**: Dart 3.13 (`sdk: ^3.13.0`) and Flutter 3.47 stable (`flutter: ">=3.47.0"`), as Foundations requires. The machine has Dart 3.13.7 and Flutter 3.47.9.

**Primary Dependencies** (latest on pub.dev as of 2026-12-04; full table in [contracts/public-surface.md](contracts/public-surface.md#dependencies)):

- `core` at runtime:
  - `foundations` by git tag `v0.5.0`, which brings `design_system` 0.4.0 and `switchable_state` 0.2.0;
  - `go_router` ^18.1.5, `dio` ^5.11.1, `shared_preferences` ^2.5.6, `flutter_secure_storage` ^11.2.0, `permission_handler` ^13.0.2, `geolocator` ^14.1.2, `package_info_plus` ^10.2.2, `clock` ^1.1.3, and `get_it` ^9.3.0, behind Foundations' injector abstraction ([R30](research.md#r30-one-injector-injectori-locked-in-the-app-shell)). Core has no texts of its own, so no `intl` or generated localizations ([R22](research.md#r22-localization-of-cores-screens));
  - `flutter_localizations` (SDK).
- Development: `flutter_test`, `flutter_lints` ^6.0.0, `fake_async` ^1.3.3, `yaml`, `switchable_state_test` 0.2.x with the `switchable_state_riverpod` and `switchable_state_bloc` 0.2.x adapters, and the plugins' platform interfaces for in-memory doubles.

**Storage**: The platform's key-value stores. General values go to `shared_preferences` (`SharedPreferencesAsync`). Secure values go to `flutter_secure_storage` (iOS keychain `first_unlock_this_device`; Android `resetOnError`). Core's own key is `core.install_id` (both stores). The session's keys belong to the auth micro app ([contracts/device-and-storage.md](contracts/device-and-storage.md#cores-own-keys-fr-010)).

**Testing**:

- `flutter test`, with every test described in Gherkin notation.
- The API client runs against an in-process loopback `HttpServer`, so the real transport runs and no backend is mocked.
- Plugins are replaced through their platform interfaces, and the host's cross-cutting implementations by recording ones. `fake_async` and `clock` drive timeouts and the wait for the first session state.
- Suites taken from elsewhere: Foundations' conformance cases C01–C17, its reference router behaviors, and the `switchable_state_test` adapter suites.
- Core has no example app. Its tests start sample micro apps and the stand-ins from `test/support/`, and drive the session with a test `StreamController<SessionState>`. The checks that need an app on a device (secure storage, permissions, startup time, the release build that prints nothing, deep link schemes, and the reinstall) run in the first host that adopts Core ([R24](research.md#r24-test-strategy)).

**Target Platform**: iOS and Android, at the minimum versions the chosen plugins require. On other platforms, capabilities answer their documented outcomes (`unsupported`, `unavailable`) instead of failing.

**Project Type**: One Flutter library package (not a plugin) in the `core` repository, with no example app, plus a Foundations release.

**Performance Goals**:

- Core's own startup work adds at most 500 ms before the first frame in a release build on a mid-range phone (SC-013), not counting the micro apps' initialization or network waits.
- Reads of flags and of the session never wait for the network (FR-071, FR-055).

**Constraints**:

- 0 global instances, service locators, or mutable statics of Core's own, and no use of get_it's global instance (FR-005). Foundations' `Injector.I` is filled per startup attempt and emptied at teardown, and Flutter's error hooks are saved and restored per bootstrap (Complexity Tracking).
- 0 vendor SDK dependencies in `core` and in any example (FR-004, SC-009).
- 0 tokens in Core or in any micro app other than the auth micro app, and 0 credentials in any printed, logged, or reported value (FR-058, FR-029, SC-006).
- Each event prints exactly once. A production release build prints nothing (FR-085, FR-029, SC-004, SC-016).
- Foundations 0.5.0 adds no session types and changes no contract. It is breaking only because it adopts `switchable_state` 0.2.0 (FR-083, FR-088, SC-020).
- 100% of public members documented, and 0 analyzer and `dart doc` issues (FR-074, SC-015).

**Scale/Scope**:

- About 45 public types in `core`, and 0 added to Foundations.
- 11 capabilities, 4 of which take the host's own implementation.
- Consumers: the App Shell and the examples of Home, Accounts, and Transfers, later through `core_kit` where they need sign-in.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is still the unfilled template, so there are no ratified principles to enforce. As in the Foundations plan, this plan uses provisional gates. They come from the spec's architecture rules and from the conventions in `CLAUDE.md`:

| # | Provisional gate (source) | Pre-research | Post-design |
|---|---------------------------|--------------|-------------|
| G1 | Micro apps never depend on Core. Core never depends on the App Shell or a micro app. Core depends on Foundations by tag (FR-002, FR-003) | PASS | PASS: `core` depends on `foundations` at `v0.5.0` and on no micro app. `auth_microapp` publishes a plain `Stream<SessionState>` and doesn't need Core; `core_kit`, in its own repository, connects the two ([R28](research.md#r28-session-input-and-core_kit)). An architecture test checks the dependencies (quickstart [V1](quickstart.md#v1-package-boundaries-and-dependency-audit-sc-009-sc-020)). |
| G2 | No global instances, service locators, or global mutable state (FR-005) | PASS | PASS, with two recorded exceptions: each `CoreBootstrap.run` owns its runtime and its zone, and contexts carry every service ([R6](research.md#r6-per-micro-app-facades-over-shared-services)). Foundations' `Injector.I` holds the injector of the live attempt, and only one attempt is live at a time ([R30](research.md#r30-one-injector-injectori-locked-in-the-app-shell)). Flutter's process-wide error hooks are saved and restored per bootstrap. Both are under Complexity Tracking. |
| G3 | Core adds no capability beyond Foundations' (FR-006) | PASS | PASS: `MicroAppContext` is unchanged. Its `session` is Core's session context, built from the host's stream ([contracts/session.md](contracts/session.md)). |
| G4 | Foundations 0.5.0 adds no session types and changes no contract (FR-083, SC-020) | PASS | PASS: only the documentation of `SessionContext`, the README, and the CHANGELOG change, with no signature changes ([R28](research.md#r28-session-input-and-core_kit)). The release, `v0.5.0`, is breaking only because it adopts `switchable_state` 0.2.0, which needs no source change in Foundations (FR-088, [R23](research.md#r23-state-management)). |
| G5 | Vendors stay out of examples (FR-004) | PASS | PASS: Core depends on no vendor SDK ([R1](research.md#r1-repository-packages-and-sdk)). Firebase lives in the App Shell's own implementations, which it passes to Core ([R5](research.md#r5-configuration-cross-cutting-implementations-and-per-capability-replacement)). |
| G6 | Public API dartdoc in the house style. `public_member_api_docs` and `comment_references` are on, and `flutter analyze` and `dart doc --dry-run` report 0 issues (CLAUDE.md, FR-074) | PASS | PASS: the contracts give the role summary of each public type, with no spec IDs in the doc comments. The analysis options match Foundations' ([R25](research.md#r25-quality-tooling-documentation-and-releases)). |
| G7 | Naming conventions: `…Exception` types in `lib/src/exceptions/`, "type" not "kind", feature-scoped names, static helper classes instead of loose top-level functions, explicit field names (CLAUDE.md) | PASS | PASS: `CoreStartupException` (with `CoreStartupProblemType`), `CoreEndpointRegistrationClosedException`, `CoreInvalidEndpointPayloadException`, and the internal `CoreScrubbedErrorException` in `exceptions/`. Helpers are `CoreCredentialMasker` and `CoreQuotedInputScrubber`. |
| G8 | Tests use Gherkin notation (CLAUDE.md) | PASS | PASS: the [quickstart](quickstart.md) runs suites written as `group('Given …')` and `test('When …, Then …')`. |
| G9 | Privacy: no credentials or personal data in logs, analytics, crash reports, or the console (FR-029, FR-058) | PASS | PASS: one masking and scrubbing path for every output ([R8](research.md#r8-credential-masking-and-quoted-input-removal)), checked by the SC-006 audit ([V5](quickstart.md#v5-console-output-once-and-masked-us2-sc-004-sc-005-sc-006-sc-016)). |

There are no unjustified violations. The two recorded exceptions are justified under Complexity Tracking.

**Recommendation** (repeated from the Foundations plan): ratify a constitution (`/speckit-constitution`), so these gates become binding for the App Shell and the micro apps.

## Project Structure

### Documentation (this feature)

```text
specs/003-core-module/
├── plan.md              # This file
├── research.md          # Phase 0: decisions and rationale
├── data-model.md        # Phase 1: entities, fields, rules, states
├── quickstart.md        # Phase 1: runnable validation scenarios
├── contracts/           # Phase 1: public API contracts
│   ├── public-surface.md
│   ├── bootstrap.md
│   ├── session.md
│   ├── api-client.md
│   ├── console-lines.md
│   ├── telemetry.md
│   ├── inter-module.md
│   ├── routing.md
│   └── device-and-storage.md
├── checklists/
│   └── requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source code: the `core/` submodule (repository `modular-flutter-app-core`)

```text
core/
├── pubspec.yaml                  # name: core, publish_to: none; runtime deps per contracts/public-surface.md
├── pubspec_overrides.yaml        # git-ignored; optional local path to ../foundations
├── analysis_options.yaml         # Foundations' rules (R25)
├── CHANGELOG.md                  # each release names the Foundations release it implements
├── README.md                     # configuration, a host's startup code, Core's defaults and what Core hands over,
│                                 #   printing Core turns off
├── lib/
│   ├── core.dart                 # exports foundations.dart and Core's public types
│   └── src/
│       ├── bootstrap/            # CoreBootstrap, CoreRuntime, CoreConfiguration, CoreEnvironmentValues, CoreHostType,
│       │                         #   CoreInjectorOverrides,
│       │                         #   guarded zone, startup (steps 1-10) and teardown, startup checks,
│       │                         #   startup summary, context factory, exception-screen app (host's builder), app wrappers
│       ├── injection/            # InjectorImpl over its own get_it instance, initialized as Injector.I
│       ├── console/              # CoreConsole (no options; logs through dart:developer), CoreConsoleLine,
│       │                         #   CoreCredentialMasker, CoreQuotedInputScrubber
│       ├── implementations/      # one folder per Foundations capability
│       │   ├── telemetry/        # Core's defaults (CoreAnalytics, CoreCrashReporter, CoreAppLogger, CoreFeatureFlags)
│       │   │                     #   and their stream values, CoreTelemetryKeys, CoreTelemetryLog, per-micro-app
│       │   │                     #   wrappers, error capture
│       │   ├── inter_module/     # registries, caller facades, CoreInterModuleStubEndpoint, CoreInterModuleStubDataEndpoint, CoreInterModuleStubWidgetEndpoint
│       │   ├── api/              # CoreApiClient, CoreApiRequestSender, CoreApiTransport, CoreApiExceptionClassifier, CoreApiHeader, CoreApiInterceptor
│       │   ├── session/          # CoreSessionContext (from the host's stream), session records and user identifier
│       │   ├── routing/          # router builder, navigator, sign-in guard
│       │   ├── storage/          # scoped stores, platform stores, install marker
│       │   ├── permissions/      # platform permissions, support table, DevicePermissionsStandIn
│       │   └── app_info/         # platform app information
│       └── exceptions/           # core_startup_exception.dart, core_endpoint_registration_closed_exception.dart,
│                                 #   core_invalid_endpoint_payload_exception.dart, core_scrubbed_error_exception.dart (internal)
└── test/
    ├── architecture/             # dependency allow-list (no vendor SDK), no mutable statics
    ├── bootstrap/                # order (cross-cutting implementations first), zone, checks, summary, host type,
    │                             #   injector lifecycle, exception + retry, teardown, two runtimes, brand, app wrappers
    ├── injection/                # InjectorImpl: locks, both lookups, scoped stores, reset, close
    ├── console/                  # every record, masking audit (SC-006), exactly once (SC-004)
    ├── implementations/          # mirrors lib/src/implementations/
    │   ├── telemetry/            # Core's defaults and their records, example flags, error hooks, scrubbing, user
    │   │                         #   identifier, handover to recording implementations
    │   ├── inter_module/         # conformance C01–C17, closing, owners, traces, payload check, stubs
    │   ├── api/                  # loopback server: classification, timeouts, API headers, interceptors, 401 without refresh
    │   ├── session/              # first-state wait, equal states, stream errors and end, teardown, session records
    │   ├── routing/              # reference router behaviors, guard G1–G5, not-found, groups, dialogs, deep link URIs
    │   ├── storage/              # scoped stores, exception mapping, reinstall wipe
    │   └── permissions/          # mapping, unsupported, service status, stand-in
    ├── sample_hosts/             # the sample micro apps started with Core's console implementations, and again
    │                             #   with recording implementations (FR-077, SC-001)
    ├── state_management/         # switchable_state_test on the riverpod and bloc adapters
    └── support/                  # sample micro apps (Accounts, Transfers); console capture; stand_ins.dart (a stub,
                                  #   a permissions stand-in); sample_startup.dart and sample_startup_with_implementations.dart (the
                                  #   startup a micro app example writes, taking the runner: SC-001, SC-002);
                                  #   loopback server; platform fakes; recording implementations of the four
                                  #   Foundations contracts
```

### Source code: the Foundations addition (the `foundations/` submodule)

```text
foundations/                      # branch 003-core-module, released as tag v0.5.0
├── pubspec.yaml                  # version: 0.5.0; switchable_state: 0.2.0; dev adapters ^0.2.0
├── CHANGELOG.md                  # 0.5.0: Changed: switchable_state 0.2.0, and the session context's docs;
│                                 #   Breaking: 0.2 adapters, with migration notes (FR-088)
├── README.md                     # the versions this release delivers; "The session" section rewritten
├── example/pubspec.yaml          # switchable_state_riverpod ^0.2.0
├── lib/
│   ├── foundations.dart          # unchanged exports
│   └── src/
│       └── capabilities/         # session_context.dart: docs rewritten (Core implements it from the host's
│                                 #   stream; the auth micro app owns sign-in, sign-out, and the tokens)
└── test/architecture/            # dependency_rules_test.dart: the pin check expects 0.2.0
```

**Structure Decision**:

- The code goes in the existing `core` submodule, as one package with no example app (user, 2026-12-04). Its sample micro apps and stand-ins live in its tests. The specs stay in this container repo.
- `core` holds every implementation both hosts share, so an example stays representative of the product. It uses its console implementations of the cross-cutting concerns by default, and takes the host's own through four configuration parameters. The App Shell keeps its Firebase implementations in its own repository, and declares only `core`.
- Inside `lib/src/`, `implementations/` holds one folder per Foundations capability (user, 2026-12-04). The bootstrap, the console, localization, and exceptions sit beside it. `test/` mirrors this layout, so each user story maps onto a few folders.
- The Foundations release is a separate, earlier change in its own submodule, with no session types. Core pins its tag.

## Cross-Repository Dependencies and Risks

| Item | Impact | Mitigation |
|------|--------|-----------|
| Foundations `v0.5.0` must exist before Core can pin it. | Core can't release before it. | Foundations' work is done. Tag it once Core's session work (US5) has used the rewritten session context docs. Until the tag exists, Core develops against a git-ignored `pubspec_overrides.yaml` that points to `../foundations` ([R2](research.md#r2-how-hosts-depend-on-core)). |
| `auth_microapp` and `core_kit` don't exist yet. | Nothing real publishes the session stream or attaches a token. | Core's tests drive the session with a test `StreamController<SessionState>`, and micro app examples can connect their own stream. `auth_microapp` and `core_kit` get their own feature, against the [session contract](contracts/session.md): the auth micro app's lifecycle widget goes in `appWrappers`, and its interceptor, which attaches the token, in `apiInterceptors` ([R28](research.md#r28-session-input-and-core_kit)). |
| The four cross-cutting parameters are optional, and default to Core's implementations. | An App Shell that forgot one would collect nothing for that concern, for example no crash reports. | The startup summary shows each implementation's type, such as `CoreAnalytics`, and warns when production runs analytics or crash reporting on Core's defaults (FR-015). The App Shell's own tests check what it passes ([R5](research.md#r5-configuration-cross-cutting-implementations-and-per-capability-replacement)). |
| Core logs its diagnostics in every App Shell build except a production release build. | A staging build for testers would log Core's lines, development data included. | The lines go only to `dart:developer`'s log, which a release build's users don't see, and the console has no options to change that (FR-028, [R31](research.md#r31-default-telemetry-logs-through-dartdeveloper-with-streams-and-the-console-has-no-options)). |
| Foundations `v0.5.0` adopts `switchable_state` 0.2.0, a breaking release. | Every host must use 0.2 adapters, and a custom adapter must add `isClosed` and `listen`. Writing a snapshot equal to the current one no longer notifies watchers. | No host exists yet, so none migrates. Verified on 2026-12-04: on 0.2.0, Foundations analyzes clean, 253 of its 254 tests pass (the last checks the old pin, which the release updates), its example's 67 tests pass, and the Cubit and Riverpod 0.2.0 adapters pass the 0.2.0 conformance suite. The changelog's migration notes cover the rest ([R23](research.md#r23-state-management)). |
| The App Shell's Firebase implementations are built in its own feature, and no Firebase projects exist yet. | This feature can't check the contracts against Firebase. | Core's tests prove its side of the contracts with recording implementations (SC-012). [R27](research.md#r27-guidance-for-the-app-shells-firebase-implementations) keeps the Firebase findings, so the App Shell's feature starts from them and checks the vendor side against its own Firebase projects. |
| FR-059 asks for a wipe "even when the platform restored the app's data from a backup". An encrypted iOS backup restored onto the **same** device brings back both the install id and the keychain items. | In that one case the session survives a restore. | Decided (user, 2026-12-04): FR-059 covers every reinstall, restores onto another device, and Android backups, and accepts that the same-device iOS restore keeps the session. Core needs no platform code ([R15](research.md#r15-storage-and-the-reinstall-wipe)). |
| `permission_handler` 13.0.2 may lack `accessLocalNetwork`, which its `main` branch has. | The local-network permission might not be supported on iOS. | Report `unsupported` until a release has it. Implementation confirms against 13.0.2 ([R16](research.md#r16-device-permissions)). |
| The `appshell` submodule and the micro apps' repositories aren't initialized here. | Adoption can't be checked in this feature. | Core's tests run the same sample micro apps with Core's console implementations and with recording ones that stand in for the App Shell's (FR-077). Adoption is part of each host's own feature. |
| Core has no example app. | The checks that need an app on a device can't run in this feature: startup time (SC-013), a production release build that prints nothing (SC-016), the reinstall (SC-026), deep link schemes, and secure storage and permissions on a device. | Core's tests cover the logic behind each one: the release flag in the guarded zone, the install marker with platform fakes, and deep link URIs given to the router. The first host that adopts Core runs the device checks of quickstart V4, V5, V7, V9, and V12 in its own feature ([R24](research.md#r24-test-strategy)). |

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| Process-wide state: Flutter's `FlutterError.onError` and `PlatformDispatcher.instance.onError`, set per bootstrap (G2) | FR-065 requires capturing uncaught framework and asynchronous errors, and Flutter offers only these global hooks. | No local alternative exists: zones don't receive framework errors. Core saves the previous handlers and puts them back at teardown, in any disposal order, so tests and a second host get them back ([R18](research.md#r18-error-capture-and-crash-report-context)). |
| Process-wide state: Foundations' `Injector.I`, filled per startup attempt (G2) | The user chose one global access point to dependencies, from their earlier package, over passing the injector to `initialize` (2026-12-09). | Passing the injector was rejected by the user: micro apps reach `Injector.I` anywhere. The slot holds the live attempt's own get_it instance, never get_it's global one, is emptied at teardown, and refuses a second install, so two live bootstraps fail loudly instead of sharing state ([R30](research.md#r30-one-injector-injectori-locked-in-the-app-shell)). |
