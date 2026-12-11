# Validation Report: Core Module

Results of the checks in [quickstart.md](quickstart.md), run on 2026-12-11 on macOS, Flutter 3.47 stable, from branch `003-core-module` of the container and Core. Foundations PR #5 was merged and tagged `v0.5.0` (merge commit `84274dd`) the same day. After that, `core/pubspec_overrides.yaml` was removed and Core resolves Foundations from git at `v0.5.0`. The full Core suite, `flutter analyze`, and `dart doc --dry-run` were run again against the tag.

## Summary

| Check | Result | Notes |
|-------|--------|-------|
| V1. Package boundaries | Pass, with one finding | Foundations resolves from git at `v0.5.0`. The `v0.4.0..v0.5.0` diff is larger than SC-020's wording allows; see below. |
| V2. Static quality | Pass | 0 issues and 0 documentation warnings in both packages. |
| V3. One bootstrap | Pass | |
| V5. Console output | Pass (automated) | The on-device part belongs to the first host. |
| V6. Inter-module | Pass | |
| V7. Router and navigator | Pass (automated) | The deep links on a device belong to the first host. |
| V8. Session and API client | Pass | |
| V9. Storage and permissions | Pass (automated) | The device integration test and the reinstall check belong to the first host. |
| V10. Host implementations and error capture | Pass | |
| V11. State-management adapters | Pass | |
| V4, V12 | Handed to the first host | |

The full Core suite passes: 457 tests, against the `v0.5.0` tag. Foundations' suite passes: 276 tests.

## V1. Package boundaries and dependency audit

- `flutter pub deps --no-dev --style=compact` in `core/`: `foundations` 0.5.0, resolved from git at `v0.5.0` (`84274dd`), with `design_system` 0.4.0 and `switchable_state` 0.2.0. No `firebase_*` package, micro app, App Shell, or `switchable_state_*` adapter appears. **Pass**.
- `flutter test test/architecture` in `core/`: 13 tests pass. They cover the dependency allow-list, no mutable static fields or get_it globals, and the public surface: the exports match the contract, no name clashes with Foundations, no capability is added to `MicroAppContext`, and no mocked backend response is exported.
- `git diff --stat v0.4.0 v0.5.0 -- lib test example` in `foundations/`: 55 files change. No session type is added: `SessionContext`, `SessionState`, and `UserIdentity` change in documentation only. **Finding**: SC-020 says 0.5.0 "changes 0 existing Foundations contracts", and V1 expects only the session documentation to change in `lib/`. That wording predates research R30 and R32. The release also carries the changes that [contracts/public-surface.md](contracts/public-surface.md) lists for 0.5.0: the "failure" to "exception" renames, the injector contracts and the `Injector` access point, `MicroAppContext.registerIn` and `copyWith`, and `MicroApp.initialize` with no parameters. The example gains its own injector. The diff matches public-surface.md. SC-020 and V1's expectation weren't updated to match.
- `flutter test` in `foundations/`: 276 tests pass, including the pin check for `switchable_state` 0.2.0.

## V2. Static quality and documentation

| Package | `flutter analyze` | `dart doc --dry-run` |
|---------|-------------------|----------------------|
| `core` | No issues found | 0 warnings, 0 errors |
| `foundations` | No issues found | 0 warnings, 0 errors |

Neither `core/lib/` nor `foundations/lib/` contains a spec ID. Every type that `core.dart` exports has the house-style doc comment, with a "Use this" paragraph and a usage example.

## V3. One bootstrap, with or without the host's implementations

- `flutter test test/bootstrap`: 55 tests pass.
- `flutter test test/sample_hosts`: 5 tests pass. The transfers sample starts with Core's console implementations and with recording implementations, in both cases with the stand-ins from `test/support/stand_ins.dart`: the stub for `/accounts/v1/balances` answers in place of the accounts micro app, the permissions stand-in answers the camera request, and the micro app's session follows the test session stream.
- `diff sample_startup.dart sample_startup_with_implementations.dart`: the second file only adds lines (a comment line, the recording implementations' import and parameter, and the four entries).
- Startup line count (SC-002): 30 lines, not counting blank lines or the 5 lines that pass the stand-ins. With them the file has 35 non-blank lines. The quickstart's count command now leaves the stand-in lines out, as SC-002 says.
- `flutter test test/injection`: 17 tests pass.

## V5. Console output, once and masked

`flutter test test/console test/implementations/telemetry`: 91 tests pass, including:

- `exactly_once_test.dart`: an event, a screen view, a handled error, an uncaught asynchronous error, a framework error, a log entry, a flag change, a backend call, and an inter-module call each log their records exactly once and name their micro app. A backend or inter-module call logs a request record and an outcome record. Nothing reaches the zone's `print` hook, and the framework's own report is presented once. The telemetry calls make no backend or vendor call.
- `credential_audit_test.dart`: a fake access token, refresh token, password, and PIN pass through a sign-in call, a refresh call, an inter-module call, a handled error, and an uncaught error. The test session stream signs a user in, switches users, and signs out. This runs once with Core's console implementations and once with recording implementations. None of the secrets appears in any record, printed line, recorded call, or session state. The `Authorization` header and the sensitive fields show as `***`.
- `production_release_test.dart`: a release build of production logs nothing and drops printed lines.

**In the first host**: the manual run of one call of each type, and the release build of production on a device.

## V6. Inter-module communication and stubs

`flutter test test/implementations/inter_module`: 45 tests pass.

## V7. Router and navigator

`flutter test test/implementations/routing`: 60 tests pass.

**In the first host**: opening deep links with `xcrun simctl openurl` and `adb shell am start`.

## V8. Session and API client

`flutter test test/implementations/session test/implementations/api`: 65 tests pass.

## V9. Storage, permissions, app information, and reinstall (automated part)

`flutter test test/implementations/storage test/implementations/permissions`: 36 tests pass.

**In the first host**: `integration_test/storage_test.dart` on a device, and the manual reinstall check on iOS and Android (SC-026).

## V10. Host implementations and error capture

`flutter test test/implementations/telemetry`: 47 tests pass.

## V11. State-management adapters

`flutter test test/state_management`: 68 tests pass.

## Handed to the first host that adopts Core

The first host that adopts Core, the App Shell or a micro app's example, runs these checks as part of its own feature:

| Check | Success criteria | What to run |
|-------|------------------|-------------|
| V4. Startup time | SC-013 | Time to the first screen on a mid-range Android phone. |
| V5, on a device | SC-004, SC-016 | One call of each type in development, then a release build of production showing no Core record. |
| V7, on a device | SC-008 | Every declared route opened by a deep link on iOS and Android. |
| V9, on a device | SC-026 | The storage integration test, and the reinstall check, with and without an Android backup. |
| V12. Developer onboarding | SC-003 | A clean clone of a micro app's repository runs its example in under 15 minutes, with no vendor setup. |
