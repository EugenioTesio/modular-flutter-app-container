# Quickstart: Validating the Core Module

These are runnable checks that prove the feature works. Each one names the user stories (US) and success criteria (SC) it covers. Exact signatures are in [contracts/](contracts/), and the entities are in [data-model.md](data-model.md). Every automated suite describes its tests in Gherkin notation.

## Prerequisites

- Flutter 3.47 or later on the stable channel (`flutter --version`). This brings Dart 3.13.
- The `foundations` and `core` submodules checked out. Foundations brings `design_system` by tag, so the `design-system` submodule isn't needed.

  ```bash
  git submodule update --init foundations core
  ```

- Core has no example app, so the on-device checks, marked **In the first host**, run in the first host that adopts Core (the App Shell or a micro app example), as part of that host's feature. They need one iOS simulator or device, and one Android emulator or device. SC-013 needs a mid-range Android phone released in the last three years.

Setup. Run every command in this guide from the repository root.

```bash
cd foundations && flutter pub get
```

```bash
cd core && flutter pub get
```

Core ships no backend and no mocked responses (FR-079). The automated suites run the real API client against an in-process test server on the loopback address.

## V1. Package boundaries and dependency audit (SC-009, SC-020)

```bash
cd core && flutter pub deps --no-dev --style=compact
```

**Expected**: `foundations` resolves from git at `v0.5.0`, with `switchable_state` 0.2.0. No vendor SDK (no `firebase_*` package), no micro app package, no App Shell, and no `switchable_state_*` adapter appears.

```bash
cd core && flutter test test/architecture
```

**Expected**: all pass:

- the dependency allow-list from [contracts/public-surface.md](contracts/public-surface.md#dependencies);
- no mutable `static` field in `lib/`.

```bash
cd foundations && git diff --stat v0.4.0 v0.5.0 -- lib test example
```

**Expected** (SC-020):

- in `lib/`, only the documentation of `SessionContext` changes. No file, export, or signature is added or changed, and there are no session types;
- in `test/`, only the pin check changes, to expect `switchable_state` 0.2.0;
- in `example/`, only `pubspec.yaml` changes, for the 0.2 adapter.

```bash
cd foundations && flutter test
```

**Expected**: all pass, including the pin check for `switchable_state` 0.2.0.

## V2. Static quality and documentation (SC-015)

Run each command in `foundations` and `core`:

```bash
flutter analyze
```

```bash
dart doc --dry-run
```

**Expected**: 0 issues and 0 documentation warnings. Every public declaration has a house-style doc comment, with no spec IDs.

## V3. One bootstrap, with or without the host's implementations (US1, SC-001, SC-002, SC-010, SC-019)

```bash
cd core && flutter test test/bootstrap
```

**Expected**: all pass:

- `CoreBootstrap.run`, given `tester.pumpWidget` as its runner, calls it once with the first screen;
- the host's implementations of the Foundations contracts are used as passed, each call carrying `micro_app_id`, and Core's defaults are used for the ones left `null`;
- an uncaught asynchronous error from a micro app's code reaches the crash reporter in use through the guarded zone, with reason `uncaught`;
- every micro app's context, and each of its 12 capabilities, is registered in `Injector.I` under its id before its `initialize()` runs, in order;
- the startup summary lists each capability's implementation by type name, shows `CoreAnalytics` and the other defaults for a concern the host didn't pass, and warns for production that runs analytics or crash reporting on Core's defaults;
- wiring mistakes stop startup with one exception that names every problem, which also reaches crash reporting;
- every stand-in and stub in production stops startup (SC-019);
- replacing one capability changes one configuration entry (SC-010);
- a failing `initialize` passes the exception screen to the runner, and retry passes the new app;
- teardown runs in reverse order, disposes Core's own defaults but not the host's implementations, and leaves nothing for a second start;
- two runtimes started one after the other in one test share nothing, and a second started while the first is live stops with `InjectorAlreadyInitializedException`;
- a new brand value shows on the next frame.

```bash
cd core && flutter test test/sample_hosts
```

**Expected**: all pass. The sample micro apps from `test/support/` start with Core's console implementations, and again with recording implementations of the four Foundations contracts, standing in for the App Shell's (FR-077).

```bash
diff core/test/support/sample_startup.dart core/test/support/sample_startup_with_implementations.dart
```

**Expected**: the second file only adds lines: the import of the recording implementations, and the four entries `analytics:`, `crashReporter:`, `logger:`, and `featureFlags:` (SC-001). The first passes none, as a micro app example's startup does. Both import the sample micro apps the same way, so no other line changes.

```bash
grep -v -e '^[[:space:]]*$' -e 'standIns\|SampleStandIns\|stand_ins' core/test/support/sample_startup.dart | wc -l
```

**Expected**: at most 30. The stub and the stand-ins live in `test/support/stand_ins.dart`, and the lines that pass them are left out of the count, because SC-002 doesn't count stubs. The first micro app example repeats this count on its own startup.

Dependency injection and the host type ([contracts/dependency-injection.md](contracts/dependency-injection.md)):

```bash
cd foundations && flutter test test/injection test/micro_app test/architecture
cd core && flutter test test/injection test/bootstrap/host_type_test.dart test/bootstrap/injector_lifecycle_test.dart test/architecture
```

**Expected**: all pass:

- `Injector.I` throws `InjectorNotInitializedException` before a host initializes an injector, a second `Injector.init` throws `InjectorAlreadyInitializedException`, and a stale `InjectorInstance` empties nothing;
- during a run, `Injector.I.get<MicroAppContext>(instanceName: 'accounts')!.analytics` and `Injector.I.get<Analytics>(instanceName: 'accounts')` are the same instance, and `Injector.I.get<Analytics>()` is `null`;
- `Injector.I.reset()` keeps every context and capability, and after `dispose` no injector is initialized;
- with `CoreHostType.appShell`, overriding or unregistering a context or capability under a micro app's id has no effect and prints one warning, and `overrides` is ignored with one warning; a micro app's own types can still be overridden;
- with `CoreHostType.example`, an unnamed override reaches Core and every micro app, a named one reaches only that micro app, through both lookups, and each prints one `overrode` line;
- a runtime override of `ApiClient` in an example also changes `context.apiClient`, and a replaced store still accepts only the micro app's declared keys (SC-011);
- no file in `core/lib/` uses `GetIt.I` or `GetIt.instance`, and Foundations' only global is `Injector._current`.

## V4. Startup time (SC-013)

**In the first host.** Core has no app to measure, so the first host that adopts Core runs this from its own repository, with an integration test that starts Core:

```bash
flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/startup_time_test.dart -d <mid-range-android-device>
```

**Expected**: the test reports Core's own startup work, from the call to `CoreBootstrap.run` to the first rasterized frame minus the micro apps' `initialize` time and network waits, at 500 ms or less. Profile mode compiles like a release build and adds the timeline, which is how Flutter measures release performance.

## V5. Console output, once and masked (US2, SC-004, SC-005, SC-006, SC-016)

```bash
cd core && flutter test test/console test/implementations/telemetry
```

**Expected**: all pass:

- each record matches [contracts/console-lines.md](contracts/console-lines.md);
- a run that triggers every type of call prints each event exactly once. The guarded zone's `print` hook is read as well, and no library line appears apart from the framework's own error report (SC-004);
- with Core's console implementations, 0 calls leave the process for any analytics, crash reporting, or flag vendor, and `core` depends on no vendor SDK (SC-005);
- the audit passes known fake tokens and passwords through a run with Core's defaults and a run with recording implementations, with a test session stream that signs users in and out, and finds 0 of them in any record, log entry, analytics event, crash report, breadcrumb, trace, or session state, printed or handed over (SC-006);
- with the release flag set and the production environment, 0 records print, the framework's report is suppressed, and a `print` call from a sample micro app is dropped too (SC-016).

**In the first host**, manually: run it in development, and trigger one of each call: event, screen view, handled error, uncaught asynchronous error, framework error, log entry, flag change, backend call, and inter-module call.

**Expected**: each prints its record once, with the right tag, the calling micro app as owner, and masked credentials. The framework error also shows the framework's own report.

Then run the host's production startup, with no stand-ins and `AppInfoEnvironment.production`, as a release build:

```bash
flutter run --release -t <the host's production entry point>
```

**Expected**: the device log shows no Core record and no framework error report, even after an error triggers (SC-016).

## V6. Inter-module communication and stubs (US3, SC-007, SC-011)

```bash
cd core && flutter test test/implementations/inter_module
```

**Expected**: all pass:

- Foundations' conformance cases C01–C17, each against a fresh instance (SC-007);
- a registration after startup throws `CoreEndpointRegistrationClosedException` and changes nothing (SC-011);
- a throwing provider gives 500, with the error reported to the owner;
- traces record the name, duration, and status only;
- the debug payload check names the endpoint;
- a stub answers with `(stub)` records, and a missing required parameter never reaches it;
- a stub at an included micro app's address stops startup.

## V7. Router and navigator (US4, SC-008)

```bash
cd core && flutter test test/implementations/routing
```

**Expected**: every behavior of Foundations' `reference_router_test.dart` passes against Core's navigator. The guard rules G1–G5, the not-found screen, full-screen dialogs, and group state all pass ([contracts/routing.md](contracts/routing.md)). Every route the sample micro apps declare opens both by path and by a deep link URI given to the router (SC-008):

- `/accounts/details/42?tab=movements` opens the details screen with `accountId = "42"` and `tab = "movements"`;
- signed out, sign-in comes first, then the details;
- an unknown path shows the not-found screen.

**In the first host**, with its own deep link scheme registered:

```bash
xcrun simctl openurl booted "<scheme>://app/<a declared path>"
```

```bash
adb shell am start -a android.intent.action.VIEW -d "<scheme>://app/<a declared path>"
```

**Expected**: the same screens open as in Core's tests, for every route the host's micro apps declare (SC-008).

## V8. Session and API client (US5, SC-006, SC-018, SC-021–SC-025)

```bash
cd core && flutter test test/implementations/session test/implementations/api
```

**Expected**: all pass. Session tests drive Core with a test `StreamController<SessionState>`, which stands in for the auth micro app and isn't a mocked backend. API tests run against the loopback test server:

- the exception classification table ([contracts/api-client.md](contracts/api-client.md#exception-classification-fr-051)), never a throw;
- calls carry the host's headers and no token of Core's own, and a 401 returns `unauthorized` with no refresh and no resend;
- fake API interceptors run in list order after the API headers: a header they set, `Authorization` included, reaches the loopback server and shows masked in every record (SC-027); one that stops the call sends no request and returns its exception; one that throws returns `unknown` with a warning that names it;
- an API header reaches every call, no record shows its value, and a failing provider is skipped with a warning (SC-024);
- Core listens to the stream before any micro app initializes, and `current` reads signed out until the first state arrives;
- the first screen opens with the first state when it arrives within 5 seconds, and otherwise opens signed out after 5 seconds with one warning, then applies the late state (SC-021);
- a state equal to the current one notifies no listener, and every other state notifies each listener once (SC-023);
- a stream error or the end of the stream keeps the last state, reaches no micro app as an error, and prints one warning (SC-022);
- every micro app context's `session` is the same instance, and none exposes a token;
- each change sets or clears the crash user identifier and prints one `session` record with only the user id;
- a session that ends on a guarded route sends the user to the sign-in path, and the next sign-in lands on the initial location (SC-025);
- an example's own stream reproduces signed out, signed in, another user, and expired, with no change to the micro app (SC-018);
- without a stream, the session stays signed out, and teardown cancels the subscription;
- a test app wrapper sits above every route opened by navigation and by deep link, inside Core's texts and theme, with the first wrapper outermost (SC-028); a test wrapper that publishes a signed-out state on a lifecycle resume sends a user on a guarded route to the sign-in path.

## V9. Storage, permissions, app information, and reinstall (US6, SC-011, SC-026)

```bash
cd core && flutter test test/implementations/storage test/implementations/permissions
```

**Expected**: all pass:

- an undeclared key fails with `undeclaredKey` and changes nothing (SC-011);
- platform exceptions map onto Foundations' types;
- the install id check wipes the secure store when the ids differ;
- every permission maps per the [table](contracts/device-and-storage.md#device-permissions-fr-060-fr-061), with `unsupported` where a platform lacks it;
- the stand-in answers and prints `(stand-in)`.

**In the first host**, an integration test on a device:

```bash
flutter test integration_test/storage_test.dart -d <device>
```

**Expected**: values persist across a restart, and secure values sit in the platform's secure storage.

**Manual reinstall check (SC-026), in the first host**, on iOS and on Android:

1. Run the host, and sign in through its auth micro app, which keeps the session in the secure store.
2. With one of its micro apps, write a secure value.
3. Delete the app, then install and launch it again.

**Expected**: the app starts signed out, and that micro app reads no earlier secure value.

On Android, repeat after `adb shell bmgr backupnow <applicationId>`, so the reinstall restores a backup. The result must be the same. The encrypted iOS backup restored onto the same device is the open case in the plan's risks.

## V10. Host implementations and error capture (US7, SC-012, SC-016)

```bash
cd core && flutter test test/implementations/telemetry
```

**Expected**: all pass, against recording implementations of the four Foundations contracts:

- uncaught framework, asynchronous, and isolate errors reach `recordError` with reason `uncaught` and the active route and its micro app in the context, and a failing `initialize` reaches it with the micro app's id, with quoted input removed (SC-012);
- handled errors carry `micro_app_id`, the reason, and the context on that call only;
- `setUserIdentifier` follows each session change;
- reads of `CoreFeatureFlags` never wait, fall back to the default once per key with one record, and each `set` or `remove` logs and notifies `changes`;
- a throwing implementation never fails the micro app's call, and prints one warning;
- each record of Core's defaults prints once, and a host's implementation gets no record printed for it (SC-004).

The vendor side of these contracts, Firebase's own calls, is verified in the App Shell's feature ([research R27](research.md#r27-guidance-for-the-app-shells-firebase-implementations)).

## V11. State-management adapters (SC-014)

```bash
cd core && flutter test test/state_management
```

**Expected**: the `switchable_state_test` 0.2.0 suite passes 100% on `switchable_state_riverpod` and `switchable_state_bloc` 0.2.x.

## V12. Developer onboarding (SC-003)

**In the first micro app that adopts Core.** On a machine that already has the Flutter toolchain and no copy of this project, time these steps: clone that micro app's repository on its own, then run its example from the clone:

```bash
cd <micro app repository>/example && flutter run
```

**Expected**: the example runs in under 15 minutes, with no Firebase project, key, or configuration file. Core and Foundations arrive by their git tags, so no other repository is needed.

## Traceability

| Check | User stories | Success criteria |
|-------|--------------|------------------|
| V1 | US1 | SC-009, SC-020 |
| V2 | all | SC-015 |
| V3 | US1 | SC-001, SC-002, SC-010, SC-019 |
| V4 | US1 | SC-013 |
| V5 | US2 | SC-004, SC-005, SC-006, SC-016 |
| V6 | US3 | SC-007, SC-011 |
| V7 | US4 | SC-008 |
| V8 | US5 | SC-006, SC-018, SC-021, SC-022, SC-023, SC-024, SC-025 |
| V9 | US6 | SC-011, SC-026 |
| V10 | US7 | SC-012, SC-016 |
| V11 | US1 | SC-014 |
| V12 | US1 | SC-003 |