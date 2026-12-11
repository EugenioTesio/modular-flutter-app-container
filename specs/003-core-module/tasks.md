---

description: "Task list for the Core module"
---

# Tasks: Core Module for the App Shell and the Micro App Examples

**Input**: Design documents from `specs/003-core-module/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md)

**Tests**: The spec asks for tests in FR-073, FR-075, and FR-077, and most success criteria are automated runs. So every story phase starts with test tasks. Write them first, and make sure they fail before you implement.

**Test notation (required, user convention)**: Every test is described in Gherkin notation.
- A file starts with a `// Feature: …` comment that names the rule or story and its spec references.
- `group('Given …')` holds the shared context.
- Each `test('When …, Then …')` (or `testWidgets`) states one behavior.
- The test body is split into `// Given`, `// When`, and `// Then` sections.
- Acceptance scenarios from spec.md keep their Given/When/Then wording.

**Code conventions (required, user conventions)**:
- Exceptions are named `…Exception`, `implements Exception`, and live in `lib/src/exceptions/`, one file each. A sealed base keeps its variants in its own file.
- Use "type", not "kind", for classifications (`CoreStartupProblemType`, `EndpointType`).
- Scope names to their feature, group helpers as static methods of a class (`CoreCredentialMasker`, `CoreQuotedInputScrubber`, `PlatformFakes`), and use SDK helpers (`mapEquals`, `setEquals`) instead of new ones.
- Use explicit field names (`queryParams`, `requiredParameters`).
- No global instances, service locators, or mutable static fields (FR-005). Everything hangs off one `CoreBootstrap.run`.
- **UI**: before writing a widget, load the matching installed Flutter skill. Never write a `Widget`-returning method: extract a `StatelessWidget` class instead. Core's screens use Design System components (`DsPageScaffold`, `DsEmptyState`, `DsButton`) Core has no screens or texts of its own: the host gives the not-found and startup exception screens (research R22).
- **Public API documentation**: every public declaration gets a house-style dartdoc comment in the same task that adds it, as the root `CLAUDE.md` describes:
  - types: a role-noun summary, "Use this…", "This is **not**…", "Built-in:", rules, and a "Usage from a micro app:" or "Usage from a host:" label directly above a ` ```dart ` block;
  - constructors: "Creates a…" plus a `Parameters:` list of `* [name] - …` lines;
  - methods: a verb summary, `Parameters:`, then what they return and how they fail;
  - fields: noun phrases, "Optional…" for nullable ones, "Whether…" for booleans.

  Use `[links]` (with `/// @docImport` where needed), no `@param` tags, and no spec IDs. `public_member_api_docs`, `comment_references`, and `dart doc --dry-run` enforce it.

**Organization**: Tasks are grouped by user story, so each story can be built and tested as its own increment.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (a different file, with no dependency on an unfinished task)
- **[Story]**: The user story the task belongs to (US1–US7, from spec.md)
- Every task names its exact file paths

## Path Conventions

- All paths are relative to the container repository root.
- Core's code lives in the `core/` git submodule (repository `modular-flutter-app-core`), on branch `003-core-module`. Its layout is in plan.md "Source code: the `core/` submodule": `lib/src/bootstrap/`, `lib/src/console/`, `lib/src/implementations/<capability>/`, `lib/src/l10n/`, and `lib/src/exceptions/`. `test/` mirrors it.
- The Foundations work lives in the `foundations/` submodule, on branch `003-core-module`, released as tag `v0.5.0` (research R23 and R28).
- Core has no example app (FR-077). Its sample micro apps and stand-ins live in `core/test/support/`, and session tests drive Core with their own `StreamController<SessionState>`. Checks that need an app on a device belong to the first host that adopts Core (quickstart "In the first host").
- **Field citations**: data-model.md is the canonical source for field rules, so tasks cite fields instead of repeating them. A citation reads `data-model.md Entity.field`. Entities are data-model.md headings in PascalCase, and multi-word field names are written in lowerCamelCase:

  | Citation entity | data-model.md heading | Fields |
  |-----------------|----------------------|--------|
  | `EnvironmentValues` | Environment Values | `baseUrl`, `callTimeout` |
  | `CoreApiHeader` | API Header | `name`, `value`, `timeLimit` |
  | `CoreInterModuleStubEndpoint` | Stub Endpoint | `url`, `type`, `requiredParameters`, `answer` |
  | `SessionStream` | Session Stream | `sessionChanges`, `signInPath` |
  | `SessionContext` | Session Context | `current`, `changes` |
  | `CrashReport` | Crash Report | `error`, `stackTrace`, `reportingMicroApp`, `reason`, `context`, `routePattern`, `routeMicroApp`, `userIdentifier`, `uncaught` |
  | `Trace` | Trace | `traceName`, `duration`, `status` |
  | `ConsoleLine` | Console Line | `tag`, `callId`, `owner`, `direction`, `details`, `marks` |

  The session's states and transitions are cited as `data-model.md Session state`, and the runtime's as `data-model.md Lifecycle of a CoreRuntime`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Check out both submodules on their work branches, move Foundations to `switchable_state` 0.2.0, and create the `core` package skeleton.

- [X] T001 Initialize the submodule and create the work branches:
  - run `git submodule update --init core`, then `git -C core switch -c 003-core-module`. The `core/` repository holds only a README (research R1);
  - run `git -C foundations switch -c 003-core-module`, starting from `main` at tag `v0.4.0`.
- [X] T002 Move Foundations to `switchable_state` 0.2.0 (FR-088, research R23):
  - in `foundations/pubspec.yaml`, pin `switchable_state: 0.2.0` exactly, and set the dev dependencies `switchable_state_bloc: ^0.2.0` and `switchable_state_riverpod: ^0.2.0`;
  - in `foundations/example/pubspec.yaml`, set `switchable_state_riverpod: ^0.2.0`.

  Leave `version:` alone; T025 sets it.
- [X] T003 Update the pin check in `foundations/test/architecture/dependency_rules_test.dart`. Its Gherkin title and assertion now expect `switchable_state` pinned to exactly `0.2.0`.
- [X] T004 In `foundations/` and `foundations/example/`, run `flutter pub get`, `flutter analyze`, and `flutter test`. Expect 0 issues and every test passing, with no other source change (SC-020). Research R23 recorded 254 Foundations tests and 67 example tests. This depends on T002 and T003.
- [X] T005 Create `core/pubspec.yaml` per plan.md Technical Context and contracts/public-surface.md "Dependencies":
  - `name: core`, `version: 0.1.0`, `publish_to: none`, SDK `^3.13.0`, Flutter `>=3.47.0`, and `flutter: generate: true`;
  - runtime: `flutter`, `flutter_localizations` (SDK), `foundations` (git, the URL from `.gitmodules`, `ref: v0.5.0`), `go_router ^18.1.5`, `dio ^5.11.1`, `shared_preferences ^2.5.6`, `flutter_secure_storage ^11.2.0`, `permission_handler ^13.0.2`, `geolocator ^14.1.2`, `package_info_plus ^10.2.2`, `clock ^1.1.3` (`intl` was removed on 2026-12-07 with Core's texts, research R22);
  - dev: `flutter_test`, `flutter_lints ^6.0.0`, `fake_async ^1.3.3`, `yaml ^3.1.4`, `switchable_state_test ^0.2.0`, `switchable_state_riverpod ^0.2.0`, `switchable_state_bloc ^0.2.0`, and the platform interfaces that the in-memory doubles need (`shared_preferences_platform_interface`, `permission_handler_platform_interface`, `geolocator_platform_interface`, `plugin_platform_interface`).
- [X] T006 [P] Create `core/.gitignore` (`.dart_tool/`, `build/`, `coverage/`, `pubspec_overrides.yaml`), and the git-ignored `core/pubspec_overrides.yaml`, which points `foundations` at `path: ../foundations` until tag `v0.5.0` exists (research R2).
- [X] T007 [P] Create `core/analysis_options.yaml` with Foundations' rules (research R25):
  - include `package:flutter_lints/flutter.yaml`;
  - add `public_member_api_docs`, `comment_references`, `always_declare_return_types`, `prefer_final_fields`, and `avoid_dynamic_calls`;
  - turn on `strict-casts`, `strict-inference`, and `strict-raw-types`.
- [X] T008 [P] Create `core/l10n.yaml` (`arb-dir: lib/l10n`, `output-dir: lib/src/l10n`, `template-arb-file: core_en.arb`, `output-class: CoreLocalizations`, `nullable-getter: false`) and `core/lib/l10n/core_en.arb` with every text Core shows (research R22):
  - the startup exception screen: title, message, the error label, and the retry action;
  - the not-found screen: title, message, and the action back to the start.

  Core has no screen of its own for sign-in, so it has no sign-in texts. *(Superseded on 2026-12-07: the user moved every text to the App Shell. `l10n.yaml`, the ARB file, the generated class, and `intl` are removed from `core/`, research R22.)*
- [X] T009 [P] Create `core/README.md` and `core/CHANGELOG.md` skeletons: the package's purpose in one paragraph, and an "Unreleased" entry that names Foundations 0.5.0. T158 writes the full content.
- [X] T010 Create `core/lib/core.dart`, the public entry point. It has a library doc comment, and `export 'package:foundations/foundations.dart';`. Later tasks add exports as files land (contracts/public-surface.md).
- [X] T011 Run `flutter pub get` and `flutter gen-l10n` in `core/` (`gen-l10n` no longer applies since 2026-12-07, research R22). Confirm three things:
  - `foundations` resolves from `../foundations` through the override, with `switchable_state` 0.2.0;
  - no adapter or vendor package appears among the runtime dependencies;
  - `flutter analyze` reports 0 issues.

  This depends on T004–T010.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The Foundations 0.5.0 release that Core pins (`switchable_state` 0.2.0 and the session context's documentation, with no session types), and Core's skeleton: architecture guardrails, the console printer with masking and scrubbing, the four adapter contracts, the public value types that the configuration references, and the test support every story uses.

**⚠️ CRITICAL**: No user story work starts until this phase is complete.

### Foundations 0.5.0: `switchable_state` 0.2.0 and the session context's documentation (FR-083, FR-088, SC-020)

What Foundations documents for the session is in contracts/session.md "Foundations 0.5.0: no session types". The pull request also carried the earlier session designs, which it removed again (research R3).

- [X] T012 [P] Update the pin check in `foundations/test/architecture/dependency_rules_test.dart` to expect `switchable_state` 0.2.0.
- [X] T013 [P] Move `foundations/pubspec.yaml` to `switchable_state: 0.2.0`, pinned exactly, and its development adapters to `^0.2.0` (FR-088, research R23).
- [X] T014 [P] Move `foundations/example/pubspec.yaml` to `switchable_state_riverpod ^0.2.0`.
- [X] T015 Run `flutter pub get` in `foundations/` and `foundations/example/`, and commit both lock files.
- [X] T016 Run `flutter test` in `foundations/` and `foundations/example/` on 0.2.0. Every test passes with only the pin check from T012 changed, the `switchable_state` adapter suites included (SC-020).
- [X] T017 Rewrite the documentation of `SessionContext` in `foundations/lib/src/capabilities/session_context.dart`, in the house style: Core implements it from the stream of session states that the host connects, and gives the same instance to every micro app; the micro app that owns authentication keeps the tokens and publishes the session as a stream; a session state never holds a token. Change no signature.
- [X] T018 Remove every session type of the earlier designs from `foundations/lib/`, `foundations/test/`, and `foundations/lib/foundations.dart`: the session source and keeper, the session broadcast, the session value with events, and the session owner with its access token, refresh exception, and fresh client factory (research R3 and R28).
- [X] T019 Check that Foundations adds no session types: `foundations/lib/src/session/` doesn't exist, and `foundations/lib/foundations.dart` exports nothing new (research R28).
- [X] T020 Rewrite the "The session" section of `foundations/README.md` with the rules for the auth micro app's team in contracts/session.md "What the auth micro app does".
- [X] T021 In `foundations/README.md`, give the versions this release delivers: `design_system` 0.4.0 and `switchable_state` 0.2.0.
- [X] T022 Add the 0.5.0 entry to `foundations/CHANGELOG.md`. Added: the documentation of `SessionContext`, and the README's "The session" section. Changed: `switchable_state` 0.2.0. Breaking: the migration notes from FR-088 and research R23. No existing declaration changes.
- [X] T023 Set `version: 0.5.0` in `foundations/pubspec.yaml`.
- [X] T024 Check SC-020: `git -C foundations diff --stat v0.4.0 -- lib test example` shows only `session_context.dart` in `lib/`, the pin check in `test/`, and the dependency files in `example/`.
- [X] T025 Check the rewritten documentation against the house style: no spec IDs, `[links]` only to declarations that exist, and no mention of a session type that Foundations doesn't have.
- [X] T026 In `foundations/` and `foundations/example/`, run `flutter analyze`, `dart doc --dry-run`, and `flutter test`. Expect 0 issues and 0 warnings.
- [X] T027 Open a pull request in `foundations/` from `003-core-module` to `main` for `v0.5.0`. Don't merge or tag it yet: T163 does that, once Core's session work (US5) has followed the session context's documented behavior end to end. **Ask the user before committing or pushing.** Until the tag exists, Core keeps building against the override from T006.

### Core skeleton

- [X] T028 [P] Write `core/test/architecture/dependency_rules_test.dart`. It parses `core/pubspec.yaml` with `package:yaml` and asserts:
  - the runtime dependencies are exactly the allow-list in contracts/public-surface.md "Dependencies";
  - `foundations` is a git dependency on a tag (`ref: v0.5.0`), never a branch (FR-002);
  - no `firebase_*` or other vendor SDK, no `switchable_state_*` adapter, no micro app, and no App Shell appears at runtime (FR-004, SC-009).
- [X] T029 [P] Write `core/test/architecture/no_global_state_test.dart`. It fails on any `static` field under `core/lib/` that isn't `const`, and on any top-level `var` or `late` declaration (FR-005).
- [X] T030 [P] Implement `CoreStartupException`, `CoreStartupProblem`, and `CoreStartupProblemType`, with ten types (every type in contracts/bootstrap.md "Startup checks" except `signInPathMissing`, which T142 adds), in `core/lib/src/exceptions/core_startup_exception.dart`. `toString` lists every problem. Later tasks add the checks that produce each type.
- [X] T031 [P] Implement `CoreEndpointRegistrationClosedException` in `core/lib/src/exceptions/core_endpoint_registration_closed_exception.dart`, per contracts/inter-module.md.
- [X] T032 [P] Implement `CoreInvalidEndpointPayloadException` in `core/lib/src/exceptions/core_invalid_endpoint_payload_exception.dart`, per contracts/inter-module.md.
- [X] T033 [P] Write `core/test/console/core_credential_masker_test.dart`, covering every rule in contracts/console-lines.md "Masking":
  - the credential headers and every API header name print as `***`;
  - the default body fields are masked, case-insensitively, in nested maps, in lists, and in form-encoded bodies, plus extra `sensitiveBodyFields`;
  - JWT-shaped strings are masked wherever they appear;
  - the bodies of `sensitivePaths` print as `<hidden>`.
- [X] T034 [P] Write `core/test/console/core_quoted_input_scrubber_test.dart`, per research R8:
  - a `FormatException` keeps its type and message, and loses its `source` and `offset`;
  - an `ArgumentError` loses its `invalidValue`;
  - other errors pass unchanged;
  - the `CoreScrubbedErrorException`'s `toString` is the scrubbed text, and the original stack trace is kept.
- [X] T035 [P] Write `core/test/console/core_console_test.dart`, against the grammar in contracts/console-lines.md:
  - a record has a tag, an optional call id, an owner (a micro app id or `host`), an optional direction, details, marks, and continuation lines indented by 4 spaces;
  - a body longer than `maxBodyLength` ends in `… (+N chars)`;
  - each record is exactly one `printer` call;
  - a silenced topic prints nothing;
  - with the release flag set and the production environment, nothing prints;
  - call ids are unique within one console.

  Cite data-model.md `ConsoleLine.tag`, `ConsoleLine.callId`, `ConsoleLine.owner`, `ConsoleLine.direction`, `ConsoleLine.details`, and `ConsoleLine.marks`.
- [X] T036 *(Superseded on 2026-12-09 by T186, research R31.)* Implement `CoreConsoleTopic` and `CoreConsoleOptions`, with their defaults, in `core/lib/src/console/core_console_topic.dart` and `core/lib/src/console/core_console_options.dart`, per contracts/console-lines.md "Options".
- [X] T037 [P] Implement `CoreCredentialMasker`, a class of static methods, in `core/lib/src/console/core_credential_masker.dart`. T033 must pass.
- [X] T038 [P] Implement `CoreQuotedInputScrubber`, a class of static methods, in `core/lib/src/console/core_quoted_input_scrubber.dart`, and the `CoreScrubbedErrorException` it returns in `core/lib/src/exceptions/core_scrubbed_error_exception.dart`, which isn't exported. It implements `Exception`, its `toString` is the scrubbed text and starts with the original error's type name, and it keeps the original stack trace. T034 must pass.
- [X] T039 Implement the record builder `CoreConsoleLine` in `core/lib/src/console/core_console_line.dart`, and the per-bootstrap sink `CoreConsole` in `core/lib/src/console/core_console.dart`.
  - The sink prints through `CoreConsoleOptions.printer`, or `debugPrint` by default.
  - It drops silenced topics, and prints nothing when the release flag is set and the environment is production.
  - It hands out call ids, and masks every record (FR-020, research R7).

  Cite data-model.md `ConsoleLine.tag`, `ConsoleLine.callId`, `ConsoleLine.owner`, `ConsoleLine.direction`, `ConsoleLine.details`, and `ConsoleLine.marks`. T035 must pass. This depends on T036–T038.
- [X] T040 [P] Write `core/test/implementations/telemetry/core_example_feature_flags_test.dart`: *(Superseded on 2026-12-07 by T170–T174, research R29.)*
  - `valueOf` returns the configured value, or `null` when the key is missing or holds another type;
  - `set` emits a `CoreFeatureFlagChange` with the old and new values;
  - `remove` emits a change, and reads fall back again.
- [X] T041 Implement the adapter value types in `core/lib/src/adapters/`, per contracts/telemetry.md: *(Superseded on 2026-12-07 by T170–T174, research R29.)*
  - `CoreAdapterContext` in `core_adapter_context.dart`;
  - `CoreScreen` in `core_screen.dart`;
  - `CoreUncaughtError` and `CoreUncaughtErrorSource` in `core_uncaught_error.dart`;
  - `CoreFeatureFlagChange` in `core_feature_flag_change.dart`.
- [X] T042 *(Superseded on 2026-12-07 by T170–T174, research R29.)* Implement the four adapter contracts, each with its full house-style dartdoc and its rules (FR-063, FR-072), per contracts/telemetry.md "The four contracts":
  - `CoreAnalyticsAdapter` in `core/lib/src/adapters/core_analytics_adapter.dart`;
  - `CoreCrashReportingAdapter` in `core/lib/src/adapters/core_crash_reporting_adapter.dart`;
  - `CoreLoggingAdapter` in `core/lib/src/adapters/core_logging_adapter.dart`;
  - `CoreFeatureFlagsAdapter` in `core/lib/src/adapters/core_feature_flags_adapter.dart`.

  This depends on T041.
- [X] T043 *(Superseded on 2026-12-07 by T170–T174, research R29.)* Implement `CoreExampleFeatureFlags` in `core/lib/src/adapters/core_example_feature_flags.dart` (FR-024, research R20). T040 must pass. This depends on T042.
- [X] T044 [P] Implement `CoreEnvironmentValues` in `core/lib/src/bootstrap/core_environment_values.dart`, per contracts/bootstrap.md. Cite data-model.md `EnvironmentValues.baseUrl` and `EnvironmentValues.callTimeout`.
- [X] T045 [P] Implement `CoreOverrides` in `core/lib/src/bootstrap/core_overrides.dart`, per contracts/bootstrap.md "`CoreOverrides`". *Superseded on 2026-12-09 by T179*: `CoreOverrides` is removed.
- [X] T046 [P] Implement the `CoreApiHeader` value in `core/lib/src/implementations/api/core_api_header.dart`, per contracts/api-client.md "API headers". Cite data-model.md `CoreApiHeader.name`, `CoreApiHeader.value`, and `CoreApiHeader.timeLimit`. US5 adds its behavior.
- [X] T047 [P] Write `core/test/implementations/inter_module/core_inter_module_stub_endpoint_test.dart`. `CoreInterModuleStubDataEndpoint.fixed` and `.computed`, and `CoreInterModuleStubWidgetEndpoint.fixed` and `.computed`, answer through their provider interfaces with their declared `requiredParameters`. Cite data-model.md `CoreInterModuleStubEndpoint.url`, `CoreInterModuleStubEndpoint.type`, `CoreInterModuleStubEndpoint.requiredParameters`, and `CoreInterModuleStubEndpoint.answer`.
- [X] T048 [P] Implement the sealed `CoreInterModuleStubEndpoint`, `CoreInterModuleStubDataEndpoint`, and `CoreInterModuleStubWidgetEndpoint` in `core/lib/src/implementations/inter_module/core_inter_module_stub_endpoint.dart`, per contracts/inter-module.md "Stub endpoints". Cite data-model.md `CoreInterModuleStubEndpoint.url`, `CoreInterModuleStubEndpoint.type`, `CoreInterModuleStubEndpoint.requiredParameters`, and `CoreInterModuleStubEndpoint.answer`. T047 must pass. US3 registers stubs and marks their records.
- [X] T049 [P] Implement the public `CoreCollectionSwitch` in `core/lib/src/implementations/telemetry/core_collection_switch.dart`, per contracts/telemetry.md "Collection switch". `enabled` and `set` forward to an internal binding that the runtime installs. Before that, `set` throws a `StateError` that says the switch works once `CoreBootstrap.run` has returned. T155 implements the binding, which gates Core's per-micro-app wrappers. *Removed on 2026-12-09*: Core has no collection switch, and the file is deleted (FR-069 removed).
- [X] T050 [P] Define `CoreStartupExceptionBuilder` and `CoreNotFoundBuilder` in `core/lib/src/bootstrap/core_builders.dart`, per contracts/bootstrap.md "Startup exception screen".
- [X] T051 [P] Write `core/test/support/platform_fakes.dart`: a `PlatformFakes` class whose static `install` and `reset` methods set up in-memory doubles (research R24):
  - `InMemorySharedPreferencesAsync`;
  - `FlutterSecureStorage.setMockInitialValues`;
  - `PackageInfo.setMockInitialValues`;
  - fakes of `PermissionHandlerPlatform` and `GeolocatorPlatform` with settable answers;
  - a switch that makes each store or plugin fail.
- [X] T052 [P] Write `core/test/support/loopback_server.dart`: an in-process `HttpServer` on the loopback address.
  - For each path, it scripts the status, body, content type, delay, or a dropped connection.
  - It records every request: method, path, headers, and body.
- [X] T053 [P] *(Superseded on 2026-12-07 by T170–T174, research R29.)* Write `core/test/support/recording_adapters.dart`: recording implementations of the four adapter contracts.
  - Each records every call, in order, with its arguments.
  - Each can be set to throw from `start` or from any method.
- [X] T054 *(Superseded on 2026-12-09 by T187, research R31.)* Write `core/test/support/console_capture.dart`: a `ConsoleCapture` class that collects the records given to `CoreConsoleOptions.printer` and the lines that reach the guarded zone's `print` hook, so tests can count both.
- [X] T055 [P] Write the sample micro apps `core/test/support/sample_micro_apps/accounts_sample.dart` and `core/test/support/sample_micro_apps/transfers_sample.dart`.
  - Routes: `/accounts`, `/accounts/details/:accountId`, an account picker that pops a result map, a route group with a `StateScope.group`, a route that needs sign-in, and a full-screen dialog.
  - Endpoints: the data endpoint `/accounts/v1/balances` with `requiredParameters: {'accountId'}`, and one widget endpoint.
  - Stored keys: `accounts.last_viewed` (general), one secure key, and `transfers.draft`.
  - Each `initialize` records its context. Helpers trigger each type of call: an analytics event, a screen view, a handled error, a log entry, a flag read, a backend call, and an inter-module call.
- [X] T056 [P] Keep the session out of `core/test/support/`: there is no sample session owner, and the earlier `sample_session_owner.dart` is deleted. Session tests create their own `StreamController<SessionState>`, which stands in for the auth micro app (research R24 and R28).
- [X] T057 Export the public types landed so far from `core/lib/core.dart`: the three exception files, `CoreConsoleOptions`, `CoreConsoleTopic`, the adapter contracts and value types (removed by T173), `CoreExampleFeatureFlags`, `CoreEnvironmentValues`, `CoreOverrides`, `CoreApiHeader`, the stub types, `CoreCollectionSwitch` (removed on 2026-12-09), and the builder typedefs (contracts/public-surface.md). `flutter analyze` reports 0 issues, and T028, T029, T033–T035, T040, and T047 pass.

**Checkpoint**: Foundations 0.5.0 is ready, and Core has its guardrails, its printer, and its public value types. Story work can begin.

---

## Phase 3: User Story 1 - Start the App Shell or a micro app example with the same Core bootstrap (Priority: P1) 🎯 MVP

**Goal**: `CoreBootstrap.run` starts any host.
- It guards startup in one zone, and checks the configuration.
- It uses the host's implementations of the Foundations cross-cutting contracts, or Core's console defaults.
- It gives each micro app its own context, with a working implementation of every Foundations contract.
- It shows the initial location under the root state scope, the brand, and the localizations.
- It prints the startup summary, shows an exception screen with retry, and tears down cleanly.

The capability implementations here follow the Foundations contracts. Later stories add the spec's own rules on top: console records (US2), Core's inter-module rules and stubs (US3), the sign-in guard (US4), the session context built from the host's stream (US5), the reinstall wipe and the permissions stand-in (US6), and error capture and consent (US7).

**Independent Test**: In `core/`, run `flutter test test/bootstrap test/sample_hosts test/state_management test/implementations`. This covers quickstart V3 and V11.

### Tests for User Story 1 ⚠️

- [X] T058 [P] [US1] Write `core/test/implementations/inter_module/inter_module_conformance_test.dart`. It runs every case of Foundations' `InterModuleConformance.cases` (C01–C17), each against a fresh registry and facade (FR-035, SC-007).
- [X] T059 [P] [US1] Write `core/test/implementations/api/core_api_request_sender_test.dart`, against the loopback server:
  - every row of contracts/api-client.md "Exception classification", and the client never throws (FR-051);
  - an invalid request returns `invalidRequest` with no network call (P1);
  - addresses resolve under the base address's path (P2, FR-050). Cite data-model.md `EnvironmentValues.baseUrl`;
  - the whole-call timer returns `timeout` (FR-052). Cite data-model.md `EnvironmentValues.callTimeout`;
  - JSON, text, empty, and undecodable bodies decode as the contract says, form-encoded bodies are sent, and repeated response headers are joined.
- [X] T060 [P] [US1] Write `core/test/implementations/session/core_session_context_test.dart`, for Core's session context, with a test `StreamController<SessionState>` (data-model.md Session state, rules S1, S2, S4, and S6 in contracts/session.md):
  - `current` starts as `Unauthenticated()`;
  - each state from the stream that differs from `current` replaces it and goes out on `changes` once, in order;
  - a state equal to `current` is skipped (SC-023);
  - `changes` is a broadcast stream that doesn't replay earlier states to a new listener;
  - disposing it cancels its subscription and closes `changes`.

  Cite data-model.md `SessionStream.sessionChanges`, `SessionContext.current`, and `SessionContext.changes`.
- [X] T061 [P] [US1] Write `core/test/implementations/storage/core_scoped_stores_test.dart`, with `PlatformFakes` (FR-059, FR-009):
  - each micro app's general and secure stores accept only its declared keys. Any other key gives `undeclaredKey`, and nothing is read or written (US6 scenario 2, SC-011);
  - values persist across a new store on the same backing fakes (US6 scenario 1);
  - platform exceptions map onto `unavailable`, `unreadable`, `unwritable`, and `undeletable` (US6 scenario 3);
  - a micro app that claims `core.install_id` fails the container's check (FR-010).
- [X] T062 [P] [US1] Write `core/test/implementations/permissions/core_platform_permissions_test.dart`, with `PlatformFakes` and `debugDefaultTargetPlatformOverride` (FR-060, US6 scenario 4):
  - every row of contracts/device-and-storage.md "Device permissions" maps as the table says on iOS and on Android, and an `unsupported` row never calls the plugin;
  - `status` never prompts, and `request` returns the current status when the system won't prompt;
  - statuses map one to one;
  - `serviceStatus` reads location through geolocator, and Bluetooth and phone through the plugin. Every other permission is `notApplicable`;
  - location asks for while-in-use access before `always`, and handles precise and approximate accuracy;
  - `openAppSettings` goes through the plugin.
- [X] T063 [P] [US1] Write `core/test/implementations/app_info/core_platform_app_info_test.dart`: the name, version, and build number come from the platform, and the environment from the configuration. When the platform can't answer, the three fields are empty strings, and Core logs a warning (FR-062, US6 scenario 6).
- [X] T064 [P] [US1] Write `core/test/implementations/routing/core_navigator_test.dart`. It ports every group of `foundations/test/routing/reference_router_test.dart`, except "Given a signed-out user", which US4 ports. The groups run against Core's router builder and navigator with the sample micro apps (FR-040–FR-043, FR-046, FR-049):
  - path and query parameters merge into one map, and the body comes separately;
  - results come back as `RouteCompleted` or `RouteCancelled`;
  - every screen that `go`, `replace`, or `popUntil` closes completes its opener with `RouteCancelled`;
  - `RouteNotFoundException` is returned for an unknown path and for `popUntil`;
  - routes present as full-screen dialogs where declared;
  - a group's state stays alive inside the group, and is released when the user leaves it;
  - the host's routes come first;
  - the app opens at the initial location.
- [X] T065 [P] [US1] *(Superseded on 2026-12-07 by T170–T174, research R29.)* Write `core/test/implementations/telemetry/telemetry_services_test.dart`, with recording adapters:
  - each micro app's analytics, crash reporter, logger, and flags facades hand every call to the host's adapter with the calling micro app's id;
  - a flag read never waits, and returns the adapter's value, or the flag's default when the adapter has none or one of another type;
  - the adapter's `changes` notify flag listeners;
  - with no adapter passed, every call completes normally (FR-011, FR-071).
- [X] T066 [P] [US1] Write `core/test/bootstrap/core_bootstrap_test.dart`, starting the sample micro apps with `tester.pumpWidget` as the runner:
  - the runner is called once, and the initial location is shown;
  - each micro app's `initialize` receives its own context, with every contract supplied, in initialization order (US1 scenario 1);
  - `run` returns a `CoreRuntime` and never throws;
  - the binding is initialized inside Core's zone.
- [X] T067 [P] [US1] Write `core/test/bootstrap/startup_checks_test.dart` (FR-013, FR-016):
  - a missing entry for the environment stops startup with `missingEnvironmentValues`, which names it (US1 scenario 4);
  - a base address that isn't an absolute http or https address stops startup with `invalidBaseUrl`, which names the environment;
  - every problem found appears in one `CoreStartupException`;
  - the container's own problems pass through unchanged: a duplicate id, a duplicate stored key, or a route that breaks the rules;
  - a duplicate endpoint gives `DuplicateEndpointException` (US1 scenario 3);
  - each exception is handed to the recording crash reporter, scrubbed, before startup stops (research R4 step 4). It also reaches `onStartupException`, and the exception screen is passed to the runner.
- [X] T068 [P] [US1] *(Superseded on 2026-12-07 by T170–T174, research R29.)* Write `core/test/bootstrap/adapter_start_test.dart`, with recording adapters and `PlatformFakes` (FR-064):
  - the host's adapters start in step 3, crash reporting first and the other three in parallel. Before them, Core reads only the app information. The install marker, the subscription to the session stream, and every micro app come after them;
  - each `start` receives a `CoreAdapterContext` with the environment, the app information, the release flag, and the stored collection choice;
  - an adapter whose `start` throws stops startup with `implementationStartFailed`, which names its `description`, after the adapters that did start are disposed;
  - a concern with no adapter uses Core's console implementation, which needs no start.
- [X] T069 [P] [US1] Write `core/test/bootstrap/startup_exception_test.dart` (FR-017, US1 scenario 5):
  - a failing `initialize` reaches the recording crash reporter with the micro app's id;
  - the host's `onStartupException` receives the exception;
  - outside a release build, the host's `startupExceptionBuilder` gets the error's type and scrubbed message as `details`. With the release flag set, it gets `null`;
  - the exception screen gets the host's localization delegates, theme, and brand;
  - retry tears down, starts again on a fresh runtime in the same zone, and passes the new app to the runner;
  - Core passes the runner the host's screen, and shows no text of its own.
- [X] T070 [P] [US1] Write `core/test/bootstrap/startup_summary_test.dart`, per contracts/bootstrap.md "Startup summary" (FR-015, US1 scenario 7):
  - outside a release build, the summary prints once, after the router is built, and lists the environment, each capability's implementation (`console (default)`, the host implementation's type name, or an override), and the micro apps in order;
  - a warning prints when production runs without the host's analytics or crash reporting implementation;
  - with the release flag set, nothing prints.
- [X] T071 [P] [US1] Write `core/test/bootstrap/overrides_test.dart`: each `CoreOverrides` entry replaces only its own capability (US1 scenario 6, SC-010), and stores built over a custom backing store still accept only each micro app's declared keys. *Superseded on 2026-12-09 by T182*: `host_type_test.dart` replaces it.
- [X] T072 [P] [US1] Write `core/test/bootstrap/core_app_test.dart`, per contracts/bootstrap.md "The widget tree once running" (FR-018, US1 scenario 8):
  - the root `StateScope` uses the host's adapter, and a micro app's state lives under it;
  - `DsBrandScope` shows the host's brand, or the white label when the host gives none;
  - a new brand value shows on the next frame, without a restart;
  - theme animation is off;
  - the localization delegates are the host's first (Core's included), then Material, Cupertino, and Widgets, with the configured `supportedLocales`.
- [X] T073 [P] [US1] Write `core/test/bootstrap/teardown_test.dart` (FR-005, FR-019, US1 scenario 9):
  - `dispose` runs the micro apps' teardown in reverse order, and a failing one is reported while the rest still run;
  - then Core releases its own resources, and disposes its own defaults, never the host's implementations;
  - calling `dispose` again does nothing;
  - a second `run` starts with nothing left from the first;
  - two runtimes in one test share no registries, sessions, stores, or console settings (T147 covers Flutter's error hooks).
- [X] T074 [P] [US1] Write `core/test/bootstrap/slow_initialize_test.dart`, with `fake_async`. Outside a release build, Core logs a warning that names the micro app whose `initialize` is still running after 10 seconds, and it sets no time limit (research R4).
- [X] T075 [P] [US1] Write `core/test/state_management/adapter_conformance_test.dart`. It runs the `switchable_state_test` 0.2 suite against `CubitStateAdapter` from `switchable_state_bloc`, and against `RiverpodStateAdapter` from `switchable_state_riverpod` with `pausesHiddenWatchers: true` (FR-073, FR-088, SC-014).
- [X] T076 [P] [US1] Write `core/test/sample_hosts/sample_hosts_test.dart` (FR-077, US1 scenario 2):
  - `console_host.SampleStartup` (console defaults) and `own_host.SampleStartup` (recording implementations) both reach the first screen, and give every micro app a complete context;
  - with the host's implementations, analytics, handled errors, log entries, and flag reads reach them with the micro app's id.

### Implementation for User Story 1

- [X] T077 [P] [US1] Implement the registries and the per-caller facade in `core/lib/src/implementations/inter_module/core_inter_module_registry.dart` and `core/lib/src/implementations/inter_module/core_inter_module_facade.dart`, per Foundations' contract and contracts/inter-module.md "Shape" (FR-031, FR-032, FR-034, FR-038):
  - separate data and widget registries, keyed by address, each with its owner;
  - a duplicate registration throws `DuplicateEndpointException`;
  - dispatch returns 404, then 400 without calling the provider, then calls the provider. A throw gives 500 with no details;
  - `isRegistered` never calls a provider.

  US3 adds closing, owner reporting, traces, the payload check, and stubs. T058 must pass.
- [X] T078 [P] [US1] Implement the HTTP client in `core/lib/src/implementations/api/`, per contracts/api-client.md:
  - `core_api_transport.dart`: a bare `Dio` with no interceptors. `LogInterceptor` is never added (FR-085);
  - `core_api_exception_classifier.dart`;
  - `core_api_request_sender.dart`: steps P1, P2, P5, and P6, with decoding and form-encoded bodies;
  - `core_api_client.dart`: the `ApiClient` that micro apps get, with its shortcuts.

  Cite data-model.md `EnvironmentValues.baseUrl` and `EnvironmentValues.callTimeout`. US2 adds P8, and US5 adds P3, P4, and P7. T059 must pass.
- [X] T079 [P] [US1] Implement `CoreSessionContext` in `core/lib/src/implementations/session/core_session_context.dart`, per contracts/session.md and data-model.md Session state: it implements `SessionContext` from a `Stream<SessionState>`, starts signed out, skips equal states, and sends the others on a broadcast `changes`. It keeps no token. Cite data-model.md `SessionStream.sessionChanges`, `SessionContext.current`, and `SessionContext.changes`. US5 adds stream errors, the wait for the first state, and the records. T060 must pass.
- [X] T080 [P] [US1] Implement storage in `core/lib/src/implementations/storage/`, per contracts/device-and-storage.md "Stores":
  - `core_platform_key_value_store.dart`: `SharedPreferencesAsync`;
  - `core_platform_secure_key_value_store.dart`: `FlutterSecureStorage`, with `KeychainAccessibility.first_unlock_this_device` on iOS and `resetOnError: true` on Android;
  - `core_scoped_key_value_store.dart` and `scoped_secure_key_value_store.dart`: one per micro app, limited to its declared keys, with exceptions mapped onto Foundations' types.

  T061 must pass.
- [X] T081 [P] [US1] Implement device permissions in `core/lib/src/implementations/permissions/core_permission_support_table.dart` and `core/lib/src/implementations/permissions/core_platform_device_permissions.dart` (FR-060, research R16):
  - an exhaustive `switch` over `DevicePermission` with no default branch;
  - the support table from contracts/device-and-storage.md;
  - `permission_handler` and `geolocator` carry the calls.

  Check every row against `permission_handler` 13.0.2's platform notes, including whether it has `accessLocalNetwork`, and fix the table and contracts/device-and-storage.md where the plugin differs. T062 must pass.
- [X] T082 [P] [US1] Implement `CorePlatformAppInfo` in `core/lib/src/implementations/app_info/core_platform_app_info.dart` (FR-062, research R17). T063 must pass.
- [X] T083 [P] [US1] Implement the router builder in `core/lib/src/implementations/routing/core_router_builder.dart`, per contracts/routing.md "Building the router", starting from `foundations/example/lib/host/example_go_routes.dart` (research R13):
  - `MaterialPage`s with merged parameters and the body from `state.extra`;
  - `fullscreenDialog` set from each route's presentation;
  - `ShellRoute` for groups;
  - the host's routes first;
  - `initialLocation`, `debugLogDiagnostics: false`, and an `errorBuilder` that shows the not-found screen.
- [X] T084 [P] [US1] *Withdrawn on 2026-12-07*: Core has no not-found screen. The host's required `notFoundBuilder` gives it (FR-047, research R22).
- [X] T085 [US1] Implement the navigator in `core/lib/src/implementations/routing/core_navigator.dart`, per contracts/routing.md "Navigator", starting from `foundations/example/lib/host/example_navigator.dart`:
  - one facade per micro app over one router;
  - the outcomes table;
  - the stack is read from `routerDelegate.currentConfiguration`, never copied;
  - pushed screens complete through their `ImperativeRouteMatch` completers.

  T064 must pass. This depends on T083 and T084.
- [X] T086 [P] [US1] *(Superseded on 2026-12-07 by T170–T174, research R29.)* Implement the telemetry services and the per-micro-app facades in `core/lib/src/implementations/telemetry/` (FR-011, FR-071, research R6):
  - the shared services `analytics_service.dart`, `crash_reporting_service.dart`, `logging_service.dart`, and `feature_flags_service.dart`. Each hands calls to the host's adapter, if one was passed, and otherwise to Core's console implementation;
  - the facades, in one file `core_telemetry_facades.dart`, which implement Foundations' `Analytics`, `CrashReporter`, `AppLogger`, and `FeatureFlags`, each bound to one micro app's id;
  - flag reads never wait, and fall back to the flag's default.

  US2 adds the console records, and US7 adds error capture and exception isolation. T065 must pass.
- [X] T087 [US1] Implement `CoreConfiguration` in `core/lib/src/bootstrap/core_configuration.dart`, with every field and rule in contracts/bootstrap.md "`CoreConfiguration`" and its full house-style dartdoc.
- [X] T088 [US1] *Withdrawn on 2026-12-07*: Core has no texts, so no `CoreLocalizations` (research R22).
- [X] T089 [US1] Implement the guarded zone in `core/lib/src/bootstrap/core_guarded_zone.dart` (FR-064, research R18):
  - one `runZonedGuarded` zone per `run`, created first;
  - `WidgetsFlutterBinding.ensureInitialized()` and the runner are called inside it;
  - `run`'s future completes through a completer created outside the zone;
  - the zone's handler hands uncaught errors to the crash reporting service;
  - the `print` hook passes lines through.

  US2 adds the production drop, and US7 adds Flutter's error hooks.
- [X] T090 [US1] Implement the I/O-free configuration check in `core/lib/src/bootstrap/core_startup_checks.dart`. It collects problems into one `CoreStartupException` (FR-016). This task adds `missingEnvironmentValues` and `invalidBaseUrl`. Cite data-model.md `EnvironmentValues.baseUrl`. US3, US5, and US6 add the checks for stubs, API headers, the sign-in path, and the stand-ins.
- [X] T091 [US1] Implement the context factory in `core/lib/src/bootstrap/core_context_factory.dart` (FR-001, FR-009, FR-010, FR-012):
  - one `MicroAppContext` per micro app. Communication, the API client, analytics, logging, flags, the navigator, the session, permissions, and app information are shared. Crash reporting and both stores are built per micro app;
  - each `CoreOverrides` entry replaces its capability *(superseded on 2026-12-09 by T181: the factory reads the staged overrides, and takes 2 parameters instead of 13)*;
  - Core's declarations join the host's: the stored key `core.install_id`, and no localization delegate.
- [X] T092 [US1] Implement the app widget in `core/lib/src/bootstrap/core_app.dart`, per contracts/bootstrap.md "The widget tree once running" (FR-018): `StateScope`, a brand listener, `DsBrandScope`, and `MaterialApp.router` with light and dark `DsTheme`s, `AnimationStyle.noAnimation`, the delegates, and `supportedLocales`. Load the Flutter UI skill first.
- [X] T093 [US1] Implement the exception-screen app in `core/lib/src/bootstrap/core_startup_exception_app.dart`, per contracts/bootstrap.md "Startup exception screen" (FR-017): a `MaterialApp` with the host's localization delegates, `supportedLocales`, light and dark `DsTheme`s, and brand, whose only screen is the host's `startupExceptionBuilder`. Pass `details` (the error's type and scrubbed message) outside a release build and `null` with the release flag set, and the retry action. Core shows no text of its own. Load the Flutter UI skill first.
- [X] T094 [US1] Implement the startup summary in `core/lib/src/bootstrap/core_startup_summary.dart`, per contracts/bootstrap.md "Startup summary" and data-model.md Startup Summary (FR-015). It prints under the `startup` tag, with both warnings.
- [X] T095 [US1] Implement the startup sequence in `core/lib/src/bootstrap/core_startup.dart`, and the runtime in `core/lib/src/bootstrap/core_runtime.dart`. The startup takes an `isReleaseBuild` parameter, so tests can set the release flag.
  - Steps 1–10 of research R4. Step 5 is left for US6, and step 6 for US5.
  - Step 3: read the app information. *(Reworked on 2026-12-07 by T172: Core starts no implementation.)*
  - Step 8: `ModularAppContainer.bootstrap` with the context factory. Core repeats none of the container's checks (FR-008).
  - Step 10: build the router and the app, print the summary, and call the runner.
  - The exception path: report the exception, tear down, call `onStartupException`, pass the exception screen, and retry in the same zone.
  - The 10-second warning for a slow `initialize`.
  - The runtime's states (data-model.md Lifecycle of a CoreRuntime) and `dispose`, per contracts/bootstrap.md "Teardown".
- [X] T096 [US1] Implement `CoreBootstrap` in `core/lib/src/bootstrap/core_bootstrap.dart`, per contracts/bootstrap.md, with its full house-style dartdoc (FR-007). `run` calls the startup with `kReleaseMode`, and never throws. Export `CoreBootstrap`, `CoreRuntime`, and `CoreConfiguration` from `core/lib/core.dart`.
- [X] T097 [US1] Write `core/test/support/sample_startup.dart` and `core/test/support/sample_startup_with_adapters.dart` (renamed by T174) (SC-001, SC-002). Each defines `abstract final class SampleStartup` with one static method, `run(runner, {microApps})`, which calls `CoreBootstrap.run` with the sample micro apps and no session stream, as a micro app example without sign-in would. Both files use the same class name, so the diff in quickstart V3 shows only added lines. Tests import them with the prefixes `console_host` and `adapters_host`.
  - The first passes no adapter, and has at most 30 non-blank lines.
  - The second only adds the import of the recording adapters, a required `adapters` parameter, and the four entries `analytics:`, `crashReporting:`, `logging:`, and `featureFlags:`.
- [X] T098 [US1] Run `flutter analyze` and `flutter test test/bootstrap test/sample_hosts test/state_management test/implementations` in `core/`. T058–T076 must pass.

### Rework after research R29 (user, 2026-12-07)

The user replaced the adapter contracts with the Foundations contracts themselves. These tasks replace T040–T043, T053, T065, T068, and T086, and part of T095 and T097.

- [X] T170 [US1] Write Core's defaults in one file, `core/lib/src/implementations/telemetry/core_console_telemetry.dart`, with no part files (joined on 2026-12-09), per contracts/telemetry.md "Core's defaults" (FR-011, FR-021–FR-024):
  - `CoreConsoleAnalytics implements Analytics`, `CoreConsoleCrashReporter implements CrashReporter`, and `CoreConsoleAppLogger implements AppLogger` print their record, named after `micro_app_id`, and send nothing;
  - `CoreExampleFeatureFlags implements FeatureFlags` holds values set in code; `set` and `remove` print the change and notify `changes`, and a fallback prints once per key;
  - `CoreTelemetryKeys` holds `micro_app_id`, `route`, and `uncaught`;
  - the internal `CoreConsoleTelemetryBinder` binds Core's console to a default, which otherwise prints through `debugPrint`.
- [X] T171 [US1] Write the per-micro-app wrappers in `core/lib/src/implementations/telemetry/micro_app_telemetry.dart`: each adds `micro_app_id` and catches the implementation's exceptions; a failing flag read gives the default. Delete `lib/src/adapters/`, the four `*_service.dart` files, and `core_telemetry_facades.dart`, and wire the wrappers into `core/lib/src/bootstrap/core_context_factory.dart`.
- [X] T172 [US1] Type `CoreConfiguration`'s `analytics`, `crashReporter`, `logger`, and `featureFlags` by the Foundations contracts, in the constructor and `copyWith`. Add `core/lib/src/bootstrap/core_telemetry.dart`, which picks the host's implementation or Core's default, binds the console, names each in the summary, and disposes only Core's defaults. In `core_startup.dart`, drop the adapter starts and `implementationStartFailed`, and send uncaught errors, startup exceptions, and failed disposals to the crash reporter in use through `recordError`.
- [X] T173 [US1] Export `core_console_telemetry.dart` from `core/lib/core.dart`, without the binder, and remove the adapter exports.
- [X] T174 [US1] Replace `recording_adapters.dart` with `core/test/support/recording_telemetry.dart`, recording implementations of the four Foundations contracts, and rename `sample_startup_with_adapters.dart` to `sample_startup_with_implementations.dart`, whose entries are `analytics:`, `crashReporter:`, `logger:`, and `featureFlags:`. Write `core/test/implementations/telemetry/core_console_telemetry_test.dart` and rewrite `core_example_feature_flags_test.dart`. Delete `adapter_start_test.dart` and `telemetry_services_test.dart`, and move the startup, summary, exception, teardown, and sample host tests to the new types. `flutter analyze` and `dart doc --dry-run` report 0 issues, and every test passes.

### Rework after research R30 (user, 2026-12-09)

The user replaced passing the context to `initialize` with one injector, `Injector.I`, taken from their earlier package. These tasks replace T045 and T071, and the overrides bullet of T091. Foundations first, then Core.

- [X] T175 [US1] In `foundations/lib/src/injection/injector_abstraction.dart`, take the injector abstraction of the user's earlier package as it is: `InjectorAbstraction`, `FactoryFunc`, `FactoryFuncAsync`, `DisposingFunc`, and `typedef Injector = InjectorImpl`. Change only what the analyzer and `dart doc` need: unresolvable doc references become backticks, and the declarations gain house-style summaries. In `foundations/lib/src/injection/injector_impl.dart`, adapt the earlier package's wrapper as `InjectorImpl`: it holds the implementation a host installs (`install`, `I`, `instance`, `isInstalled`), delegates every call to it, and returns an `InjectorInstallation` whose `uninstall` empties the slot. Add `foundations/lib/src/exceptions/injector_not_installed_exception.dart` and `injector_already_installed_exception.dart`, and export all of them (FR-091; contracts/dependency-injection.md "Foundations: `Injector.I`").
- [X] T176 [US1] In `foundations/lib/src/micro_app/`, add `MicroAppContext.registerIn` and `copyWith`, make `MicroApp.initialize()` take no parameters, and have `ModularAppContainer.bootstrap` register each context under its micro app's id before that micro app's `initialize` (FR-092, FR-094).
- [X] T177 [P] [US1] Write Foundations' tests: `foundations/test/support/reference_injector.dart` (the earlier package's get_it implementation over `GetIt.asNewInstance()`, with `instanceName` honored by `isRegistered` and `unregister`), `test/injection/injector_impl_test.dart`, `test/injection/reference_injector_test.dart`, the `registerIn` and `copyWith` cases in `test/micro_app/micro_app_context_test.dart`, and the registration and missing-injector cases in `test/micro_app/modular_app_container_test.dart`. Add `get_it` `^9.3.0` as a development dependency, migrate the fakes and sample micro apps to `initialize()`, and allow exactly `InjectorImpl._shared` in `test/architecture/no_global_state_test.dart`.
- [X] T178 [US1] Migrate `foundations/example/`: `lib/host/example_injector.dart` implements the injector over get_it, the example host installs it, or resets the installed one, before bootstrap, and `home.dart`, `transfers.dart`, and `cards.dart` read their context and capabilities from `Injector.I`. Update `foundations/README.md`, `CHANGELOG.md` 0.5.0 (Added, Changed, and Breaking, with migration steps), and `CLAUDE.md`'s global-state rule.
- [X] T179 [US1] Add `CoreHostType` in `core/lib/src/bootstrap/core_host_type.dart` and `CoreInjectorOverrides` in `core/lib/src/bootstrap/core_injector_overrides.dart`, with full house-style dartdoc. Make `CoreConfiguration.hostType` required, type `overrides` as `CoreInjectorOverrides?`, add `hostType` to `copyWith`, delete `core_overrides.dart`, and export the two new files from `core/lib/core.dart` (FR-012, FR-093). Add `get_it` `^9.3.0` to `core/pubspec.yaml`.
- [X] T180 [US1] Implement `CoreInjector` in `core/lib/src/injection/core_injector.dart`, per contracts/dependency-injection.md "`CoreInjector`" and "Host type": its own `GetIt.asNewInstance()`, `null` from `get` when nothing is registered or creation throws, locked context types with one warning in the App Shell, `registerSingleton` with `override` keeping both lookups in agreement in an example, stores under a micro app's id wrapped with its declared keys, `reset` that keeps every context and capability, and `close` (FR-091–FR-093).
- [X] T181 [US1] Rework `core/lib/src/bootstrap/core_startup.dart`, `core_context_factory.dart`, and `core_startup_summary.dart`, per contracts/dependency-injection.md "Overrides" and "Lifecycle":
  - step 2 creates the attempt's `CoreInjector` and installs it as `Injector.I`, so a second live bootstrap stops with `InjectorAlreadyInstalledException` (FR-095), then stages the overrides, with one `overrode` line or one warning each;
  - Core's own services go into a private get_it instance, and `CoreContextFactory` takes only that instance and the staging injector;
  - the summary's first line names the host type, and replaced capabilities show `(override)`;
  - teardown uninstalls the injector, closes it, and resets the services instance (FR-005, FR-019).
- [X] T182 [P] [US1] Write Core's tests: `core/test/bootstrap/host_type_test.dart` (replaces `overrides_test.dart`), `core/test/bootstrap/injector_lifecycle_test.dart`, and `core/test/injection/core_injector_test.dart`, covering the verification cases in quickstart V3. Migrate the sample micro apps to `initialize()`, add `hostType` to `CoreTestHost.configuration` and the sample startups, allow `get_it` in `test/architecture/dependency_rules_test.dart`, and forbid `GetIt.I` and `GetIt.instance` in `lib/` in `test/architecture/no_global_state_test.dart`.
- [X] T183 [US1] Run `dart format`, `flutter analyze`, `dart doc --dry-run`, and `flutter test` in `foundations/`, `foundations/example/`, and `core/`. Each must report 0 issues, and T175–T182 must pass.

### Rework after research R31 (user, 2026-12-09)

The user made the four telemetry fields default to Core's implementations, which only log through `dart:developer` and publish streams, and removed the console options. These tasks replace T036 and T054, and parts of T033, T035, T039, T057, T170, and T172.

- [X] T184 [US1] Split Core's defaults into `core/lib/src/implementations/telemetry/core_analytics.dart`, `core_app_logger.dart`, `core_crash_reporter.dart`, and `core_feature_flags.dart`, with `CoreTelemetryKeys` in `core_telemetry_keys.dart` and the internal record builders in `core_telemetry_log.dart`, per contracts/telemetry.md "Core's defaults" (FR-021–FR-024, FR-096):
  - `CoreAnalytics`, `CoreCrashReporter`, and `CoreAppLogger` log one masked record per call through `dart:developer`, except in a release build, and publish `CoreAnalyticsEvent`, `CoreCrashReport`, and `CoreLogEntry` on `events`, `reports`, and `entries`;
  - `CoreFeatureFlags` (renamed from `CoreExampleFeatureFlags`) logs each change and each first fallback;
  - delete `core_console_telemetry.dart` and `CoreConsoleTelemetryBinder`.
- [X] T185 [US1] Make `CoreConfiguration`'s `analytics`, `crashReporter`, `logger`, and `featureFlags` non-nullable, filled with the defaults by the constructor, which loses `const`. Remove its `console` field. `core/lib/src/bootstrap/core_telemetry.dart` only reads the configuration, names each implementation by type in the summary, and disposes nothing (FR-011, FR-015).
- [X] T186 [US1] Remove `CoreConsoleOptions` and `CoreConsoleTopic`. `CoreConsole` logs through `dart:developer` under the name `core`, takes a sink for tests through the internal `CoreStartup.run`, and its helpers use fixed limits; `CoreCredentialMasker` masks a fixed list of body fields and hides no path (FR-025, FR-028, FR-085).
- [X] T187 [P] [US1] Move Core's tests: `core/test/implementations/telemetry/core_default_telemetry_test.dart` (replaces `core_console_telemetry_test.dart`) and `core_feature_flags_test.dart` read the streams and the records, the latter through `CoreTelemetryLog.sinkKey`; `CoreTestHost.start` and the slow-start helper take `printed`; `test/support/console_capture.dart` is deleted.
- [X] T188 [US1] Run `dart format`, `flutter analyze`, `dart doc --dry-run`, and `flutter test` in `core/`, and fix every issue until each reports 0 and every test passes.

### Rework after research R32 (user, 2026-12-10)

The user ruled that every implementation lives in Core, and that the injector's names say "init", not "install". These tasks amend T175, T177, T178, T180, T181, and T182; those stay checked as history.

- [X] T189 [US1] In Foundations, replace `lib/src/injection/injector_impl.dart` with `lib/src/injection/injector.dart`: `abstract final class Injector` (`I`, `instance`, `isInitialized`, `init`), which implements nothing, and `InjectorInstance.dispose()`. Remove `typedef Injector = InjectorImpl` from `injector_abstraction.dart`, rename the exceptions to `InjectorNotInitializedException` and `InjectorAlreadyInitializedException` (files renamed too), and update every caller in `lib/`, `test/`, and `example/` (FR-091; contracts/dependency-injection.md "Foundations: `Injector.I`").
- [X] T190 [P] [US1] Add `foundations/test/architecture/no_implementations_test.dart`, which fails when a concrete class in `lib/` implements, extends, or mixes in a contract, or implements anything but `Exception`, with fixture cases that prove the scanner. Rename `test/injection/injector_impl_test.dart` to `injector_test.dart`, drop its forwarding case, and allow exactly `Injector._current` in `no_global_state_test.dart`.
- [X] T191 [US1] In Core, rename `CoreInjector` to `InjectorImpl` and move it to `core/lib/src/injection/injector_impl.dart`, with its test in `core/test/injection/injector_impl_test.dart`. `core_startup.dart` keeps an `InjectorInstance` named `_instance` and disposes it at teardown (contracts/dependency-injection.md "`InjectorImpl`").
- [X] T192 [US1] Write the rule in the container's `CLAUDE.md` ("Where implementations live", with code snippets) and in `foundations/CLAUDE.md`, and update `foundations/README.md`, `CHANGELOG.md` 0.5.0, and `core/README.md`.
- [X] T193 [US1] Run `dart format`, `flutter analyze`, `dart doc --dry-run`, and `flutter test` in `foundations/`, `foundations/example/`, and `core/`. Each must report 0 issues, and every test must pass.

### Rework after research R33 (user, 2026-12-10)

The user asked Core's code to read its shared services from `Injector.I` instead of passing them. These tasks amend T180, T181, and T182.

- [X] T194 [US1] Add `InjectorImpl.registerCoreService` in `core/lib/src/injection/injector_impl.dart`: an unnamed registration that `reset()` keeps and that no override or unregister changes, with a warning, in both host types (contracts/dependency-injection.md "`InjectorImpl`").
- [X] T195 [US1] Make `CoreApiClient`, `CoreInterModuleFacade`, and `CoreNavigator` read their service from `Injector.I` and take only the id. In `core_startup.dart`, register the request sender, the registry, and the router navigation as core services, and keep only the capability-typed services in the private get_it. Update `core_context_factory.dart`.
- [X] T196 [P] [US1] Test it: a core-service group per host type in `core/test/injection/injector_impl_test.dart`, and a reset case in `core/test/bootstrap/injector_lifecycle_test.dart`. The tests that build a wrapper directly initialize an injector through `CoreTestHost.initInjector`.
- [X] T197 [US1] Run `dart format`, `flutter analyze`, `dart doc --dry-run`, and `flutter test` in `core/`. Each must report 0 issues, and every test must pass.
- [X] T198 [US1] Replace Core's private get_it with `CoreServices` in `core/lib/src/bootstrap/core_services.dart`, registered as a core service: `CoreContextFactory` takes only `staged` and reads it from `Injector.I`, and teardown has no second instance to reset (research R33). Run the T197 checks again.

**Checkpoint**: Any host starts with one `CoreBootstrap.run` call, and every micro app gets a working context. This is the MVP.

---

## Phase 4: User Story 2 - See what a micro app sends and receives in its example's console (Priority: P1)

**Goal**: Every analytics event, error report, log entry, flag change, backend call, inter-module call, navigation, storage operation, and permission check prints once: tagged, naming its micro app, and masked. Libraries print nothing of their own, nothing reaches a vendor, and a production release build prints nothing.

**Independent Test**: In `core/`, run `flutter test test/console test/implementations`. This covers quickstart V5, apart from the "In the first host" checks.

### Tests for User Story 2 ⚠️

- [X] T099 [P] [US2] Extend `core/test/implementations/telemetry/core_default_telemetry_test.dart` (started in T187), against contracts/console-lines.md "Records by tag" (FR-021–FR-024, FR-096), through a full bootstrap, the defaults' streams, and `CoreTelemetryLog.sinkKey`:
  - one `analytics` record and one `events` item per event and screen view of a sample micro app, with every property (US2 scenarios 1, 2, and 9);
  - one `crash` record per handled error, with the type, the scrubbed message, the reason, the context, and up to 5 frames (US2 scenario 3);
  - `log` records at every level (US2 scenario 8);
  - one `flags` record per change of a `CoreFeatureFlags` the host passed, and `fell back to default` once per key (US2 scenario 5);
  - with the recording implementations passed, Core prints no `analytics`, `crash`, `log`, or `flags` record (US7 scenario 9);
  - with Core's defaults, nothing is handed anywhere (SC-005).
- [X] T100 [P] [US2] Write `core/test/implementations/api/network_records_test.dart` (FR-025, US2 scenarios 6 and 11):
  - each call prints a request record and an outcome record that share a call id;
  - credential headers and body fields are masked;
  - a body over 1,000 characters is shortened, with the number of characters left out;
  - the outcome shows the status or the exception type, and the duration;
  - no other line reaches the zone's `print` hook, so dio prints nothing.
- [X] T101 [P] [US2] Write `core/test/implementations/inter_module/inter_module_records_test.dart` (FR-026, US2 scenario 7). The request and answer records show the address, the endpoint type, the calling micro app, the parameters, the status and error code, the data or `widget returned`, and the duration.
- [X] T102 [P] [US2] Write `core/test/implementations/routing/navigation_records_test.dart` (FR-027, FR-085). Each navigator operation prints one `navigation` record with its path, body, and outcome, and go_router prints nothing.
- [X] T103 [P] [US2] Write `core/test/implementations/storage/storage_records_test.dart` (FR-027). Each operation prints one `storage` record with the store, the key, and the outcome, and a secure value never prints.
- [X] T104 [P] [US2] Write `core/test/implementations/permissions/permission_records_test.dart` (FR-027). Each status check, request, and service status prints one `permissions` record.
- [ ] T105 *(Superseded on 2026-12-09 by research R31: the console has no topics to silence, and a silent concern is the host's own implementation that does nothing, FR-014.)*
- [X] T106 [P] [US2] Write `core/test/console/production_release_test.dart` (FR-029). With the release flag set and the production environment, a sample host prints 0 records, and the zone's `print` hook drops a sample micro app's `print` and `debugPrint` lines. This is Core's side of SC-016.

### Implementation for User Story 2

- [X] T107 [P] [US2] Check that Core's defaults from T184 log the `analytics`, `crash`, `log`, and `flags` records and publish their streams as T099 expects through a full bootstrap, and fix what it finds in `core/lib/src/implementations/telemetry/`. Only the defaults log these records; a host's implementation logs nothing of Core's (FR-021–FR-024, FR-096, research R29 and R31). T099 must pass.
- [X] T108 [P] [US2] Add step P8 to `core/lib/src/implementations/api/core_api_request_sender.dart`: the request record before P5, and the outcome record after P6, masked through `CoreCredentialMasker` and shortened by `CoreConsole.describeBody` (FR-025). T100 must pass.
- [X] T109 [P] [US2] Add the `inter-module` records to `core/lib/src/implementations/inter_module/core_inter_module_facade.dart` (FR-026). T101 must pass.
- [X] T110 [P] [US2] Add the `navigation` records to `core/lib/src/implementations/routing/core_navigator.dart` (FR-027). T102 must pass.
- [X] T111 [P] [US2] Add the `storage` records to the scoped stores in `core/lib/src/implementations/storage/`, and the `permissions` records to `core/lib/src/implementations/permissions/core_platform_device_permissions.dart` (FR-027). T103 and T104 must pass. *(Done on 2026-12-10: the `permissions` records live in a per-micro-app wrapper, `core/lib/src/implementations/permissions/micro_app_device_permissions.dart`, so each record names its micro app and a host's replacement is logged too. Core's console is registered in `Injector.I` as a core service, and the facades, navigators, stores, and wrappers read it there.)*
- [X] T112 [US2] Make the guarded zone's `print` hook in `core/lib/src/bootstrap/core_guarded_zone.dart` drop every line in a release build of production, and pass lines through otherwise (FR-029, research R7). T106 must pass.

**Checkpoint**: A micro app's example shows every call it makes, once, without any vendor setup.

---

## Phase 5: User Story 3 - Exchange data and UI between micro apps through Core (Priority: P2)

**Goal**: Core's own inter-module rules on top of the Foundations contract: closed registries, owner reporting of provider exceptions, traces, the debug payload check, and stub endpoints.

**Independent Test**: In `core/`, run `flutter test test/implementations/inter_module`. This covers quickstart V6.

### Tests for User Story 3 ⚠️

- [X] T113 [P] [US3] Write `core/test/implementations/inter_module/registry_closing_test.dart` (FR-037, SC-011, US3 scenario 2). Once `CoreBootstrap.run` has returned, `register` and `registerWidget` through any facade throw `CoreEndpointRegistrationClosedException(url, type)`, and the registries don't change.
- [X] T114 [P] [US3] Write `core/test/implementations/inter_module/provider_exception_test.dart` (FR-033, US3 scenario 3), with the recording crash reporter:
  - a throwing provider gives the caller 500 with no details;
  - the original error goes to the crash reporter of the micro app that owns the endpoint (the host's, for host endpoints and stubs), with reason `endpoint failed`, context `{url, type}`, and no parameter values or data.

  Cite data-model.md `CrashReport.reportingMicroApp`, `CrashReport.reason`, and `CrashReport.context`.
- [X] T115 [P] [US3] Write `core/test/implementations/inter_module/traces_test.dart` (FR-036, US3 scenario 4):
  - a call to an endpoint with a `traceName` records the name, the duration, and the status, for 200, 400, 404, and 500;
  - the trace appears as `trace: <name>` in the call's record;
  - a call without one isn't traced;
  - no trace holds values.

  Cite data-model.md `Trace.traceName`, `Trace.duration`, and `Trace.status`.
- [X] T116 [P] [US3] Write `core/test/implementations/inter_module/payload_check_test.dart` (FR-039, US3 scenario 7). In debug builds, a provider's data outside the payload rule is reported as `CoreInvalidEndpointPayloadException(url)` through the owner's crash reporter, and the caller still gets the data, unchanged.
- [X] T117 [P] [US3] Write `core/test/implementations/inter_module/stubs_test.dart` (FR-030, FR-081, US3 scenarios 5 and 6):
  - fixed and computed stubs answer the caller;
  - a missing required parameter gives 400 `missing_required_parameters`, and the stub isn't called;
  - each call prints once, marked `(stub)`, with the parameters received and the answer returned;
  - a stub at an included micro app's address stops startup with `DuplicateEndpointException`;
  - any stub in production stops startup with `stubInProduction` (SC-019).

  Cite data-model.md `CoreInterModuleStubEndpoint.url` and `CoreInterModuleStubEndpoint.requiredParameters`.

### Implementation for User Story 3

- [X] T118 [US3] Add `close()` to `core/lib/src/implementations/inter_module/core_inter_module_registry.dart`, and call it in step 9 of `core/lib/src/bootstrap/core_startup.dart`, right after `ModularAppContainer.bootstrap` returns (FR-037). T113 must pass.
- [X] T119 [US3] In `core/lib/src/implementations/inter_module/core_inter_module_facade.dart`, send a provider's exception to its owner's crash reporter, and add the debug payload check (FR-033, FR-039). Cite data-model.md `CrashReport.reportingMicroApp`, `CrashReport.reason`, and `CrashReport.context`. T114 and T116 must pass.
- [X] T120 [US3] Add traces to `core/lib/src/implementations/inter_module/core_inter_module_facade.dart`: a `Stopwatch` around the dispatch, and the trace in the call's record (FR-036). Cite data-model.md `Trace.traceName`, `Trace.duration`, and `Trace.status`. T115 must pass.
- [X] T121 [US3] Register `CoreConfiguration.stubs` as host endpoints before `ModularAppContainer.bootstrap`, in `core/lib/src/bootstrap/core_context_factory.dart` and `core/lib/src/bootstrap/core_startup.dart`.
  - Mark their records `(stub)`.
  - Add the `stubInProduction` check to `core/lib/src/bootstrap/core_startup_checks.dart`.
  - Show stubs in the startup summary.

  This covers FR-030 and FR-081. T117 must pass.

  *(Done on 2026-12-10: the stubs join the host's endpoints in `core_startup.dart`; the context factory needed no change. The registry takes each address's owner and the stub addresses from the configuration before `bootstrap`, so a call made during initialization already reports to the right owner.)*

**Checkpoint**: Micro apps collaborate through Core's registries, and an example can stand in for missing micro apps with stubs.

---

## Phase 6: User Story 4 - Navigate across micro apps with Core's router (Priority: P2)

**Goal**: The sign-in guard, deep links, and the host's not-found screen, on top of the router and navigator from US1.

**Independent Test**: In `core/`, run `flutter test test/implementations/routing`. This covers quickstart V7, apart from the on-device deep links.

### Tests for User Story 4 ⚠️

- [X] T122 [P] [US4] Write `core/test/implementations/routing/sign_in_guard_test.dart`, covering rules G1–G5 in contracts/routing.md "Sign-in guard". It drives the session context from T079 directly, through a test `StreamController<SessionState>` (FR-044, FR-045, US4 scenarios 5 and 6):
  - a signed-out user who opens a guarded route, by its own flag or an ancestor's, through navigation or a deep link, goes to `signInPath`, then to the requested location after sign-in, unless `returnToRequestedLocation` is false;
  - leaving sign-in completes the redirected push with `RouteCancelled`;
  - when the session ends on a guarded route, the user goes to sign-in, and lands on the initial location after the next sign-in, whoever signs in.

  It also ports the "Given a signed-out user" group of `foundations/test/routing/reference_router_test.dart` (FR-049).
- [X] T123 [P] [US4] Write `core/test/implementations/routing/deep_links_test.dart` (FR-041, FR-047, FR-048, SC-008, US4 scenarios 1 and 4):
  - every route that the sample micro apps declare opens by path, and by a deep link URI given to the router as platform route information;
  - `/accounts/details/42?tab=movements` gives `accountId = "42"`, `tab = "movements"`, and an empty body;
  - an unknown deep link shows the host's `notFoundBuilder` screen;
  - a push of the same location returns `RouteNotFoundException`.

### Implementation for User Story 4

- [X] T124 [US4] Implement the guard in `core/lib/src/implementations/routing/sign_in_guard.dart`, starting from `foundations/example/lib/host/example_sign_in_guard.dart`: a top-level `redirect` to `configuration.signInPath`, with `refreshListenable` bound to the session context's changes, and the remembered location kept in memory (G1–G5). Wire it into `core/lib/src/implementations/routing/core_router_builder.dart`. T122 must pass.
- [X] T125 [US4] In `core/lib/src/implementations/routing/core_navigator.dart`, complete a push with `RouteCancelled` when a guard redirect closes it. In `core/lib/src/implementations/routing/core_router_builder.dart`, use the host's required `configuration.notFoundBuilder` (FR-047). T123 must pass.

  - Note (T124): the guard follows the session itself instead of through `refreshListenable`, because a go_router redirect sees only the screen that `go` opened and leaves pushed screens out of `fullPath`. On sign-out it checks every screen on the stack (`CoreRouterNavigation.screenPatterns`) and goes to `signInPath`; on sign-in from the sign-in screen it goes to the remembered location or `initialLocation`. The guard runs only when `signInPath` is given.
  - Note (T125): `CoreRouterNavigation` follows the router delegate, so a pushed screen that a guard redirect or a deep link drops completes its opener with `RouteCancelled`. It is disposed before the router. `topRoutePattern` now gives the top screen's full pattern, not its last segment. The not-found screen was already wired in US1.

**Checkpoint**: Micro apps navigate by path and by deep link, and routes that need sign-in are guarded.

---

## Phase 7: User Story 5 - Sign in through the auth micro app, and follow the session in every micro app (Priority: P2)

**Goal**: Core's session context built from the session stream the host connects: listening before any micro app initializes, the wait for the first state, stream errors and end, session records and the user identifier, the sign-in path checks, the guard's clearing on sign-out, API headers, and calls that carry no token.

**Independent Test**: In `core/`, run `flutter test test/implementations/session test/implementations/api test/bootstrap/session_startup_checks_test.dart`. Session tests drive Core with a test `StreamController<SessionState>`, and API tests run against the loopback server. This covers quickstart V8.

### Tests for User Story 5 ⚠️

- [X] T126 [P] [US5] Write `core/test/implementations/session/session_wiring_test.dart`, with a test `StreamController<SessionState>` (rules S1, S2, and S6 in contracts/session.md, FR-054, FR-082):
  - Core subscribes to `sessionChanges` before any micro app initializes, and a micro app that reads the session in `initialize` gets `current` (signed out until the first state) and every later change;
  - Core keeps the host's `microApps` order, and moves no micro app;
  - every micro app's `MicroAppContext.session` is the same instance (US5 scenario 7);
  - without `sessionChanges`, the session stays signed out, and a guarded route sends the user to `signInPath` (US5 scenario 10);
  - `CoreConfiguration.copyWith` replaces only the fields it's given, as `core_kit`'s `.withAuth()` will use it;
  - teardown cancels the subscription, and a Core started again listens to the stream of its new configuration (US5 scenario 16).

  Cite data-model.md `SessionStream.sessionChanges`, `SessionContext.current`, and `SessionContext.changes`.
- [X] T127 [P] [US5] Write `core/test/implementations/session/first_state_wait_test.dart`, with `fake_async` (rule S3, SC-021, US5 scenarios 3, 4, and 6):
  - a first state that arrives within 5 seconds is applied before the first screen is passed to the runner, so every micro app reads it from the first screen;
  - with no first state after 5 seconds, the first screen opens signed out, one `session` warning prints, and the first state is applied when it arrives;
  - without a stream, there is no wait.

  Cite data-model.md `SessionStream.sessionChanges` and `SessionContext.current`.
- [X] T128 [P] [US5] Write `core/test/implementations/session/session_stream_errors_test.dart` (rule S5, SC-022, US5 scenario 9):
  - an error on the stream keeps `current`, reaches no listener of `changes` as an error, and prints one warning;
  - the end of the stream keeps `current`, leaves `changes` open, and prints one warning.

  Cite data-model.md `SessionContext.current` and `SessionContext.changes`.
- [X] T129 [P] [US5] Write `core/test/implementations/session/session_end_guard_test.dart`, with the guard from US4 (rules S8, S9, and S12, SC-025, US5 scenarios 1 and 15):
  - a signed-out user who opens a guarded route goes to `signInPath`, and reaches the requested location once the stream publishes a signed-in state;
  - a session that the stream ends while the user is on a guarded route sends the user to `signInPath`, and the next sign-in lands on `initialLocation`, whoever signs in;
  - a sign-out or a switch to another user drops any location the guard remembered;
  - Core never publishes a signed-out state of its own.

  Cite data-model.md `SessionStream.signInPath` and `SessionContext.changes`.
- [X] T130 [P] [US5] Write `core/test/implementations/api/no_token_test.dart`, with the loopback server (rule S10, step P7 in contracts/api-client.md, FR-050, US5 scenario 2):
  - with no API interceptor, a call carries no `Authorization` header, whatever the session state;
  - a 401 returns `unauthorized`, with no refresh and no resend: the server sees exactly one request.
- [X] T131 [P] [US5] Write `core/test/implementations/api/api_headers_test.dart` (FR-087, SC-024, US5 scenario 14):
  - each provider's value goes on every call;
  - a `null` answer leaves the header out;
  - a provider that fails or passes its time limit is skipped, with a warning that names the header and never its value;
  - an API header replaces a same-named header;
  - records show the header's name with `***`, and its value appears in no log, crash report, or trace.

  Cite data-model.md `CoreApiHeader.name`, `CoreApiHeader.value`, and `CoreApiHeader.timeLimit`.
- [X] T132 [P] [US5] Write `core/test/implementations/session/example_session_stream_test.dart` (SC-018, US5 scenario 13). A sample host connects its own `StreamController<SessionState>`, as an example without the auth micro app would, and publishes signed out, signed in, another user, and a signed-out state for an expiry:
  - micro apps are notified exactly as with the auth micro app, and routes that need sign-in are guarded again;
  - the sample micro apps need no change.
- [X] T133 [P] [US5] Write `core/test/bootstrap/session_startup_checks_test.dart` (FR-016, FR-081, FR-084, FR-087, US5 scenarios 11 and 12, SC-019). Startup stops with the named problem for each case:
  - `signInRouteNotDeclared`;
  - `signInRouteRequiresSignIn`;
  - `signInPathMissing`, when a route needs sign-in and `signInPath` is `null`;
  - `standInInProduction`, for `DevicePermissionsStandIn`;
  - `authorizationApiHeader`;
  - `duplicateApiHeader`;
  - `invalidApiHeaderName`.
- [X] T134 [P] [US5] Write `core/test/implementations/session/session_records_test.dart` (rule S7, FR-027, FR-057, FR-058, US5 scenario 7):
  - the first state and each later change print one `session` record with only the user id;
  - the crash reporter in use gets `setUserIdentifier(userId)` for the first state and each signed-in change, and `null` for each signed-out one;
  - a skipped equal state prints nothing and sets nothing;
  - no token appears in any record.

  Cite data-model.md `SessionContext.current`, `SessionContext.changes`, and `CrashReport.userIdentifier`.
- [X] T166 [P] [US5] Write `core/test/implementations/api/api_interceptors_test.dart`, with the loopback server, per contracts/api-client.md "API interceptors" (FR-090, SC-027):
  - interceptors run in list order, after the API headers, and a later one sees the headers an earlier one set;
  - an interceptor can set `Authorization`, and the server receives it;
  - an `Err` stops the call: nothing is sent, no later interceptor runs, and the caller gets that exception;
  - a throw stops the call with `unknown` and a `network` warning that names the interceptor, never the error's message;
  - every header an interceptor sets prints as `***`, and its value appears in no log, crash report, or trace.
- [X] T167 [P] [US5] Write `core/test/bootstrap/app_wrappers_test.dart` (FR-089, SC-028):
  - each wrapper wraps every route, inside localization, theme, and brand, with the first in the list outermost;
  - a wrapper that watches the app lifecycle sees a return to the foreground, and a signed-out state it then publishes on a test session stream sends the user to `signInPath`;
  - no wrappers leaves the tree as before.

### Implementation for User Story 5

- [X] T135 [US5] Add stream errors and the end of the stream to `core/lib/src/implementations/session/core_session_context.dart` (rule S5, research R28): keep `current`, pass nothing on, keep `changes` open, and print a `session` warning. T128 must pass.
- [X] T136 [US5] Implement step 6 of `core/lib/src/bootstrap/core_startup.dart` (research R4 and R28, rules S1, S2, and S6): create the `CoreSessionContext` from T079, subscribe it to `sessionChanges` before any micro app initializes, keep the `microApps` order, hand the same instance to the context factory as every micro app's `session`, and cancel the subscription at teardown. Cite data-model.md `SessionStream.sessionChanges`.
- [X] T137 [US5] Implement the session records and the user identifier in `core/lib/src/implementations/session/session_records.dart` (rule S7, FR-027, FR-057): on the first state and each change from `changes`, set or clear the user identifier through the crash reporting service, and print one `session` record. Cite data-model.md `SessionContext.changes` and `CrashReport.userIdentifier`. T134 must pass.
- [X] T138 [US5] Implement the wait for the first state in step 10 of `core/lib/src/bootstrap/core_startup.dart` (rule S3): before passing the first screen to the runner, wait for the first state for up to 5 seconds, with `package:clock`, then continue signed out with a `session` warning. No stream, no wait. T127 must pass.
- [X] T139 [US5] Implement step P7 in `core/lib/src/implementations/api/core_api_request_sender.dart`, per contracts/api-client.md (rule S10, FR-050): Core adds no `Authorization` header of its own, and a 401 returns `unauthorized` with no refresh and no resend. T130 must pass.
- [X] T168 [US5] Add `CoreApiInterceptor` and `CoreApiCall` in `core/lib/src/implementations/api/core_api_interceptor.dart`, the `apiInterceptors` field and its `copyWith` entry in `CoreConfiguration`, and step P4, interceptors, to `core/lib/src/implementations/api/core_api_request_sender.dart`, per contracts/api-client.md "API interceptors" (FR-090). Mask interceptor-set headers in the `network` record, and export both types from `core/lib/core.dart`. T166 must pass.
- [X] T169 [US5] Add the `appWrappers` field and its `copyWith` entry in `CoreConfiguration`, and apply the wrappers in the `MaterialApp.router` builder of `core/lib/src/bootstrap/core_app.dart`, inside localization, theme, and brand, first outermost (FR-089). T167 must pass.
- [X] T140 [US5] Add step P3, API headers, to `core/lib/src/implementations/api/core_api_request_sender.dart` (FR-087). Cite data-model.md `CoreApiHeader.name`, `CoreApiHeader.value`, and `CoreApiHeader.timeLimit`. T131 must pass.
- [X] T141 [US5] In `core/lib/src/implementations/routing/sign_in_guard.dart`, send signed-out users to `configuration.signInPath`, and drop the remembered location on a sign-out or a switch to another user (rule S8, FR-056). T129 must pass.
- [X] T142 [US5] Add the session checks and the summary entry:
  - add `signInPathMissing` to `CoreStartupProblemType` in `core/lib/src/exceptions/core_startup_exception.dart`;
  - after step 9 of `core/lib/src/bootstrap/core_startup.dart`, add the sign-in path checks (`signInRouteNotDeclared`, `signInRouteRequiresSignIn`, and `signInPathMissing`), using `container.microAppIdOf` and `container.requiresAuthentication` (FR-084). Cite data-model.md `SessionStream.signInPath`;
  - add the API header checks (`authorizationApiHeader`, `duplicateApiHeader`, and `invalidApiHeaderName`) to `core/lib/src/bootstrap/core_startup_checks.dart`. Cite data-model.md `CoreApiHeader.name`;
  - in the startup summary, show the session entry: `stream (sign-in <path>)`, or `none (signed out)`.

  T126–T134 must pass.

  - Note (Phase 7): T136, T139, T140, T141, T168, and T169 were already in place from US1 and US4; this phase added their tests.
  - Note (T133): the `standInInProduction` case waits for `DevicePermissionsStandIn`, which US6 adds; it is covered there.
  - Note (T137, T138): the session context reports the first state, even one equal to `current`, through an `onState` callback, and `CoreSessionRecords` prints the records and sets the user identifier. The wait uses a `Timer`, which `fake_async` and widget tests control, so `package:clock` wasn't needed.
  - Note (T135): teardown no longer waits for the host's stream to finish cancelling, so a stream whose cancel never completes can't hold up teardown.
  - Note (tests): the test host now signs in a test user through a stream and declares `/sign-in`, because the new `signInPathMissing` check stops any host whose routes need sign-in without a sign-in path.

**Checkpoint**: Core follows the session stream that the host connects, and gives every micro app one read-only session context, identity only. It knows nothing about authentication: Core stores no token and gives none to a micro app. The host's app wrappers and API interceptors let the auth micro app check the session on every return to the foreground and before each call, and attach the access token, through `core_kit`.

---

## Phase 8: User Story 6 - Keep each micro app's stored data and device access within its boundaries (Priority: P2)

**Goal**: The reinstall wipe, and the device permissions stand-in, on top of the scoped stores, permissions, and app information from US1.

**Independent Test**: In `core/`, run `flutter test test/implementations/storage test/implementations/permissions test/implementations/app_info`. This covers quickstart V9, apart from the "In the first host" device checks.

### Tests for User Story 6 ⚠️

- [X] T143 [P] [US6] Write `core/test/implementations/storage/install_marker_test.dart`, with `PlatformFakes`. It covers every row of the reinstall cases table in contracts/device-and-storage.md "Reinstall wipe" (FR-059, US6 scenario 7):
  - a normal restart deletes nothing;
  - a missing general id, ids that differ, or a secure store that can't be read deletes every secure value, writes a new id to both stores, and prints `secure wiped after install`;
  - the check runs in step 5, before any micro app initializes, and so before the auth micro app restores the session, so a reinstalled app starts signed out (SC-026, Core's side);
  - with both stores failing, step 5 logs a warning, and startup continues. The micro apps' stores then return `unavailable`.
- [X] T144 [P] [US6] Write `core/test/implementations/permissions/permissions_stand_in_test.dart` (FR-061, FR-081, US6 scenario 5):
  - `DevicePermissionsStandIn` answers status and request checks from its function, with its service status defaults and its `openAppSettings` result;
  - its records are marked `(stand-in)`;
  - in production, startup stops with `standInInProduction`.

### Implementation for User Story 6

- [X] T145 [US6] Implement the install marker in `core/lib/src/implementations/storage/install_marker.dart`, per contracts/device-and-storage.md "Reinstall wipe", and run it in step 5 of `core/lib/src/bootstrap/core_startup.dart`. T143 must pass.
- [X] T146 [US6] Implement `DevicePermissionsStandIn` in `core/lib/src/implementations/permissions/device_permissions_stand_in.dart`. Add its production check to `core/lib/src/bootstrap/core_startup_checks.dart`, and its entry to the startup summary. Export it from `core/lib/core.dart`. T144 must pass.

  - Note (T145): the check is `CoreInstallMarker` (`kept`, `wiped`, or `failed`). A wipe prints `[storage] host sent secure wiped after install`; when both stores fail, it prints `[storage] host WARNING install check failed: the stores are unavailable`. The install id goes to the general store in use, so a host's general-store override holds `core.install_id` too.
  - Note (T146): the production check runs in step 4, after the overrides are staged, because the stand-in arrives through `overrides`. The summary shows `device permissions: stand-in`.

**Checkpoint**: Micro apps keep to their own keys, a reinstall starts clean, and an example can reproduce any permission state.

---

## Phase 9: User Story 7 - Find production crashes, errors, and hangs by micro app and screen (Priority: P3)

**Goal**: Capture every uncaught error, and tag each report with the route and micro app. Remove quoted input. A failing host implementation never fails a micro app's call.

**Independent Test**: In `core/`, run `flutter test test/implementations/telemetry`, with recording implementations of the Foundations contracts. This covers quickstart V10.

### Tests for User Story 7 ⚠️

- [X] T147 [P] [US7] Write `core/test/implementations/telemetry/error_capture_test.dart`, per contracts/telemetry.md "Error capture" (FR-064, FR-065, SC-012, US7 scenarios 1 and 2, US2 scenario 4), with the recording crash reporter:
  - a framework error gets `FlutterError.presentError`, except in a production release build, and reaches `recordError` with reason `uncaught`, the route, and its micro app; with Core's default, it prints the short `crash` record (type, micro app, route, `uncaught`, with no message or frames);
  - an asynchronous error in the zone reaches `recordError` with reason `uncaught`. `PlatformDispatcher.onError` returns `true`, so the runtime prints nothing;
  - an isolate error reaches `recordError` with reason `uncaught`;
  - an error that reaches two hooks is reported once;
  - an error raised in startup step 1 reaches the crash reporter at once;
  - teardown puts Flutter's previous hooks back;
  - two runtimes disposed in start order: the newer one still captures errors after the older one is disposed, and Flutter's original hooks are back once both are disposed.

  Cite data-model.md `CrashReport.error` and `CrashReport.uncaught`.
- [X] T148 [P] [US7] Write `core/test/implementations/telemetry/crash_context_test.dart` (FR-057, FR-066–FR-068, US7 scenarios 2–5):
  - an uncaught error's context holds `route` and `micro_app_id` of the route on top, and no `micro_app_id` for a host route;
  - a handled error's `micro_app_id`, reason, and context belong to that report only, and a `null` stack trace is passed on as given;
  - handled errors, uncaught errors, and errors from `initialize` and `dispose` are all scrubbed of quoted input;
  - a micro app's `setUserIdentifier` call is ignored, with a warning in debug builds.

  Cite data-model.md `CrashReport.stackTrace`, `CrashReport.reportingMicroApp`, `CrashReport.reason`, `CrashReport.context`, `CrashReport.routePattern`, and `CrashReport.routeMicroApp`.
- [X] T149 [P] [US7] *Withdrawn on 2026-12-07*: Core routes no breadcrumbs (research R29, FR-070 removed).
- [X] T150 [P] [US7] *Withdrawn on 2026-12-09*: Core has no collection switch; consent is the App Shell's (FR-069 removed).
- [X] T151 [P] [US7] Write `core/test/implementations/telemetry/implementation_exceptions_test.dart` (FR-063, FR-071, US7 scenario 7):
  - a host implementation that throws, or returns a failed future, never fails the micro app's call, and Core prints one warning per implementation and method;
  - a flags implementation's `changes` notify listeners, and an error on it is dropped;
  - reads never wait, and a read that throws gives the default.

### Implementation for User Story 7

- [X] T152 [US7] Implement error capture in `core/lib/src/implementations/telemetry/error_capture.dart`, per contracts/telemetry.md "Error capture" and research R18:
  - `FlutterError.onError`, `PlatformDispatcher.instance.onError`, and an isolate error listener, with the previous handlers saved, and at teardown put back, or turned into pass-throughs when a newer runtime replaced them (research R18);
  - recently recorded errors are remembered, so an error is reported once;
  - each error goes to the crash reporter in use through `recordError`, with reason `uncaught` and the route context that `CoreStartup` already builds for the zone's errors.

  Cite data-model.md `CrashReport.error` and `CrashReport.uncaught`. Wire it into `core/lib/src/bootstrap/core_guarded_zone.dart` and step 1 of `core/lib/src/bootstrap/core_startup.dart`. T147 must pass.
- [X] T153 [US7] In `core/lib/src/implementations/telemetry/micro_app_telemetry.dart`: scrub each handled error into a `CoreScrubbedErrorException` through `CoreQuotedInputScrubber` before it reaches the implementation, and ignore a micro app's `setUserIdentifier`, so only Core sets it.

  Cite data-model.md `CrashReport.error`, `CrashReport.stackTrace`, `CrashReport.reportingMicroApp`, `CrashReport.reason`, `CrashReport.context`, `CrashReport.routePattern`, and `CrashReport.routeMicroApp`. T148 must pass.
- [X] T154 [US7] *Withdrawn on 2026-12-07*: Core routes no breadcrumbs (research R29, FR-070 removed).
- [X] T155 [US7] *Withdrawn on 2026-12-09*: Core has no collection switch; consent is the App Shell's (FR-069 removed).
- [X] T156 [US7] In `core/lib/src/implementations/telemetry/micro_app_telemetry.dart`, print one `log` warning per host implementation and method that throws or fails (FR-063, FR-071). T151 must pass.

**Checkpoint**: With the App Shell's implementations, every crash names its micro app, and every uncaught one its screen.

> **Implementation note (Phase 9):** `CoreErrorCapture` (`core/lib/src/implementations/telemetry/error_capture.dart`) is created by `CoreStartup` before its zone, installed right after the binding in step 1, and disposed with the runtime, not per attempt, so a retry keeps it. The zone's handler goes through it too, so an error that reaches the zone and a hook is reported once. A framework error that isn't a `FlutterError` is handed over as a `FlutterError` holding its scrubbed text, so Core's default prints the short record. Isolate errors arrive as text and are handed over as a `RemoteError`. Once two captures are disposed out of order, the hooks in place forward to Flutter's originals rather than being the originals themselves: errors reach the original hooks, but the functions aren't identical. A failing implementation prints `[log] host WARNING <Type>.<method> failed with <ErrorType>; later failures are not printed` once per bootstrap, through `MicroAppTelemetryWarnings`, a core service in `Injector.I`. A micro app's `setUserIdentifier` prints `[crash] <id> WARNING setUserIdentifier ignored: only Core sets the user identifier` once, in debug builds. The "error raised in startup step 1" case of T147 is covered by an uncaught error a micro app leaves behind in `initialize`, which reaches the crash reporter before the runner gets the first screen; nothing a test controls runs inside step 1 itself.

---

## Phase 10: Polish & Cross-Cutting Concerns

**Purpose**: Complete the sample hosts, run the end-to-end audits, document, and release.

- [X] T157 Write `core/test/support/stand_ins.dart` with two stand-ins, a stub for `/accounts/v1/balances` and a permissions stand-in, and a `StreamController<SessionState>` that a sample host connects as `sessionChanges`. Extend `core/test/sample_hosts/sample_hosts_test.dart` to start the sample hosts with them, so FR-077 is complete. SC-002's line count doesn't include `stand_ins.dart`.
- [X] T158 [P] Write `core/README.md` and the 0.1.0 entry in `core/CHANGELOG.md` (FR-002, FR-072, FR-076, research R25). The README covers:
  - how a host starts Core, with the sample startup;
  - Core's defaults, and for each Foundations contract what Core hands the host's implementation, when, and what the host must do itself: start and dispose it, apply consent to its vendor, and turn its vendor's printing off;
  - that a host never calls `WidgetsFlutterBinding.ensureInitialized()`;
  - the library printing that Core turns off, and the console options;
  - how a host connects a session stream and a sign-in path, and that `core_kit` will do it for hosts that need sign-in;
  - the stand-ins, and that production refuses them;
  - that the checks needing a device belong to the first host that adopts Core;
  - that a micro app's example needs 0 vendor projects, keys, or configuration files (SC-003).

  The changelog entry names Foundations 0.5.0.
- [X] T159 Write `core/test/console/exactly_once_test.dart` (FR-085, SC-004, SC-005). A sample host run triggers every type of call: an analytics event, a screen view, a handled error, an uncaught asynchronous error, a framework error, a log entry, a flag change, a backend call, and an inter-module call.
  - Each prints exactly one record.
  - No other line reaches the zone's `print` hook, apart from the framework's own report.
  - With Core's console implementations, 0 calls go to any vendor.
- [X] T160 Write `core/test/console/credential_audit_test.dart` (FR-058, SC-006). Known fake tokens and passwords pass through a full run with Core's console implementations, and through one with recording implementations, with a test session stream that signs users in, switches them, and signs them out. None of them appears in any record, log entry, analytics event, crash report, trace, or session state, and no token reaches Core's session context or any micro app.
- [X] T161 [P] Write `core/test/architecture/public_surface_test.dart`. It checks four things:
  - `core/lib/core.dart` exports exactly the types in contracts/public-surface.md;
  - no `core` name clashes with a Foundations name;
  - `MicroAppContext` gains no capability (FR-006);
  - Core exports no mocked backend responses (FR-079).
- [X] T162 Check that every public declaration in `core/lib/` follows the house dartdoc style, with no spec IDs. Then run `flutter analyze` and `dart doc --dry-run` in `core/` and `foundations/`, and fix every issue until both report 0 (FR-074, SC-015).
- [X] T163 Merge the Foundations pull request from T027 (EugenioTesio/modular-flutter-app-foundations#5, which carries `switchable_state` 0.2.0 and the session context's rewritten documentation), tag `v0.5.0`, and push. **Ask the user first.** Then delete `core/pubspec_overrides.yaml` locally, run `flutter pub get` in `core/`, and confirm that `foundations` resolves from git at `v0.5.0`, with `switchable_state` 0.2.0 (quickstart V1).
- [X] T164 Run quickstart.md V1–V3, V5–V8, V10, and V11, and the automated part of V9. Record each outcome in `specs/003-core-module/validation-report.md`. List the "In the first host" checks (V4 for SC-013, the device parts of V5, V7, and V9, and V12 for SC-003) as handed to the first host that adopts Core.
- [X] T165 Release Core `v0.1.0` from `core/`: merge `003-core-module` into `main` through a pull request, and tag `v0.1.0`. Then bump the `core/` and `foundations/` submodule pointers in the container repository. **Ask the user before committing, pushing, or tagging.**

**Phase 10 implementation note (2026-12-11)**:
- **T157**: the sample startups now start the transfers example with `SampleStandIns`: the stub, the permissions stand-in through `overrides`, and the session stream. The "not found" and "startup failed" screens are passed as constructor tear-offs (`SampleNotFoundScreen.new`, `SampleStartupExceptionScreen.new`). With that, the startup has 30 counted lines, so the quickstart's V3 count now leaves out the 5 lines that pass the stand-ins.
- **T161**: `CoreRuntimeState` is exported, so it's added to contracts/public-surface.md.
- **T163** (user approved, 2026-12-11): Foundations PR #5 was merged (`84274dd`) and tagged `v0.5.0`. `core/pubspec_overrides.yaml` is deleted, and Core resolves Foundations from git at `v0.5.0`, with `switchable_state` 0.2.0.
- **T164**: the report is in `validation-report.md`, and everything automated passes against the tag. One finding is open: the `v0.4.0..v0.5.0` diff matches contracts/public-surface.md, but not SC-020's "0 existing contracts changed", which predates R30 and R32.
- **T165** (user approved, 2026-12-11): Core PR #1 was merged (`fbb230a`) and tagged `v0.1.0`. The container's `core` submodule now points at `fbb230a`, and `foundations` at `84274dd` (`v0.5.0`).

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies. T004 waits for T002 and T003, and T011 waits for T004–T010.
- **Foundational (Phase 2)**: Depends on Setup, and blocks every story. The Foundations tasks (T012–T027) and the Core skeleton (T028–T057) can run in parallel, because Core builds against `../foundations` through the override. T027 needs the user's approval, and nothing else waits for it. The merge and the tag happen in T163.
- **US1 (Phase 3)**: Depends on Foundational. This is the MVP. Every later story extends its files.
- **US2 (Phase 4)**: Depends on US1.
- **US3 (Phase 5)**: Depends on US1. The trace in a record (T120) extends the record from US2 (T109), so do US2 first, or run T120 after T109.
- **US4 (Phase 6)**: Depends on US1. It drives the session context from T079 directly, so it doesn't need US5.
- **US5 (Phase 7)**: Depends on US1. T129, T132, and T141 use the guard from US4 (T124).
- **US6 (Phase 8)**: Depends on US1.
- **US7 (Phase 9)**: Depends on US1. T152 uses the route context that US1 builds (T172).
- **Polish (Phase 10)**: After every story. T157 needs T121 and T146, and T163 needs T027.

### User Story Dependency Graph

```text
Setup ─► Foundational ─► US1 (P1, MVP) ─┬─► US2 (P1) ─► US3 (P2) ─► US7 (P3)
                                        ├─► US4 (P2) ─► US5 (P2, guard checks)
                                        └─► US6 (P2)
All stories ─► Polish
```

### Within Each Story

- Write the tests first, and confirm that they fail.
- Build value types before services, services before the bootstrap wiring, and exports last.
- Tasks that extend a file another task created (for example `core_startup.dart`, `core_api_request_sender.dart`, or `core_inter_module_facade.dart`) aren't marked [P]. Run them in ID order.
- A story is complete when its own tests pass and its checkpoint holds.

---

## Parallel Examples

### Foundational

```bash
# Foundations and Core in parallel:
Task: "T012 pin check in foundations/test/architecture/dependency_rules_test.dart"
Task: "T013 switchable_state 0.2.0 in foundations/pubspec.yaml"
Task: "T033 masking tests in core/test/console/core_credential_masker_test.dart"
Task: "T034 scrubbing tests in core/test/console/core_quoted_input_scrubber_test.dart"
Task: "T051 platform fakes in core/test/support/platform_fakes.dart"
Task: "T052 loopback server in core/test/support/loopback_server.dart"
```

### User Story 1

```bash
# The capability tests together:
Task: "T058 conformance in core/test/implementations/inter_module/inter_module_conformance_test.dart"
Task: "T059 request sender in core/test/implementations/api/core_api_request_sender_test.dart"
Task: "T061 scoped stores in core/test/implementations/storage/core_scoped_stores_test.dart"
Task: "T064 navigator in core/test/implementations/routing/core_navigator_test.dart"
# Then the capability implementations together:
Task: "T077 registries in core/lib/src/implementations/inter_module/"
Task: "T078 HTTP client in core/lib/src/implementations/api/"
Task: "T080 storage in core/lib/src/implementations/storage/"
Task: "T081 permissions in core/lib/src/implementations/permissions/"
Task: "T086 telemetry services in core/lib/src/implementations/telemetry/"
```

### User Story 2

```bash
# Each topic's records live in a different folder:
Task: "T107 telemetry records in core/lib/src/implementations/telemetry/"
Task: "T108 network records in core/lib/src/implementations/api/core_api_request_sender.dart"
Task: "T109 inter-module records in core/lib/src/implementations/inter_module/core_inter_module_facade.dart"
Task: "T110 navigation records in core/lib/src/implementations/routing/core_navigator.dart"
Task: "T111 storage and permissions records"
```

### User Story 5

```bash
# The tests together:
Task: "T126 session wiring in core/test/implementations/session/session_wiring_test.dart"
Task: "T128 stream errors in core/test/implementations/session/session_stream_errors_test.dart"
Task: "T130 no token in core/test/implementations/api/no_token_test.dart"
Task: "T131 API headers in core/test/implementations/api/api_headers_test.dart"
Task: "T132 an example's own stream in core/test/implementations/session/example_session_stream_test.dart"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1, Setup: T001–T011.
2. Phase 2, Foundational: T012–T057.
3. Phase 3, US1: T058–T098, then the reworks T170–T174 (research R29) and T175–T183 (research R30), T184–T188 (research R31), T189–T193 (research R32), and T194–T198 (research R33).
4. **Stop and validate**: quickstart.md V3 and V11. A micro app's example can already start with Core, and every micro app gets a working context.

### Incremental Delivery

1. Setup and Foundational: Foundations 0.5.0 and Core's skeleton.
2. US1: the bootstrap (the MVP).
3. US2: the console, so micro app teams can see their calls.
4. US3, US4, and US6, in parallel where staffed: Core's inter-module rules and stubs, the sign-in guard, and the reinstall wipe with the permissions stand-in.
5. US5: the session context from the host's stream, and the sign-in path checks. It uses the guard from US4.
6. US7: error capture, which the App Shell needs before going live.
7. Polish: the audits, the documentation, and the releases (T157–T165).

### Parallel Team Strategy

- Developer A: the Foundations tasks, then US5.
- Developer B: the Core skeleton, then US1, then US2.
- Developer C, after US1: US3, US4, and US6, then US7.

---

## Notes

- A task marked [P] touches a different file, with no dependency on an unfinished task.
- Edit submodule files with Edit or Write, not through Bash, so the submodules' own hooks run (root `CLAUDE.md`).
- Commit only when the user asks. Commits go to the `003-core-module` branch of each submodule.
- FR-059 accepts that an encrypted iOS backup restored onto the same device keeps the session (research R15). T143 tests every other reinstall case.
