# Quickstart: Validating the Auth Micro App, Its Example, and `core_kit`

These scenarios prove the feature works end to end. Each names the spec items it validates. The contracts and the data model hold the details; this guide only says what to run and what to expect.

## Prerequisites

- Flutter 3.47 stable and Dart 3.13 (this machine: Flutter 3.47.9, Dart 3.13.7).
- Xcode with an iOS simulator, or Android Studio with an emulator, for V6–V8.
- A clone of the container, with access to the public module repositories.
- Nothing else: no backend, account, key, or configuration file (FR-050).

```bash
git clone https://github.com/EugenioTesio/modular-flutter-app-container.git
```

```bash
cd modular-flutter-app-container && git submodule update --init auth-microapp core
```

## V1. Repositories and the container (FR-001–FR-004, FR-051, US1 scenario 1)

```bash
git submodule status auth-microapp core
```

```bash
git -C auth-microapp describe --tags && git -C core describe --tags
```

**Expect**:
- `auth-microapp` is checked out at `v0.1.0`, and `core` at `core_kit-v0.1.0`, the commits the container pins. `.gitmodules` lists `auth-microapp` with `branch = main`, and has no `core-kit` entry.
- The auth repository has `README.md`, `CHANGELOG.md`, `CLAUDE.md`, `analysis_options.yaml`, `.gitignore`, and `.github/pull_request_template.md`.
- `core/packages/core_kit/` has `README.md`, `CHANGELOG.md`, `CLAUDE.md`, and `analysis_options.yaml`.

## V2. Dependency and layer audit (FR-005, FR-007, FR-052, SC-006)

```bash
cd auth-microapp && flutter test test/architecture
```

```bash
cd core/packages/core_kit && flutter test test/architecture
```

**Expect**:
- `auth_microapp` has exactly 2 runtime dependencies, `flutter` and `foundations` at `v0.7.0`, and 0 files under `lib/` that import Core, `core_kit`, or another micro app. Core appears only under `dev_dependencies`.
- The layer rules of [research R3](research.md#r3-clean-architecture-layout-and-the-test-that-enforces-it) hold: the domain imports only itself, `exceptions/`, and Foundations, except `domain/mappers/`, which also imports `data/models/`; the presentation layer imports nothing under `data/`.
- `core_kit` depends at runtime only on `flutter`, `core` by the path `../..`, and `auth_microapp` at `v0.1.0`.

## V3. Static quality and documentation (FR-062, SC-009)

Run in `auth-microapp/`, `auth-microapp/example/`, `core/packages/core_kit/`, and `core/`, where Core's analysis skips the nested package:

```bash
flutter analyze && dart doc --dry-run
```

**Expect**: 0 issues from both, in every folder. Every public declaration has house-style dartdoc, with no spec IDs.

## V4. The auth micro app's suites (US2–US5, US7, SC-003, SC-004, SC-007, SC-008, SC-010, SC-012)

```bash
cd auth-microapp && flutter test
```

**Expect**: every suite passes. Every test is written in Gherkin notation. Highlights:

| Suite | Proves |
|-------|--------|
| `presentation/sign_in/` | every row of the [screen contract](contracts/sign-in-screen.md#behavior), the guideline checks, and no overflow at 200% text on 320 × 568 (US2, SC-010) |
| `domain/` and `data/repositories/` | restore within 1 s of initialize on the fake store; expired, unreadable, incomplete, and unknown-format sessions deleted; rotation; identity updates (US3, SC-003, SC-004) |
| `presentation/api/` | rules C1–C12 and E1–E8 of the [API call interceptor](contracts/auth-micro-app.md#the-api-call-interceptor); 10 concurrent calls cause 1 renewal; 10 calls that come back `401` together cause 1 renewal and 10 retries; a renewal that answers after sign-out is discarded and its tokens revoked (US4, US5 scenario 6, SC-008) |
| `presentation/session/` | rules SS1–SS5; a second listener after a cancel gets the current state after the next `initialize` (US3 scenario 7) |
| `domain/use_cases/check_expiry_test.dart` and `micro_app/` | rules W1–W5 of the [expiry check](contracts/auth-micro-app.md#the-expiry-check) with a controlled clock (US3 scenarios 4–5) |
| `domain/use_cases/sign_out_test.dart` and `presentation/inter_module/` | rules SO1–SO4 and the endpoint; with a revocation that never answers, `Unauthenticated()` is published within 2 s (US5, SC-012) |
| `data/data_sources/` | rules DM1–DM8 of the [demo](contracts/remote-data-source.md#behavior) |
| `micro_app/` | the `MicroApp` contract, the production refusal, and `initialize` again after `dispose` (FR-031, FR-037) |
| the same domain and presentation suites, run with `ScriptedRemoteDataSource` | pass unchanged, with 0 domain or presentation files changed (US7, SC-007) |

## V5. Privacy audit (FR-058–FR-061, SC-005)

```bash
cd auth-microapp && flutter test test/privacy
```

```bash
cd core/packages/core_kit && flutter test test/integration
```

**Expect**: across every recorded log, console line, analytics event, crash report, session state, inter-module answer, and on-screen message, 0 contain `demo-pass-1`, `demo-pass-2`, any issued `demo-at-` or `demo-rt-` token, or a typed username. In `core_kit`, Core's own "sent" records show `Authorization` masked.

## V6. Run the example (US1, US2, SC-001, SC-002)

```bash
cd auth-microapp/example && flutter run
```

**Expect**:
1. Core's startup summary in the debug log names the development environment, each capability's implementation (Core's defaults for the four cross-cutting ones), and the micro apps in order: `auth`, then `sample` (US1 scenarios 3–4).
2. The first screen is the sign-in screen, because `/sample` needs sign-in. From a fresh clone, this takes under 10 minutes (SC-001).
3. Sign in as `ada` / `demo-pass-1`. Progress shows for about 0.8 s, then the sample screen shows "Ada Demo" and `ada@example.com`, in under 30 seconds (SC-002).
4. Each error username shows its message: `demo.locked` (contact support, password cleared), `demo.offline` (can't reach the server, both fields kept), `demo.error` (general message), and a wrong password (incorrect, password cleared). Empty fields show their own messages and send nothing.

## V7. Renewal, expiry, sign-out, and switching users in the example (US3–US5)

With the auth micro app's demo lifetimes (60 s access, 5 min refresh):

1. Signed in, tap "Send a test call" at once. **Expect**: the outcome is `noConnectivity`, and Core's log shows the call with `Authorization` masked, owned by `sample` (US4 scenario 1).
2. Wait 40 seconds and tap again. **Expect**: the auth micro app logs "Access token renewed" before the call, and the call goes out with the new token, masked (US4 scenario 3). A `401` can't be seen here, because the `.invalid` address never answers: the retry after a `401` (US4 scenario 8) is proven by the interceptor's tests, by Core's tests, and by `core_kit`'s loopback test, where a call's `(retry)` record follows its first under the same call id.
3. Send the app to the background for more than 5 minutes with no call, and bring it back. **Expect**: the sign-in screen, and after signing in, the sample screen, the initial location (US3 scenario 4).
4. Tap "Sign out". **Expect**: the sign-in screen within 2 seconds (US5 scenario 1, SC-012).
5. Sign in as `grace` / `demo-pass-2`. **Expect**: the sample screen shows Grace Demo (US5 scenario 5).

## V8. Device checks (manual)

On an iOS simulator and an Android emulator:

| Check | Steps | Expect | Spec |
|-------|-------|--------|------|
| Restart within the refresh lifetime | sign in, stop the app, start it within 5 minutes | the sample screen opens with no sign-in screen | US3 scenario 1, SC-003 |
| Restart after it | sign in, stop the app, wait more than 5 minutes, start it | the sign-in screen | US3 scenario 2, SC-003 |
| Restart after a renewal | sign in, tap "Send a test call" 2 minutes later (a renewal), stop the app, start it 6 minutes after signing in | signed in: the first refresh token expired at 5 minutes, the renewed one lasts until 7 | US3 scenario 8 |
| Reinstall | sign in, uninstall, install, start | the sign-in screen | US3 scenario 6 |
| Autofill | save `ada` in the platform's password manager, focus the fields | the password manager offers to fill both | US2 scenario 11 |
| Screen reader | VoiceOver or TalkBack across the screen, then a wrong password | every control is read with its label, and the message is announced | US2 scenario 9 |
| Largest text | the system's largest text size | nothing is cut off or overlaps, and every control can be reached by scrolling | US2 scenario 10, SC-010 |

## V9. `core_kit` (US6, SC-013)

```bash
cd core/packages/core_kit && flutter test
```

**Expect**: every suite in the [core_kit contract](contracts/core-kit.md#tests-fr-056) passes:
- the wiring order;
- the conflicts;
- the guard;
- the session in every micro app;
- the token at a loopback server, with a host interceptor's `Authorization` replaced;
- the lifecycle watcher, and the resume check that sends the user to sign-in;
- sign-out;
- the production refusal;
- the retry;
- the single import of `test/support/sample_host_startup.dart`. A host adds sign-in with 1 dependency change, `core_kit` in place of `core`, and 1 call, `.withAuth()` (SC-013).

## V10. The demo data source is refused in production (FR-031, US1 scenario 5, US6 scenario 5)

```bash
cd auth-microapp/example && flutter run --dart-define=AUTH_EXAMPLE_ENVIRONMENT=production
```

**Expect**: no sign-in screen. Startup stops, and the example's "startup failed" screen shows Core's details, which name `AuthDemoDataSourceInProductionException` and `AuthDemoRemoteDataSource`. "Try again" fails the same way. `core_kit`'s `integration/production_test.dart` proves the same for `.withAuth()` with no data source.

## V11. Foundations and the Core package change only to deliver Equatable and the API call interceptor contract (FR-066, SC-011)

```bash
git diff main --stat -- foundations
```

```bash
git -C core diff --stat v0.3.0 core_kit-v0.1.0 -- lib pubspec.yaml test
```

```bash
cd core && flutter test
```

**Expect**:
- The `foundations` diff shows the pointer moving from `v0.5.0` to `v0.7.0`, which only adds `equatable` and the API call interceptor contract. No output from the Core diff.
- The `core` pointer moves to `core_kit-v0.1.0`. `git -C core diff --stat v0.3.0 core_kit-v0.1.0` lists only `packages/core_kit/`, `analysis_options.yaml`, and `README.md`.
- Core's own suites pass as they did at `v0.3.0`.

## Traceability

| Spec item | Validated in |
|-----------|--------------|
| US1 | V1, V2, V6, V10 |
| US2 | V4, V6, V8 |
| US3 | V4, V7, V8, V9 |
| US4 | V4, V7, V9 |
| US5 | V4, V7, V9 |
| US6 | V9, V10 |
| US7 | V2, V4 |
| SC-001, SC-002 | V6 |
| SC-003 | V4, V8 |
| SC-004 | V4 |
| SC-005 | V5 |
| SC-006 | V2 |
| SC-007 | V4 |
| SC-008 | V4 |
| SC-009 | V3, V4, V9 |
| SC-010 | V4, V8 |
| SC-011 | V11 |
| SC-012 | V4, V7 |
| SC-013 | V9 |
