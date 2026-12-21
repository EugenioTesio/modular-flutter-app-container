---

description: "Task list for the auth micro app, its Core example, and core_kit"
---

# Tasks: Auth Micro App, Its Core Example, and `core_kit`

**Input**: Design documents from `specs/004-auth-microapp/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md)

**Tests**: The spec requires them. FR-064 asks for Gherkin tests of every behavior, and SC-009 asks for at least one automated test per acceptance scenario. In each story, write the tests first and see them fail, then implement.

**Organization**: Tasks are grouped by user story. Execution order differs from priority in one place: **US7 (P3) runs before US6 (P2)**. `core_kit` pins the auth micro app's `v0.1.0`, and that release should already carry US7's layer guard, so a layer fix never forces a second release and a second pin (see [Dependencies](#dependencies--execution-order)).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel: a different file, and no dependency on a task that isn't done.
- **[Story]**: the user story the task serves (US1–US7). Setup, Foundational, release, and container tasks have none.
- Each description names the exact files.

## Path Conventions

- Paths are relative to the container's root:
  - `auth-microapp/`: the repository `modular-flutter-app-auth-microapp`, package `auth_microapp`;
  - `auth-microapp/example/`: its example app;
  - `core/packages/core_kit/`: package `core_kit`, inside Core's repository `modular-flutter-app-core`, which is the existing `core/` submodule.
- `test/` mirrors `lib/src/` in each package ([plan](plan.md#project-structure)).

## Conventions every task follows

- **Documentation**: every public declaration gets house-style dartdoc in the same change (container `CLAUDE.md`). Public docs carry no spec IDs. `flutter analyze` and `dart doc --dry-run` stay at 0 issues.
- **Names**:
  - error types end in `…Exception` and live in `lib/src/exceptions/`, one file each;
  - classifications say "type", never "kind", and error names say "exception", never "failure";
  - names are scoped to their feature (`Auth…`, `CoreKit…`, `Example…`);
  - there are no loose top-level helpers: use static members of a class.
- **Tests** are written in Gherkin notation. Core is a development dependency of the auth micro app, so tests that need a host run on the real Core through `AuthTestHost` (T036), and unit tests pass Core's `CoreAppLogger`, `CoreAnalytics`, and `CoreCrashReporter` directly. `test/support/` keeps only what Core can't provide ([research R18](research.md#r18-test-strategy)):

  ```dart
  // Feature: Sign-in screen
  void main() {
    group('Given the sign-in screen', () {
      testWidgets('When the user submits with both fields empty, '
          'Then nothing is sent and each field shows its message', (tester) async {
        // Given
        final source = ScriptedRemoteDataSource();
        await AuthTestHost.start(tester, dataSource: source); // Core's guard opens the sign-in screen
        // When
        await tester.tap(find.text('Sign in').last);
        await tester.pump();
        // Then
        expect(source.signInCalls, isEmpty);
        expect(find.text('Enter your username.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
      });
    });
  }
  ```

- **UI**: build with widget classes, never with methods that return widgets. Callbacks that Core's hooks require (`TransitionBuilder`, `CoreNotFoundBuilder`) only construct a widget class.
- **Privacy**: no password, token, or username may appear in any log, analytics event, crash report, session state, message, `toString`, or test output (FR-058). Core's telemetry streams and the probe micro app record every output for the privacy audit (T085).
- **Time**: a `DateTime Function() now` is injected everywhere ([research R7](research.md#r7-time-expiry-and-the-renewal-margin)). Tests use `ControlledClock` and `fake_async`.
- **Outward-facing steps** wait for the user's go-ahead: creating repositories, pushing, opening and merging pull requests, and tagging.

## Names these tasks introduce

FR-007 limits the domain to itself and Foundations' value types, so it can't log or send analytics. These internal names close the gaps the design documents leave. None of them is exported.

| Name | Layer | Why |
|------|-------|-----|
| `AuthSessionEvent` (sealed) | domain | The keeper reports restores, sign-ins, renewals, discarded late renewals, and session ends as events. |
| `AuthSessionTelemetry` | presentation | Turns those events into the logs and analytics of [research R15](research.md#r15-privacy-logs-and-analytics). |
| `AuthEndSessionUseCase` | domain | One end-of-session path for sign-out, expiry, and rejection: advance the epoch, delete, publish. |
| `AuthRenewalOutcome` (sealed) | domain | Separates a discarded late renewal (C8) from a rejection (C9), so a late answer never ends the next user's session. |
| `AuthStoredSessionException`, `AuthStoredSessionExceptionType` | exceptions | The local store's `unreadable`, `incomplete`, and `unknownFormat` ([research R6](research.md#r6-the-stored-session-one-key-versioned-json)). |
| `AuthApiCallInterceptor` | presentation | The internal implementation of Foundations' `ApiCallInterceptor`, so the public API names no internal type: `AuthMicroApp.apiCallInterceptor` is typed by the Foundations contract ([contracts/auth-micro-app.md](contracts/auth-micro-app.md#the-api-call-interceptor)). First built as `AuthApiCallInterceptorImpl` behind a public interface of the same name; T073c replaced both. |
| `ExampleConfiguration` | example | Builds the example's `CoreConfiguration`, so `main.dart` and the tests share it. |

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: the auth micro app's repository, its place in the container, its two `pubspec.yaml` files, and its test support.

- [X] T001 Ask the user to approve creating the auth micro app's public repository, then create it empty under the account that hosts the other modules ([research R1](research.md#r1-repositories-branches-and-release-order); GitHub `modular-flutter-app-auth-microapp`):

  ```bash
  gh repo create EugenioTesio/modular-flutter-app-auth-microapp --public --description "Auth micro app: sign-in, tokens, and the session for the modular Flutter app"
  ```

  *Done 2026-12-15. The user decided that `core_kit` is an internal package of Core's repository, so it gets no repository of its own. On 2026-12-15 the user placed it in `packages/core_kit/` of Core's repository, which Phase 10 builds.*

- [X] T002 Clone the empty repository to `auth-microapp/`. Seed its `main` with the development files of [research R19](research.md#r19-development-files-quality-and-documentation) (FR-003):
  - `auth-microapp/README.md`, a stub finished in T087;
  - `auth-microapp/CHANGELOG.md`, with `## 0.1.0 - Unreleased`;
  - `auth-microapp/CLAUDE.md`, which points to the container's conventions, as `foundations/CLAUDE.md` does;
  - `auth-microapp/analysis_options.yaml`, a copy of `core/analysis_options.yaml`;
  - `auth-microapp/.gitignore`, Flutter's, plus `pubspec_overrides.yaml`;
  - `auth-microapp/.github/pull_request_template.md`, a copy of Foundations' template.

  Commit, and push `main` once the user gives the go-ahead.

  ```bash
  git clone https://github.com/EugenioTesio/modular-flutter-app-auth-microapp.git auth-microapp
  ```

- [X] T003 Register the clone as a submodule on the container's `004-auth-microapp` branch, tracking `main` (FR-002). Then start the feature branch inside it. The release pin comes in T120.

  ```bash
  git submodule add -b main https://github.com/EugenioTesio/modular-flutter-app-auth-microapp.git auth-microapp
  ```

  ```bash
  git -C auth-microapp switch -c 004-auth-microapp
  ```

- [X] T004 Write `auth-microapp/pubspec.yaml`, with 2 runtime dependencies, Core as a development dependency only, and no `intl`, `clock`, or `flutter_localizations` ([research R2](research.md#r2-dependencies-and-developing-before-the-tags-exist), FR-005). Core `v0.2.0` pins Foundations `v0.6.0` too, so one copy resolves. Both were `v0.1.0` and `v0.5.0` until T034a and T034b moved them:

  ```yaml
  name: auth_microapp
  description: Micro app that signs the user in and out, keeps the tokens, and publishes the session.
  version: 0.1.0
  publish_to: none

  environment:
    sdk: ^3.13.0
    flutter: ">=3.47.0"

  dependencies:
    flutter:
      sdk: flutter
    foundations:
      git:
        url: https://github.com/EugenioTesio/modular-flutter-app-foundations.git
        ref: v0.6.0

  dev_dependencies:
    core: # the host the tests start; no file under lib/ imports it
      git:
        url: https://github.com/EugenioTesio/modular-flutter-app-core.git
        ref: v0.2.0
    fake_async: ^1.3.3
    flutter_lints: ^6.0.0
    flutter_test:
      sdk: flutter
    switchable_state_riverpod: ^0.2.0 # the state adapter Core starts with in tests
    yaml: ^3.1.4
  ```

- [X] T005 [P] Create the example app with `flutter create --platforms=android,ios --project-name auth_microapp_example auth-microapp/example`, remove the counter app, and copy `auth-microapp/analysis_options.yaml` into it. Set its dependencies in `auth-microapp/example/pubspec.yaml` ([contracts/example-host.md](contracts/example-host.md#layout), FR-045):

  ```yaml
  publish_to: none
  dependencies:
    auth_microapp:
      path: ..
    core:
      git:
        url: https://github.com/EugenioTesio/modular-flutter-app-core.git
        ref: v0.2.0
    flutter:
      sdk: flutter
    switchable_state_riverpod: ^0.2.0
  dev_dependencies:
    flutter_lints: ^6.0.0
    flutter_test:
      sdk: flutter
  ```

  No plugin doubles: the example's tests register in-memory stores through `CoreConfiguration.overrides` (T038).

- [X] T006 [P] Write the test support that needs no micro app, in `auth-microapp/test/support/` ([research R18](research.md#r18-test-strategy)). Nothing is copied from Foundations: Core's telemetry classes record every output, and T036's host starts the real Core.
  - `auth_test_store.dart`: `AuthTestStore implements SecureKeyValueStore`, in memory, because Core exports no in-memory store. It records each call, and fails a read, a write, or a delete on demand, with `StorageException` types `unreadable`, `unwritable`, and `undeletable`.
  - `controlled_clock.dart`: `final class ControlledClock { DateTime now(); void advance(Duration by); }`, in UTC.

  ```dart
  final class AuthTestStore implements SecureKeyValueStore {
    final Map<String, String> values = {};
    final List<String> calls = [];            // 'read auth.session', 'write auth.session', …
    StorageExceptionType? failReadsWith;
    StorageExceptionType? failWritesWith;
    StorageExceptionType? failDeletesWith;

    @override
    Future<Result<String?, StorageException>> read(String key) async {
      calls.add('read $key');
      return switch (failReadsWith) {
        final StorageExceptionType type => Err(StorageException(type: type, key: key)),
        null => Ok(values[key]),
      };
    }
    // write, delete, and containsKey follow the same shape.
  }
  ```

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: the domain and data layers, the session publisher, telemetry, and texts. Every story depends on them.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

### Types and contracts

- [X] T007 [P] Create `AuthException` and `AuthExceptionType` in `auth-microapp/lib/src/exceptions/auth_exception.dart`:
  - the fields are those of data-model.md `AuthException.type` and `AuthException.apiException`;
  - it has value equality, with hand-written `==` and `hashCode` over both fields (T034d);
  - `toString` names only the type, and the `ApiException`'s type when there is one ([contracts/remote-data-source.md](contracts/remote-data-source.md#authexception)).
- [X] T008 [P] Create the internal `AuthStoredSessionException` and `AuthStoredSessionExceptionType { unreadable, incomplete, unknownFormat }` in `auth-microapp/lib/src/exceptions/auth_stored_session_exception.dart`. Its `toString` names the type only, never the stored value.
- [X] T009 [P] Create `AuthCredentials` in `auth-microapp/lib/src/domain/entities/auth_credentials.dart`, following data-model.md `AuthCredentials.username` and `AuthCredentials.password`. Its `toString` is `AuthCredentials(username: present, password: present)`.
- [X] T010 [P] Create `AuthTokens` in `auth-microapp/lib/src/domain/entities/auth_tokens.dart`. It follows data-model.md `AuthTokens.accessToken`, `AuthTokens.accessTokenExpiresAt`, `AuthTokens.refreshToken`, and `AuthTokens.refreshTokenExpiresAt`, and their derived rules:

  ```dart
  /// Time before expiry within which the access token is renewed.
  static const Duration renewalMargin = Duration(seconds: 30);

  /// Whether the access token expires more than [renewalMargin] after [now].
  bool isAccessTokenUsableAt(DateTime now) => accessTokenExpiresAt.isAfter(now.add(renewalMargin));

  /// Whether the refresh token expired at or before [now].
  bool isRefreshTokenExpiredAt(DateTime now) => !refreshTokenExpiresAt.isAfter(now);

  @override
  String toString() => 'AuthTokens(access: present, refresh: present)';
  ```

- [X] T011 [P] Create two files after T010:
  - `AuthSession` in `auth-microapp/lib/src/domain/entities/auth_session.dart`, following data-model.md `AuthSession.tokens` and `AuthSession.identity`. It keeps only `userId`, `displayName`, and `email` of the identity, and its `toString` shows presence only.
  - `AuthSessionEndReason { signedOut, expired, rejected }` in `auth-microapp/lib/src/domain/entities/auth_session_end_reason.dart`, with the values of data-model.md `AuthSessionEndReason`.
- [X] T012 [P] Create the public `AuthRemoteDataSource` in `auth-microapp/lib/src/data/data_sources/auth_remote_data_source.dart` and `AuthTokenModel` in `auth-microapp/lib/src/data/models/auth_token_model.dart` (after T007). Use the signatures, rules D1–D8, and `toString` of [contracts/remote-data-source.md](contracts/remote-data-source.md), and the fields of data-model.md `AuthTokenModel.accessToken`, `AuthTokenModel.accessTokenLifetimeSeconds`, `AuthTokenModel.refreshToken`, `AuthTokenModel.refreshTokenLifetimeSeconds`, and `AuthTokenModel.user`. Their validation is in T030; `fromJson`, `toJson`, and `AuthUserModel` came in T034c.
- [X] T013 [P] Create the internal sealed `AuthSessionEvent` in `auth-microapp/lib/src/domain/events/auth_session_event.dart` (after T007 and T011; it moved from `entities/` in T034d):

  ```dart
  sealed class AuthSessionEvent { const AuthSessionEvent(); } // each variant has hand-written == and hashCode (T034d)
  final class AuthSessionRestoredEvent extends AuthSessionEvent { const AuthSessionRestoredEvent({required this.signedIn}); final bool signedIn; }
  final class AuthSignedInEvent extends AuthSessionEvent { const AuthSignedInEvent(); }
  final class AuthSignInExceptionEvent extends AuthSessionEvent { const AuthSignInExceptionEvent(this.type); final AuthExceptionType type; }
  final class AuthTokensRenewedEvent extends AuthSessionEvent { const AuthTokensRenewedEvent({required this.refreshTokenRotated}); final bool refreshTokenRotated; }
  final class AuthLateRenewalDiscardedEvent extends AuthSessionEvent { const AuthLateRenewalDiscardedEvent(); }
  final class AuthSessionEndedEvent extends AuthSessionEvent { const AuthSessionEndedEvent(this.reason); final AuthSessionEndReason reason; }
  ```

- [X] T014 [P] Create the domain's port `AuthSessionRepository` in `auth-microapp/lib/src/domain/repositories/auth_session_repository.dart` (after T007, T009, and T011):

  ```dart
  /// Contract through which the domain reaches the backend and the stored session.
  abstract interface class AuthSessionRepository {
    /// Reads the stored session, or `null` when there is none or it was
    /// discarded (deleted, with a warning that names the cause).
    Future<AuthSession?> restore();

    /// Signs in, and returns the new session with its expiries computed on arrival. Stores nothing.
    Future<Result<AuthSession, AuthException>> signIn(AuthCredentials credentials);

    /// Renews [current]'s tokens, keeping its refresh token and identity when
    /// the answer brings none. Stores nothing.
    Future<Result<AuthSession, AuthException>> renew(AuthSession current);

    /// Stores [session]; a write that doesn't succeed is warned about and reported, never thrown.
    Future<void> save(AuthSession session);

    /// Deletes the stored session; a delete that doesn't succeed is warned about, never thrown.
    Future<void> delete();

    /// Revokes [tokens]; an outcome other than success is warned about by type, never thrown.
    Future<void> revoke(AuthTokens tokens);
  }
  ```

- [X] T015 [P] Create `ScriptedRemoteDataSource` in `auth-microapp/test/support/scripted_remote_data_source.dart` (after T012). It is the second, test-only implementation for SC-007:
  - answers are scripted per call, including a `Completer` for answers that a test releases later, and a revocation that never completes;
  - it records `signInCalls`, `renewCalls`, and `revokeCalls`;
  - it can throw on demand, so D1 can be tested.

### Tests for the foundation (write first, see them fail)

- [X] T016 [P] `auth-microapp/test/domain/auth_session_keeper_test.dart`: the epoch rises on every `begin` and `detach`, a state equal to the last one is never published, `restored` completes on `completeRestore` and is replaced on `resetRestore`, and `changes` and `events` never close.
- [X] T017 [P] Stored-session tests (the codec's test until T034c split it): `auth-microapp/test/data/models/auth_stored_session_model_test.dart` has the round trip through JSON in UTC, a missing, empty, or mistyped field giving a `FormatException` with no value in it, and `phoneNumber` and `customProperties` never written; `auth-microapp/test/data/local/auth_session_local_store_test.dart` has non-JSON giving `unreadable`, `version` 2 giving `unknownFormat`, and a missing field giving `incomplete`.
- [X] T018 [P] `auth-microapp/test/data/local/auth_session_local_store_test.dart`: reads, writes, and deletes only the key `auth.session`; a failed read gives `unreadable`, and a failed write or delete passes on the store's `StorageException`.
- [X] T019 [P] `auth-microapp/test/data/data_sources/auth_demo_remote_data_source_test.dart` covers rules DM1–DM7 ([contracts/remote-data-source.md](contracts/remote-data-source.md#behavior)):
  - both accounts, the three outcome usernames, and wrong credentials;
  - the token formats, and that tokens contain no user id, name, or email;
  - renewal across a "restart" (a new instance), rotation, and the old token retired;
  - expired, malformed, retired, and revoked tokens rejected;
  - the delay, under `fake_async`.
- [X] T020 [P] `auth-microapp/test/data/repositories/auth_session_repository_impl_test.dart`, with `AuthTestStore` and Core's `CoreAppLogger` and `CoreCrashReporter`, whose `entries` and `reports` it reads, covers:
  - expiries computed from lifetimes when the answer arrives;
  - an invalid token model or a throwing data source gives `backendError` (D1);
  - restore discards the stored session with a warning naming the cause, for each of `unreadable`, `incomplete`, `unknownFormat`, and `expired`;
  - save warns and records a handled error with the reason `auth session not stored` (FR-036);
  - delete and revoke warn by type only.
- [X] T021 [P] `auth-microapp/test/domain/use_cases/end_session_test.dart`: for each reason, the epoch advances before the delete, `Unauthenticated()` is published after the delete, `AuthSessionEndedEvent(reason)` is recorded, and a second call while signed out does nothing and returns `null`.
- [X] T022 [P] `auth-microapp/test/presentation/session/auth_session_publisher_test.dart` covers rules SS1, SS2, SS4, and SS5 ([contracts/auth-micro-app.md](contracts/auth-micro-app.md#the-session-stream)):
  - a listener that comes before the restore gets the restored state first;
  - one state per change, with no duplicates;
  - no error and no close;
  - two listeners at once.
- [X] T023 [P] `auth-microapp/test/presentation/analytics/auth_session_telemetry_test.dart`, with Core's `CoreAppLogger` and `CoreAnalytics`: each `AuthSessionEvent` produces exactly the log and analytics entries of [research R15](research.md#r15-privacy-logs-and-analytics), and nothing else.

### Implementation of the foundation

- [X] T024 Implement `AuthSessionKeeper` in `auth-microapp/lib/src/domain/auth_session_keeper.dart`. It follows data-model.md `AuthSessionKeeper.sessionState`, `AuthSessionKeeper.current`, `AuthSessionKeeper.epoch`, `AuthSessionKeeper.restored`, and `AuthSessionKeeper.events`, and publishes the states of data-model.md Session states published. Its interface, after T034e split it:

  ```dart
  final class AuthSessionKeeper {
    AuthSessionKeeper();                         // since T090a: no adapter
    void createSessionState(StateAdapter stateAdapter); // first call only: stateAdapter.create(const Unauthenticated())
    StateStore<SessionState> get sessionState;   // StateError before createSessionState; never closed
    AuthSession? get current;                  // with the tokens; never in a store
    int get epoch;
    Future<void> get restored;                 // read at call time: dispose replaces it
    Stream<AuthSessionEvent> get events;       // broadcast, never closed

    void completeRestore(AuthSession? session); // sets current, writes sessionState, completes restored, records AuthSessionRestoredEvent
    void resetRestore();                        // a new, uncompleted restored (dispose)
    void begin(AuthSession session);            // sign-in: epoch + 1, publish Authenticated, AuthSignedInEvent
    void update(AuthSession session, {required bool refreshTokenRotated}); // renewal: publishes only a changed identity
    AuthSession? detach();                      // end, step 1: epoch + 1, current = null; returns the ended session
    void publishEnded(AuthSessionEndReason reason); // end, step 2: Unauthenticated(), AuthSessionEndedEvent
    void record(AuthSessionEvent event);        // events the use cases report
  }
  ```

- [X] T025 [P] Implement the internal `AuthStoredSessionModel` in `auth-microapp/lib/src/data/models/auth_stored_session_model.dart` (it replaced the first `AuthStoredSessionCodec` in T034c), with `static const int version = 1`, `fromJson` and `toJson`; `AuthStoredSessionMapper` in `auth-microapp/lib/src/domain/mappers/` converts it to and from `AuthSession` (T034d). The format is that of [research R6](research.md#r6-the-stored-session-one-key-versioned-json), and the fields are data-model.md Stored session `version`, `access_token`, `refresh_token`, `access_token_expires_at`, `refresh_token_expires_at`, `user.user_id`, `user.display_name`, and `user.email`.
- [X] T026 [P] Implement `AuthSessionLocalStore` in `auth-microapp/lib/src/data/local/auth_session_local_store.dart`, over the context's `SecureKeyValueStore`. It has `static const String key = 'auth.session'`. `read()` returns `Result<AuthStoredSessionModel?, AuthStoredSessionException>` (`unreadable`, `unknownFormat`, `incomplete`), `write(AuthStoredSessionModel)` stores its JSON, and `write` and `delete` return the store's `Result`.
- [X] T027 [P] Implement `AuthDemoRemoteDataSource` in `auth-microapp/lib/src/data/data_sources/auth_demo_remote_data_source.dart`:
  - its constructor is the one in [contracts/remote-data-source.md](contracts/remote-data-source.md#the-demo-data-source), including `now`;
  - its state follows data-model.md `AuthDemoRemoteDataSource.delay`, `AuthDemoRemoteDataSource.accessTokenLifetime`, and `AuthDemoRemoteDataSource.refreshTokenLifetime`, plus the two in-memory sets of data-model.md Demo data source state: retired and revoked refresh tokens, and revoked access tokens;
  - its accounts and outcome usernames are those of FR-025 and FR-026;
  - it follows rules DM1–DM7, with lifetimes in whole seconds (`inSeconds`).

  ```dart
  // DM2: demo-at-<22 base64url>; demo-rt-<22 base64url>-<expiry ms, base 36>.
  String _randomPart() =>
      base64Url.encode(List<int>.generate(16, (_) => _random.nextInt(256))).substring(0, 22);
  String _refreshToken(DateTime expiresAt) =>
      'demo-rt-${_randomPart()}-${expiresAt.millisecondsSinceEpoch.toRadixString(36)}';
  // On renewal, read the expiry after the last '-' with int.tryParse(…, radix: 36);
  // the random part may contain '-', and base 36 never does.
  ```

- [X] T028 [P] Implement `AuthAnalyticsEvents` in `auth-microapp/lib/src/presentation/analytics/auth_analytics_events.dart`, with the names and properties of data-model.md Analytics events. Then implement `AuthSessionTelemetry` in `auth-microapp/lib/src/presentation/analytics/auth_session_telemetry.dart`, which listens to `keeper.events` and writes [research R15](research.md#r15-privacy-logs-and-analytics)'s logs and analytics:

  ```dart
  void _record(AuthSessionEvent event) {
    switch (event) {
      case AuthSessionRestoredEvent(:final signedIn):
        _logger.info('Session restored', context: {'signedIn': signedIn});
      case AuthSignedInEvent():
        _logger.info('Signed in');
        unawaited(_analytics.logEvent(AuthAnalyticsEvents.signInSucceeded));
      case AuthSignInExceptionEvent(:final type):
        unawaited(_analytics.logEvent(AuthAnalyticsEvents.signInFailed,
            properties: {'exception_type': type.name}));
      case AuthTokensRenewedEvent(:final refreshTokenRotated):
        _logger.debug('Access token renewed', context: {'refreshTokenRotated': refreshTokenRotated});
      case AuthLateRenewalDiscardedEvent():
        _logger.info('Late renewal discarded');
      case AuthSessionEndedEvent(:final reason):
        _logger.info('Session ended', context: {'reason': reason.name});
        unawaited(_analytics.logEvent(AuthAnalyticsEvents.sessionEnded,
            properties: {'reason': AuthAnalyticsEvents.reasonOf(reason)})); // signed_out, expired, rejected
    }
  }
  ```

- [X] T029 [P] Implement the texts of [contracts/sign-in-screen.md](contracts/sign-in-screen.md#texts) ([research R13](research.md#r13-texts-without-intl), FR-020):
  - `AuthLocalizations` and its delegate in `auth-microapp/lib/src/l10n/auth_localizations.dart`;
  - the English table in `auth-microapp/lib/src/l10n/auth_localizations_en.dart`, as `abstract final class AuthLocalizationsEn { static const Map<String, String> texts = {…}; }`.

  `isSupported` answers `true` for English only, and `of` falls back to English when no instance was loaded:

  ```dart
  static const LocalizationsDelegate<AuthLocalizations> delegate = _AuthLocalizationsDelegate();
  static AuthLocalizations of(BuildContext context) =>
      Localizations.of<AuthLocalizations>(context, AuthLocalizations) ??
      const AuthLocalizations._(AuthLocalizationsEn.texts);
  // _AuthLocalizationsDelegate.load returns SynchronousFuture(const AuthLocalizations._(AuthLocalizationsEn.texts)).
  ```

- [X] T030 Implement `AuthSessionRepositoryImpl` in `auth-microapp/lib/src/data/repositories/auth_session_repository_impl.dart` (after T025–T027). It takes the data source, `AuthSessionLocalStore`, `AppLogger`, `CrashReporter`, and `now`, and implements T014:
  - **Token models**: wrap every data source call in `try`; a throw becomes `AuthException(type: backendError)` (D1). Validate token models against data-model.md `AuthTokenModel.accessTokenLifetimeSeconds`, `AuthTokenModel.refreshToken`, `AuthTokenModel.refreshTokenLifetimeSeconds`, and `AuthTokenModel.user`: a sign-in without a refresh token or a user, or a lifetime of 0 or less, is `backendError`. Turn each model into entities here: `AuthUserMapper.toEntity(user)`, `AuthStoredSessionMapper.toEntity(model)`, and `AuthStoredSessionMapper.fromEntity(session)` (T034d).
  - **Expiries**: compute them as `now().toUtc().add(Duration(seconds: lifetime))` when the answer arrives (FR-032).
  - **Restore**: delete the stored session and warn `Stored session discarded` with `cause` set to `unreadable`, `incomplete`, `unknownFormat`, or `expired` (`AuthTokens.isRefreshTokenExpiredAt`). A store read that doesn't succeed counts as `unreadable`.
  - **Save**: when the write doesn't succeed, warn `Session not stored` with `cause` set to the `StorageExceptionType` name, and call `crashReporter.recordError(exception, null, reason: 'auth session not stored')`.
  - **Delete**: when it doesn't succeed, warn `Session not deleted` with the cause.
  - **Revoke**: when it doesn't succeed, warn `Revocation failed` with the `AuthExceptionType` name.
  - Never log a value.
- [X] T031 [P] Implement `AuthRestoreSessionUseCase` in `auth-microapp/lib/src/domain/use_cases/restore_session.dart`: `Future<void> call() async => keeper.completeRestore(await repository.restore());`. It never calls the network (FR-034).
- [X] T032 [P] Implement `AuthEndSessionUseCase` in `auth-microapp/lib/src/domain/use_cases/end_session.dart` (W2 and SO3 order):

  ```dart
  /// Ends the session on the device, and returns the ended session, or `null` when signed out.
  Future<AuthSession?> call(AuthSessionEndReason reason) async {
    final ended = _keeper.detach();   // epoch + 1 first, so a renewal in flight is discarded
    if (ended == null) return null;
    await _repository.delete();       // warns on its own, never throws
    _keeper.publishEnded(reason);     // Unauthenticated(), then AuthSessionEndedEvent(reason)
    return ended;
  }
  ```

- [X] T033 [P] Implement `AuthSessionPublisher` in `auth-microapp/lib/src/presentation/session/auth_session_publisher.dart` ([research R5](research.md#r5-the-session-stream-replay-on-listen-wait-for-the-restore-never-close)). It holds one stream for its whole life:

  ```dart
  late final Stream<SessionState> stream = Stream.multi((controller) {
    void Function()? stopListening;
    var cancelled = false;
    controller.onCancel = () { cancelled = true; stopListening?.call(); };
    _keeper.restored.then((_) {          // the restore current at listen time (SS1, SS3)
      if (cancelled) return;
      final sessionState = _keeper.sessionState; // T034e
      controller.add(sessionState.value);
      stopListening = sessionState.listen((_, current) => controller.add(current)); // no await between replay and listen
    });
  });                                    // never closed, never an error (SS4)
  ```

- [X] T034 Create `auth-microapp/lib/auth_microapp.dart` with library dartdoc. Export the public files that exist so far: `auth_remote_data_source.dart`, `auth_token_model.dart`, `auth_user_model.dart`, `auth_demo_remote_data_source.dart`, and `auth_exception.dart` ([contracts/public-surface.md](contracts/public-surface.md#exports-libauth_microappdart)).

### Equatable, entities, and models (Phase 2 review, 2026-12-16)

The user's rule: "entities are the bridge between data models (coming from datasources) and the presentation layer. Model should have fromJson y toJson. Entities, extending from equatable o freezed to ensure immutability." Equatable comes from Foundations ([research R21](research.md#r21-entities-models-and-mappers-equatable-through-foundations)). Until the tags exist, git-ignored `pubspec_overrides.yaml` files point Core to `../foundations`, and the auth micro app and its example to the checkouts beside them.

- [X] T034a In `foundations/`, on branch `004-auth-microapp`, prepare `v0.6.0`: `equatable: 3.0.0` pinned exactly in `pubspec.yaml` and re-exported from `lib/foundations.dart`, with a library-doc bullet; `equatable` in `test/architecture/dependency_rules_test.dart` and `test/architecture/ambiguous_exports_test.dart`; the 0.6.0 `CHANGELOG.md` entry, `README.md`, and `CLAUDE.md`. Tagging `v0.6.0` waits for the user's go-ahead.
- [X] T034b In `core/`, on branch `004-auth-microapp`, prepare `v0.2.0`: the Foundations pin moves to `v0.6.0` in `pubspec.yaml` and in `test/architecture/dependency_rules_test.dart`, with the 0.2.0 `CHANGELOG.md` entry and the `README.md` version. Core's `lib/` doesn't change. Tagging `v0.2.0` waits for the user's go-ahead.
- [X] T034c In `auth-microapp/`, after T034a and T034b:
  - `pubspec.yaml` and `example/pubspec.yaml` move to Foundations `v0.6.0` and Core `v0.2.0`;
  - the entities, `AuthSessionEvent` and its variants, `AuthException`, and `AuthStoredSessionException` extend `Equatable` with `props`, and keep their presence-only `toString`; (T034d then kept Equatable on the entities only)
  - `lib/src/data/models/` holds `AuthTokenModel` (OAuth 2.0 JSON), the new public `AuthUserModel` (`user_id`, `display_name`, `email`, with `toEntity` and `fromEntity`), and the new internal `AuthStoredSessionModel`, each with `fromJson` and `toJson`; `fromJson` throws a `FormatException` that names the field, never the value; (T034d moved `toEntity` and `fromEntity` into mappers, and dropped Equatable from models)
  - `AuthStoredSessionCodec` and its test are removed; `AuthSessionLocalStore` reads and writes `AuthStoredSessionModel`;
  - new tests in `auth-microapp/test/data/models/` for the three models.

- [X] T034d In `auth-microapp/`, the second review of 2026-12-16 ("the fromEntity and toEntity should be in a mapper folder on the domain layer", "Models don't extends from equatable, only entities and all entities should have a copyWith"; [research R21](research.md#r21-entities-models-and-mappers-equatable-through-foundations)):
  - `lib/src/domain/mappers/auth_user_mapper.dart` and `auth_stored_session_mapper.dart` hold `abstract final class AuthUserMapper` and `AuthStoredSessionMapper`, each with static `toEntity` and `fromEntity`; the models lose theirs, and the repository calls the mappers;
  - `AuthTokenModel`, `AuthUserModel`, and `AuthStoredSessionModel` no longer extend `Equatable`; they keep their presence-only `toString`;
  - `AuthCredentials` and `AuthTokens` gain `copyWith`, as `AuthSession` had;
  - `AuthSessionEvent` moves to `lib/src/domain/events/`, and its variants, `AuthException`, and `AuthStoredSessionException` drop `Equatable` for hand-written `==` and `hashCode`;
  - tests: `auth-microapp/test/domain/mappers/` for both mappers, `auth-microapp/test/domain/entities/entity_copy_with_test.dart`, and the model tests compare JSON and fields instead of models.

- [X] T034e In `auth-microapp/`, the third review of 2026-12-16 ("isn't like a app state…", then "Split the keeper"; [research R5](research.md#r5-the-session-stream-replay-on-listen-wait-for-the-restore-never-close)):
  - `AuthSessionKeeper` takes `required StateAdapter stateAdapter` (since T090a, `createSessionState(stateAdapter)` instead, which the auth micro app's `initialize` calls) and holds the published state in `final StateStore<SessionState> sessionState`, made with `stateAdapter.create<SessionState>(const Unauthenticated())` and never closed; its broadcast `changes`, `lastPublished`, and `currentState` are removed;
  - the tokens stay in the private `current`, and the epoch in `epoch`; `detach` leaves the store on `Authenticated` until `publishEnded`;
  - `AuthSessionPublisher` replays `sessionState.value`, then forwards `sessionState.listen`;
  - `switchable_state_bloc` ^0.2.0 joins the development dependencies, and `auth-microapp/test/support/auth_test_state_adapters.dart` holds `AuthTestStateAdapters.riverpod` and `.all`;
  - `test/domain/auth_session_keeper_test.dart` and `test/presentation/session/auth_session_publisher_test.dart` run on the Riverpod and the Cubit adapters; the other keeper users take `AuthTestStateAdapters.riverpod`.

**Checkpoint**: run `cd auth-microapp && flutter test test/domain test/data test/presentation`. T016–T023 the model, mapper, and copy tests pass, the keeper and publisher tests pass on both adapters, and the analyzer reports 0 issues.

---

## Phase 3: User Story 1 - Run the auth micro app in its own example on the full Core (Priority: P1) 🎯 MVP

**Goal**: The repository is in the container, the package depends on Flutter and Foundations only, and the example starts Core with every capability and opens on the sign-in screen.

**Independent Test**:
- Run `flutter test test/architecture/dependency_rules_test.dart test/micro_app` in `auth-microapp/`, and `flutter test` in `auth-microapp/example/`.
- Then `flutter run` the example: the sign-in screen appears with nothing to set up (quickstart V6, steps 1–2).

### Tests for User Story 1

- [X] T035 [P] [US1] Write `auth-microapp/test/architecture/dependency_rules_test.dart` (FR-005, SC-006, US1 scenario 2):

  ```dart
  final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
  final dependencies = pubspec['dependencies'] as YamlMap;
  expect(dependencies.keys.toSet(), {'flutter', 'foundations'});
  expect(((dependencies['foundations'] as YamlMap)['git'] as YamlMap)['ref'], 'v0.6.0');
  // dev_dependencies may hold core: the tests start the real Core, and lib/ never imports it.
  // And: no file under lib/ has an import or export of package:core/, package:core_kit/,
  // or a micro app package (anything but dart:, flutter, foundations, and auth_microapp).
  ```

- [X] T036 [P] [US1] Write the host that the auth micro app's tests start, in `auth-microapp/test/support/` ([research R18](research.md#r18-test-strategy)):
  - `auth_probe_micro_app.dart`: `AuthProbeMicroApp`, a test-only micro app with id `probe`, one route `/probe` that requires sign-in, and no stored keys. Its `initialize` keeps its `MicroAppContext`, so tests read `session.changes`, request `/auth/v1/sign-out`, and send calls through Core. With `failFirstInitialize: true`, its first `initialize` throws, for Core's retry.
  - `auth_test_host.dart`: `AuthTestHost.start(tester, …)` starts the real Core through `CoreBootstrap.run(tester.pumpWidget, …)`, with the auth micro app first and the probe second. It collects Core's three telemetry streams into lists, disposes the runtime in `addTearDown`, and settles on `/probe`, which Core's guard turns into the sign-in screen while signed out. `restart()` disposes the runtime and starts Core again with the same `AuthMicroApp` and stores, as an app restart does. `AuthTestScreen`, a plain widget class in the same file, is the "not found" and "startup failed" screen, with a "Try again" button that calls `retry`.

  ```dart
  CoreConfiguration _configuration() => CoreConfiguration(
    hostType: CoreHostType.example,
    microApps: [auth, probe],
    environment: environment,
    environmentValues: {
      for (final value in AppInfoEnvironment.values)
        value: CoreEnvironmentValues(baseUrl: Uri.parse('https://api.auth-test.invalid')),
    },
    sessionChanges: auth.sessionChanges,
    signInPath: auth.signInPath,
    analytics: analytics,         // CoreAnalytics: events
    crashReporter: crashReporter, // CoreCrashReporter: reports
    logger: logger,               // CoreAppLogger: entries
    overrides: (injector) => injector
      ..registerSingleton<KeyValueStore>(generalStore)
      ..registerSingleton<SecureKeyValueStore>(store, instanceName: AuthMicroApp.microAppId),
    stateAdapter: RiverpodStateAdapter(),
    initialLocation: AuthProbeMicroApp.homePath,
    notFoundBuilder: (context, location) => const AuthTestScreen(title: 'Not found'),
    startupExceptionBuilder: (context, details, retry) =>
        AuthTestScreen(title: 'Startup failed', onRetry: retry),
  );
  ```

  No plugin double is needed. With the general store overridden, Core reaches a plugin only for app information and its own install marker; `flutter test` registers neither plugin, and Core catches that, warns, and uses the configuration's environment. Their replies arrive on the real event loop, so the host starts Core without awaiting it and alternates `tester.runAsync` turns with pumps until Core hands over its app; `retry(tester)` drives Core's startup retry, and `restart(tester)` drives the runtime's disposal, the same way ([research R18](research.md#r18-test-strategy)). `startupDuration` is the start's time on the test's clock. `start(tester, dataSource: …)` lists an `AuthTestDataSourceMicroApp` (`auth_test_data_source_micro_app.dart`) before the auth micro app, which registers that data source under `auth` on every start, restart, and retry, so the auth micro app keeps it; without it, the auth micro app's demo stays ([contracts/auth-micro-app.md](contracts/auth-micro-app.md#initialize-and-dispose) L1a).
- [X] T037 [P] [US1] Write `auth-microapp/test/micro_app/auth_micro_app_contract_test.dart`, against [contracts/auth-micro-app.md](contracts/auth-micro-app.md). The static checks read the micro app; the rest run on the real Core through `AuthTestHost`:
  - the micro app has id `auth`, stored keys `{'auth.session'}`, one route `/auth/sign-in` with `requiresAuthentication: false`, `[AuthLocalizations.delegate]`, and no widget endpoints;
  - L1: `initialize` reads the context Core registered under `auth`: the restore reads `auth.session` from the store registered under `auth`, and a session stored there opens the probe signed in (sign-in itself arrives with US2, whose tests check the write);
  - L2: in production with the demo, `onStartupException` receives `AuthDemoDataSourceInProductionException`, and the store recorded no call (US1 scenario 5);
  - L3: Core receives the first state within 1 s of `initialize` (SC-004): the start takes under 1 s on the test's clock, which Core's 5-second wait for the first state would exceed, and the first screen is already signed in. Core initializes the probe before the first state arrives, and waits for it only before the first screen;
  - L5 and L6: `restart()` disposes the runtime, and with it the micro app, then starts Core again with the same `AuthMicroApp`, which initializes again and restores the session; and through Core's retry, after a probe whose first `initialize` fails, the auth micro app initializes again and the sign-in screen shows.
- [X] T038 [P] [US1] Write the example's test host in `auth-microapp/example/test/support/example_test_host.dart`: `ExampleTestStore`, an in-memory `SecureKeyValueStore`, and `ExampleTestHost.start(tester, {environment, auth})`, which starts `ExampleConfiguration.build(…).copyWith(overrides: …)` through `CoreBootstrap.run(tester.pumpWidget, …)`, with one `ExampleTestStore` as the general `KeyValueStore` and another as the unnamed `SecureKeyValueStore`, and disposes the runtime in `addTearDown`. No plugin double is needed ([research R18](research.md#r18-test-strategy)). Then write `auth-microapp/example/test/startup_test.dart`:
  - development: the sign-in screen is the first screen (US1 scenario 3);
  - production: `onStartupException` receives `AuthDemoDataSourceInProductionException`, and the "startup failed" screen shows (US1 scenario 5, E3).
- [X] T039 [P] [US1] Write the example's wiring and sample tests:
  - `auth-microapp/example/test/wiring_test.dart`: `ExampleConfiguration.build(…)` lists `auth` first and `sample` second, sets `sessionChanges` and `signInPath: '/auth/sign-in'`, and passes no telemetry (E1, E2). T063 and T073 extend it.
  - `auth-microapp/example/test/sample_screen_test.dart` (SM1): it shows the display name and the email, or "Signed-in user" when there is neither, and follows a change of the identity. The test passes its own session stream through `ExampleTestHost.start(sessionChanges: …)`, so it needs no stored-session format.

### Implementation for User Story 1

- [X] T040 [P] [US1] Create `AuthDemoDataSourceInProductionException` in `auth-microapp/lib/src/exceptions/auth_demo_data_source_in_production_exception.dart`. Its message names `AuthDemoRemoteDataSource` and the production environment ([research R14](research.md#r14-exceptions-and-names)).
- [X] T041 [P] [US1] Build the sign-in screen's layout, with no behavior yet, in `auth-microapp/lib/src/presentation/sign_in/auth_sign_in_screen.dart`:
  - use the Structure and the control settings of [contracts/sign-in-screen.md](contracts/sign-in-screen.md#structure): `DsPageScaffold` titled from `AuthLocalizations`, a `SingleChildScrollView` with an `AutofillGroup`, two `DsTextField`s, a tertiary `DsButton` to show or hide the password, and a primary `DsButton` as `primaryAction`;
  - US2 adds the behavior.
- [X] T042 [US1] Implement `AuthMicroApp` in `auth-microapp/lib/src/auth_micro_app.dart` (after T040–T041; [research R4](research.md#r4-authmicroapp-the-composition-root)), following data-model.md Lifecycle of an `AuthMicroApp`:
  - the constructor takes `required StateAdapter stateAdapter` and builds the keeper, with its session state store, and the publisher (T034e). Since T090a it takes no adapter: it builds the keeper and the publisher, and `initialize` reads the adapter from `Injector.I` and makes the store;
  - `sessionChanges` and `signInPath` are ready from construction;
  - `initialize` runs in order:

  ```dart
  @override
  Future<void> initialize() async {
    final context = Injector.I.get<MicroAppContext>(instanceName: microAppId)!; // L1
    final authRemoteDataSource = Injector.I.registerSingleton<AuthRemoteDataSource>( // L1a
      AuthDemoRemoteDataSource(accessTokenLifetime: _demoAccessTokenLifetime,
          refreshTokenLifetime: _demoRefreshTokenLifetime, now: _now),
      instanceName: microAppId,                       // returns a test's, if registered first
    );
    if (context.appInfo.environment == AppInfoEnvironment.production &&
        authRemoteDataSource is AuthDemoRemoteDataSource) {
      throw const AuthDemoDataSourceInProductionException();                     // L2
    }
    await _telemetry?.stop();
    final repository = AuthSessionRepositoryImpl(
      dataSource: authRemoteDataSource,
      localStore: AuthSessionLocalStore(store: context.secureKeyValueStore),
      logger: context.logger,
      crashReporter: context.crashReporter,
      now: _now,
    );
    _telemetry = AuthSessionTelemetry(
      keeper: _keeper,
      logger: context.logger,
      analytics: context.analytics,
    )..start();
    await AuthRestoreSessionUseCase(keeper: _keeper, repository: repository)(); // L3
  }

  @override
  Future<void> dispose() async {                                                // L5
    final telemetry = _telemetry;
    _telemetry = null;
    await telemetry?.stop();
    _keeper.resetRestore();                                                     // sessionChanges stays open
  }
  ```

  The route is `MicroAppRoute(path: signInRoutePath, requiresAuthentication: false, builder: …)`. Each part `initialize` builds that the micro app uses later is a private nullable field of `AuthMicroApp`, with no holder class: for now `AuthSessionTelemetry? _telemetry`, which `initialize` stops before building again and `dispose` stops. The repository stays local to `initialize`; US2 and later add one field per use case they need (`_signInUseCase`, `_checkExpiryUseCase`, `_signOutUseCase`), built from it in `initialize` and cleared in `dispose`. Changed in Phase 3 review: the `_AuthRuntime` holder was removed (user: "remove this"). Until US2 the route builds `const AuthSignInScreen()`, without the form state's group. Changed in Phase 3 review: the constructor takes no data source; the auth micro app registers its own (FR-009, L1a), and `initialize` keeps the instance `registerSingleton` returns: the demo, or the one a test registered under `auth` first.
- [X] T043 [US1] Export `auth_micro_app.dart` and `auth_demo_data_source_in_production_exception.dart` from `auth-microapp/lib/auth_microapp.dart`.
- [X] T044 [P] [US1] Create the example's own screens in `auth-microapp/example/lib/example_screens.dart` (FR-049):
  - `abstract final class ExampleScreens` holds `notFound(BuildContext, Uri location)` and `startupFailed(BuildContext, String? details, VoidCallback retry)`;
  - each only constructs a widget class, `ExampleNotFoundScreen` or `ExampleStartupFailedScreen`, with the English texts of [contracts/example-host.md](contracts/example-host.md#the-examples-own-screens-fr-049).
- [X] T045 [P] [US1] Create the sample micro app in two files:
  - `SampleMicroApp` in `auth-microapp/example/lib/sample/sample_micro_app.dart`: id `sample`, `homePath = '/sample'`, one route that requires sign-in, and no stored keys or endpoints;
  - `SampleScreen` in `auth-microapp/example/lib/sample/sample_screen.dart`: a `DsPageScaffold` "Signed in" that shows the identity from its context's `session.current` and follows `session.changes` (SM1).

  US4 adds the test-call button and US5 the sign-out button.
- [X] T046 [US1] Create `ExampleConfiguration` in `auth-microapp/example/lib/example_configuration.dart` and `main()` in `auth-microapp/example/lib/main.dart`, from the contract's `main.dart` split so tests share the configuration ([contracts/example-host.md](contracts/example-host.md#maindart)):
  - `ExampleConfiguration.stateAdapter` is `const RiverpodStateAdapter()`, given to Core only, which registers it in `Injector.I` (T090a);
  - `ExampleConfiguration.createAuth()` returns `AuthMicroApp()`; the auth micro app brings its own demo data source and reads the adapter from `Injector.I`;
  - `ExampleConfiguration.build({required AppInfoEnvironment environment, required AuthMicroApp auth})` returns `CoreConfiguration(hostType: CoreHostType.example, microApps: [auth, SampleMicroApp()], sessionChanges: auth.sessionChanges, signInPath: auth.signInPath, …)`;
  - the base address is `https://api.auth-example.invalid`;
  - US3 adds the wrapper and US4 the interceptor.

  ```dart
  Future<void> main() async {
    final environment = AppInfoEnvironment.values.byName(
      const String.fromEnvironment('AUTH_EXAMPLE_ENVIRONMENT', defaultValue: 'development'),
    );
    await CoreBootstrap.run(
      runApp,
      configuration: ExampleConfiguration.build(environment: environment, auth: ExampleConfiguration.createAuth()),
    );
  }
  ```

**Checkpoint**: T035–T039 pass. `git submodule status auth-microapp` lists the submodule (US1 scenario 1, on the feature branch until T120 pins the release). `flutter run` in `auth-microapp/example/` opens on the sign-in screen. Core's debug log names the development environment, the capabilities, and `auth` and then `sample` (quickstart V6, steps 1–2; US1 scenario 4).

---

## Phase 4: User Story 2 - Sign in with a demo account (Priority: P1)

**Goal**: The sign-in screen validates, shows progress, signs in through the demo, shows each outcome's message, and is accessible. Core's guard then opens the requested screen.

**Independent Test**: Run `flutter test test/domain/use_cases/sign_in_test.dart test/presentation/sign_in` in `auth-microapp/`, and `example/test/sign_in_flow_test.dart`. In the example, sign in with each account and outcome username (quickstart V6, steps 3–4).

### Tests for User Story 2

- [X] T047 [P] [US2] Write `auth-microapp/test/domain/use_cases/sign_in_test.dart`, run with the demo and with `ScriptedRemoteDataSource`:
  - success saves, then publishes `Authenticated(identity)` (US2 scenario 1);
  - each `AuthExceptionType` returns `Err` and records `AuthSignInExceptionEvent`, with the session staying signed out (scenarios 3–5, 12);
  - a write that doesn't succeed keeps the user signed in for this run, with the warning and the handled error (FR-036).
- [X] T048 [P] [US2] Write `auth-microapp/test/presentation/sign_in/auth_sign_in_screen_test.dart`, covering rules S1–S12 of [contracts/sign-in-screen.md](contracts/sign-in-screen.md#behavior) (US2 scenarios 1–8 and 12):
  - empty fields;
  - trimming, while long and non-Latin input is kept as typed;
  - a second tap while submitting sends nothing;
  - each outcome's message, with the password cleared or both fields kept;
  - each field's message clears when the field changes;
  - the show or hide label;
  - the password controller cleared on dispose;
  - a lifecycle change while submitting doesn't cancel the sign-in.

  Each test starts the real Core through `AuthTestHost`, which lands on the sign-in screen with Core's theme, localizations, and root state scope, as every host shows it.
- [X] T049 [P] [US2] Write `auth-microapp/test/presentation/sign_in/auth_sign_in_accessibility_test.dart` (US2 scenarios 9–10, SC-010):
  - `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, and `textContrastGuideline` pass in the idle, error, and submitting states;
  - a new message is announced and sits in a live region;
  - at `TextScaler.linear(2.0)` on a 320 × 568 surface, there's no overflow and every control can be scrolled to;
  - the fields have the username and password autofill hints inside an `AutofillGroup` (scenario 11; the device check is in T092).

  Each test starts Core through `AuthTestHost`, after setting the surface size on `tester.view` and the text scale on `tester.platformDispatcher`. Follow `design-system/test/support/ds_a11y_harness.dart` for the guideline checks.
- [X] T050 [P] [US2] Write `auth-microapp/example/test/sign_in_flow_test.dart`: start the example with the auth micro app's own demo, whose 600 ms delay passes in the test's fake time, sign in as `ada` / `demo-pass-1`, and reach `/sample`, which shows "Ada Demo" and `ada@example.com` (US2 scenario 1 through Core's guard, SC-002).

### Implementation for User Story 2

- [X] T051 [P] [US2] Create `AuthSignInFieldError { required }`, `AuthSignInFormState`, and its declaration `final AppState<AuthSignInFormState> authSignInFormState = AppState<AuthSignInFormState>.grouped(const AuthSignInFormState())` in `auth-microapp/lib/src/presentation/sign_in/auth_sign_in_form_state.dart`:
  - the fields are data-model.md `AuthSignInFormState.usernameError`, `AuthSignInFormState.passwordError`, `AuthSignInFormState.outcome`, `AuthSignInFormState.isSubmitting`, and `AuthSignInFormState.isPasswordVisible`;
  - it is immutable, with value equality;
  - no text is held in the state.

  As built: `AppState.grouped` takes a factory, so the declaration is `AppState<AuthSignInFormState>.grouped(AuthSignInFormState.new, debugName: 'authSignInFormState')`. The state is not an entity, so it writes `==` and `hashCode` by hand, and its `copyWith` clears a nullable field when given `null`. The same file holds `AuthSignInField { username, password }`, for `clearFieldError`.
- [X] T052 [P] [US2] Implement `AuthSignInUseCase` in `auth-microapp/lib/src/domain/use_cases/sign_in.dart`:

  ```dart
  Future<Result<void, AuthException>> call(AuthCredentials credentials) async {
    switch (await _repository.signIn(credentials)) {
      case Ok(value: final session):
        await _repository.save(session);   // FR-036: a write that doesn't succeed warns; the session stays for this run
        _keeper.begin(session);            // epoch + 1, Authenticated(identity), AuthSignedInEvent
        return const Ok(null);
      case Err(:final exception):
        _keeper.record(AuthSignInExceptionEvent(exception.type));
        return Err(exception);
    }
  }
  ```

- [X] T053 [US2] Implement `AuthSignInController` in `auth-microapp/lib/src/presentation/sign_in/auth_sign_in_controller.dart` (after T051–T052):
  - it holds the form's `StateStore<AuthSignInFormState>` and the sign-in use case;
  - `Future<AuthExceptionType?> submit({required String username, required String password})` follows S1–S3 and S5–S8: it returns at once while `isSubmitting` is set, validates the trimmed username and the password, clears `outcome`, and sets `isSubmitting`;
  - it then sends `AuthCredentials(username: trimmed, password: password)` and stores the outcome;
  - `togglePasswordVisibility()` and `clearFieldError(…)` cover S9 and S10;
  - it never navigates (FR-022).

  As built: it takes the sign-in as a function, `Future<Result<void, AuthException>> Function(AuthCredentials)`, which `AuthMicroApp._signIn` gives the screen (T055), and it skips store updates once the form's store is closed.
- [X] T054 [US2] Add the behavior to `auth-microapp/lib/src/presentation/sign_in/auth_sign_in_screen.dart` (after T053):
  - read the store with `context.store(authSignInFormState)` and rebuild from it with `store.watch(…)`;
  - wire `onSubmitted` and the primary action to `submit`, with `onPressed: null` while submitting;
  - show `DsInlineMessage(tone: DsFeedbackTone.error, title: …, message: …)` for the outcome;
  - clear the password controller after `invalidCredentials` and `accountLocked`;
  - announce a new message with `SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context))`;
  - clear, then dispose, the password controller in `dispose` (FR-059).

  As built: `DsInlineMessage` is a live region itself, so the screen adds no `Semantics(liveRegion: true)` of its own. `AuthLocalizations.signInError(type)` maps the outcome to its message, so the screen needs no helper method.
- [X] T055 [US2] In `auth-microapp/lib/src/auth_micro_app.dart`, make the route's builder own the form state and hand the screen its sign-in. `AuthSignInUseCase` is built in `initialize` into the private field `AuthSignInUseCase? _signInUseCase`, cleared in `dispose`, and the route waits for the restore before it uses it:

  ```dart
  builder: (context, parameters, body) => StateScope.group(
    owns: [authSignInFormState],
    child: AuthSignInScreen(signIn: _signIn), // _signIn awaits _keeper.restored, then _signInUseCase!
  ),
  ```

**Checkpoint**: T047–T050 pass. In the example, `ada`, `grace`, `demo.locked`, `demo.offline`, `demo.error`, a wrong password, and empty fields each behave as quickstart V6 step 4 says.

---

## Phase 5: User Story 3 - Stay signed in across restarts, and leave when the session can't be renewed (Priority: P2)

**Goal**: The session is restored at startup, and ended when the refresh token expires, whether that's found at a restart or on returning to the foreground. Core's retry follows the session again.

**Independent Test**: Run `flutter test test/domain/use_cases/restore_session_test.dart test/domain/use_cases/check_expiry_test.dart test/micro_app` in `auth-microapp/`, and `example/test/example_auth_lifecycle_watcher_test.dart`. The device restarts are in quickstart V8.

### Tests for User Story 3

- [X] T056 [P] [US3] Write `auth-microapp/test/domain/use_cases/restore_session_test.dart`, with a `ControlledClock` and stored values written through `AuthTestSessions.stored(session)`, which encodes an `AuthStoredSessionModel`:
  - a valid session restores as `Authenticated` (US3 scenario 1);
  - an expired refresh token restores as signed out, with the stored value deleted (scenario 2, SC-003);
  - an unreadable, incomplete, or unknown-format value is deleted with a warning that names its cause and no value (scenario 3);
  - a session whose refresh token was renewed restores after the first one's lifetime has passed (scenario 8);
  - the store is read exactly once, and the network never (FR-034).
- [X] T057 [P] [US3] Write `auth-microapp/test/domain/use_cases/check_expiry_test.dart`, covering rules W2–W5 ([contracts/auth-micro-app.md](contracts/auth-micro-app.md#the-expiry-check)):
  - an expired refresh token: the stored session is deleted, then `Unauthenticated()` is published (scenario 4);
  - a valid one, or signed out: nothing changes and nothing is published (scenario 5);
  - no renewal is ever sent;
  - before the restore, it waits.
- [X] T058 [P] [US3] Write `auth-microapp/test/micro_app/auth_micro_app_session_test.dart`, on the real Core through `AuthTestHost`:
  - `checkSessionExpiry()` through `AuthMicroApp`;
  - Core's retry: with `AuthProbeMicroApp(failFirstInitialize: true)`, the first startup stops after the auth micro app restored. Tapping "Try again" re-runs it, and Core's new listener first gets the current state: signed out, or signed in from a session stored before (SS3, US3 scenario 7);
  - `sessionChanges` never closes.
- [X] T059 [P] [US3] Write `auth-microapp/example/test/example_auth_lifecycle_watcher_test.dart`, driven by `tester.binding.handleAppLifecycleStateChanged(…)`:
  - a change from `paused` to `resumed` runs `onResume` once;
  - `inactive`, `hidden`, and `paused` alone run nothing;
  - the child isn't rebuilt;
  - the listener is disposed with the widget.

  As built: the test sets `resumed` before it builds the watcher, because a change to `resumed` while the watcher is already listening counts as a resume.

### Implementation for User Story 3

- [X] T060 [P] [US3] Implement `AuthCheckExpiryUseCase` in `auth-microapp/lib/src/domain/use_cases/check_expiry.dart`:

  ```dart
  Future<void> call() async {
    final session = _keeper.current;
    if (session == null || !session.tokens.isRefreshTokenExpiredAt(_now())) return; // W3
    await _endSession(AuthSessionEndReason.expired);                                  // W2; never renews (W4)
  }
  ```

  As built: the use case also awaits `_keeper.restored` first, so it waits on its own as well as through `checkSessionExpiry`. It holds the awaited values in local finals rather than nesting the `await` inside the expression.

- [X] T061 [US3] Add `Future<void> checkSessionExpiry()` to `auth-microapp/lib/src/auth_micro_app.dart`, with the dartdoc of [contracts/auth-micro-app.md](contracts/auth-micro-app.md#the-expiry-check). It awaits `_keeper.restored`, then runs `_checkExpiryUseCase`, an `AuthCheckExpiryUseCase?` field built in `initialize` and cleared in `dispose`, and never throws (W1, W5).
- [X] T062 [P] [US3] Create `ExampleAuthLifecycleWatcher` in `auth-microapp/example/lib/example_auth_lifecycle_watcher.dart`, a copy of `core_kit`'s watcher ([contracts/core-kit.md](contracts/core-kit.md#the-lifecycle-watcher), E5):

  ```dart
  final class ExampleAuthLifecycleWatcher extends StatefulWidget {
    const ExampleAuthLifecycleWatcher({super.key, required this.onResume, required this.child});
    final Future<void> Function() onResume;
    final Widget child;

    static TransitionBuilder wrapperFor(AuthMicroApp auth) => (context, child) =>
        ExampleAuthLifecycleWatcher(onResume: auth.checkSessionExpiry, child: child ?? const SizedBox.shrink());

    @override
    State<ExampleAuthLifecycleWatcher> createState() => _ExampleAuthLifecycleWatcherState();
  }

  final class _ExampleAuthLifecycleWatcherState extends State<ExampleAuthLifecycleWatcher> {
    late final AppLifecycleListener _listener;

    @override
    void initState() {
      super.initState();
      _listener = AppLifecycleListener(onResume: () => unawaited(widget.onResume()));
    }

    @override
    void dispose() {
      _listener.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) => widget.child;
  }
  ```

- [X] T063 [US3] In `auth-microapp/example/lib/example_configuration.dart`, set `appWrappers: [ExampleAuthLifecycleWatcher.wrapperFor(auth)]`. Extend `auth-microapp/example/test/wiring_test.dart` so the watcher is the first and only app wrapper (E2).

**Checkpoint**: T056–T059 pass. In the example, leaving the app in the background for more than 5 minutes leads to the sign-in screen on return (quickstart V7, step 3).

---

## Phase 6: User Story 4 - Give other micro apps' backend calls the access token (Priority: P2)

**Goal**: Before each call, the API call interceptor adds the token. It renews once for any number of waiting calls, and ends the session when it can't be renewed. When a call comes back `401`, it renews and asks for one retry.

**Independent Test**: Run `flutter test test/domain/use_cases/renew_tokens_test.dart test/presentation/api` in `auth-microapp/`. In the example, "Send a test call", then read Core's log (quickstart V7, steps 1–2).

### Tests for User Story 4

- [X] T064 [P] [US4] Write `auth-microapp/test/domain/use_cases/renew_tokens_test.dart`:
  - rotation stores the new refresh token with its full lifetime (C7, US4 scenario 3);
  - an answer with no refresh token keeps the current one and its expiry (FR-032);
  - a changed identity with the same user id publishes `Authenticated(newIdentity)`;
  - another user id, `tokenRejected`, `invalidCredentials`, or `accountLocked` ends the session with reason `rejected` (C9);
  - `unreachable` and `backendError` keep the session (C10, C11);
  - one call in flight at a time;
  - an epoch that changed during the renewal discards the answer, stores nothing, and revokes the answer's tokens (C8).

  As built: T064–T066 share `test/support/auth_renewal_harness.dart`, which wires the keeper, repository, use cases, interceptor and telemetry the way the composition root does.
- [X] T065 [P] [US4] Write `auth-microapp/test/presentation/api/auth_api_call_interceptor_test.dart`, covering rules C1–C7 and C9–C12 ([contracts/auth-micro-app.md](contracts/auth-micro-app.md#the-api-call-interceptor)), with a `ControlledClock` and the data source scripted:
  - owner `auth` passes unchanged (scenario 7);
  - signed out passes with no token (scenario 2);
  - a usable token becomes `Authorization: Bearer …` (scenario 1);
  - an expired refresh token gives `unauthorized` and ends the session with reason `expired` (scenario 5);
  - an `unreachable` renewal gives `noConnectivity`, or the renewal's own `ApiException`, and the next call renews again (scenario 6);
  - the token never appears in a log, a state, or the return value (C12).
- [X] T066 [P] [US4] Write `auth-microapp/test/presentation/api/auth_api_call_interceptor_concurrency_test.dart`: 10 calls started together with an unusable access token cause exactly 1 renewal, and every call carries the new token (US4 scenario 4, SC-008).
- [X] T067 [P] [US4] Write `auth-microapp/example/test/example_auth_interceptor_test.dart`: the adapter passes `CoreApiCall.owner` and its headers map to `onRequest`, and returns its `Result` unchanged.

  As built, then replaced by T073a–T073d: the adapter and this test are deleted, because the example lists the interceptor as it is.

### Implementation for User Story 4

- [X] T068 [US4] Implement `AuthRenewTokensUseCase` and the sealed `AuthRenewalOutcome` in `auth-microapp/lib/src/domain/use_cases/renew_tokens.dart`:

  ```dart
  sealed class AuthRenewalOutcome { const AuthRenewalOutcome(); }
  final class AuthRenewalSucceeded extends AuthRenewalOutcome { const AuthRenewalSucceeded(this.session); final AuthSession session; }
  final class AuthRenewalDiscarded extends AuthRenewalOutcome { const AuthRenewalDiscarded(); }   // C8
  final class AuthRenewalRejected extends AuthRenewalOutcome { const AuthRenewalRejected(); }     // C9: session ended
  final class AuthRenewalUnavailable extends AuthRenewalOutcome { const AuthRenewalUnavailable(this.exception); final AuthException exception; } // C10, C11

  Future<AuthRenewalOutcome>? _inFlight;
  Future<AuthRenewalOutcome> call() => _inFlight ??= _renew().whenComplete(() => _inFlight = null);

  Future<AuthRenewalOutcome> _renew() async {
    final session = _keeper.current;
    if (session == null) return const AuthRenewalDiscarded();
    final epoch = _keeper.epoch;
    final answer = await _repository.renew(session);
    if (_keeper.epoch != epoch) {                                  // the session ended meanwhile
      if (answer case Ok(value: final discarded)) unawaited(_repository.revoke(discarded.tokens));
      _keeper.record(const AuthLateRenewalDiscardedEvent());
      return const AuthRenewalDiscarded();
    }
    switch (answer) {
      case Ok(value: final renewed) when renewed.identity.userId != session.identity.userId:
        await _endSession(AuthSessionEndReason.rejected);
        return const AuthRenewalRejected();
      case Ok(value: final renewed):
        final rotated = renewed.tokens.refreshToken != session.tokens.refreshToken;
        _keeper.update(renewed, refreshTokenRotated: rotated);    // records AuthTokensRenewedEvent
        await _repository.save(renewed);                          // FR-036: kept in memory if not stored
        return AuthRenewalSucceeded(renewed);
      case Err(:final exception)
          when exception.type == AuthExceptionType.unreachable ||
              exception.type == AuthExceptionType.backendError:
        return AuthRenewalUnavailable(exception);
      case Err():
        await _endSession(AuthSessionEndReason.rejected);
        return const AuthRenewalRejected();
    }
  }
  ```

- [X] T069 [P] [US4] Declare the public `abstract interface class AuthApiCallInterceptor` in `auth-microapp/lib/src/presentation/api/auth_api_call_interceptor.dart`, with the signature and dartdoc of [contracts/auth-micro-app.md](contracts/auth-micro-app.md#the-api-call-interceptor), plus "Built-in: the auth micro app implements it; hosts read [AuthMicroApp.apiCallInterceptor]".

  As built, then replaced by T073c: the public interface is deleted. The contract is Foundations' `ApiCallInterceptor`, and `AuthApiCallInterceptor` is the name of the internal implementation.
- [X] T070 [US4] Implement `AuthApiCallInterceptorImpl` in `auth-microapp/lib/src/presentation/api/auth_api_call_interceptor_impl.dart` (after T068–T069). As built, then renamed and moved to Foundations' handlers by T073c:
  - it takes `ownerId`, the keeper, `now`, and two closures, `renew` and `endSession`, which the composition root points at the use cases that `initialize` builds;
  - it follows data-model.md API call interceptor outcomes, in the order of C1–C11.

  ```dart
  @override
  Future<Result<void, ApiException>> onRequest({required String? owner, required Map<String, String> headers}) async {
    if (owner == _ownerId) return const Ok(null);                                  // C1
    await _keeper.restored;                                                        // C2
    final session = _keeper.current;
    if (session == null) return const Ok(null);                                    // C3
    final now = _now();
    if (session.tokens.isRefreshTokenExpiredAt(now)) {                             // C4
      await _endSession(AuthSessionEndReason.expired);
      return const Err(ApiException(type: ApiExceptionType.unauthorized));
    }
    if (session.tokens.isAccessTokenUsableAt(now)) {                               // C5
      headers['Authorization'] = 'Bearer ${session.tokens.accessToken}';
      return const Ok(null);
    }
    switch (await _renew()) {                                                      // C6
      case AuthRenewalSucceeded(:final session):                                   // C7
        headers['Authorization'] = 'Bearer ${session.tokens.accessToken}';
        return const Ok(null);
      case AuthRenewalDiscarded() || AuthRenewalRejected():                        // C8, C9
        return const Err(ApiException(type: ApiExceptionType.unauthorized));
      case AuthRenewalUnavailable(:final exception):                               // C10, C11
        return Err(exception.apiException ?? ApiException(
            type: exception.type == AuthExceptionType.unreachable
                ? ApiExceptionType.noConnectivity
                : ApiExceptionType.serverError));
    }
  }
  ```

- [X] T071 [US4] Add `AuthApiCallInterceptor get apiCallInterceptor` to `auth-microapp/lib/src/auth_micro_app.dart`, built in the constructor with `ownerId: microAppId`. Export `auth_api_call_interceptor.dart` from `auth-microapp/lib/auth_microapp.dart`, but not the `_impl` file.

  As built: `late final AuthApiCallInterceptor apiCallInterceptor`, one object for the micro app's life, because an initializer list can't reference `this`. Its closures are the private `_renewTokens` and `_endSession`, which call `_renewTokensUseCase` and `_endSessionUseCase`, built in `initialize` and cleared in `dispose`. `checkSessionExpiry` reuses the same end-session use case. The interceptor holds the renewal outcome in a local final rather than switching on an `await`. T073c types the field as Foundations' `ApiCallInterceptor` and drops the export.
- [X] T072 [P] [US4] Create `ExampleAuthInterceptor` in `auth-microapp/example/lib/example_auth_interceptor.dart`. It's a copy of `CoreKitAuthInterceptor` ([contracts/core-kit.md](contracts/core-kit.md#the-interceptor), E5). As built, then deleted by T073d, because no host needs an adapter:

  ```dart
  final class ExampleAuthInterceptor implements CoreApiInterceptor {
    ExampleAuthInterceptor(this._interceptor);
    final AuthApiCallInterceptor _interceptor;

    @override
    Future<Result<void, ApiException>> onRequest(CoreApiCall call) =>
        _interceptor.onRequest(owner: call.owner, headers: call.headers);
  }
  ```

- [X] T073 [US4] Wire the interceptor and the test call in the example:
  - set `apiInterceptors: [ExampleAuthInterceptor(auth.apiCallInterceptor)]` in `auth-microapp/example/lib/example_configuration.dart`, and extend `auth-microapp/example/test/wiring_test.dart` to check it;
  - add "Send a test call" to `auth-microapp/example/lib/sample/sample_screen.dart`. It sends `const ApiRequest(method: ApiMethod.get, path: '/me')` through the context's `apiClient`, and shows the status code or the `ApiException`'s type (SM2, FR-050).

  As built: the action is its own widget class, `SampleTestCallView`, and `SampleScreen` takes the context's `apiClient`. `example/test/sample_test_call_test.dart` sends the call after signing in; the test binding answers every HTTP request with 400, so it shows `clientError` there, while a device shows `noConnectivity`.

### The API call interceptor contract in Foundations (user, 2026-12-17)

The Phase 6 review moved the contract to Foundations, with `onRequest` and `onError` after Dio's interceptors ([research R22](research.md#r22-the-api-call-interceptor-contract-in-foundations), spec clarifications of 2026-12-17). Until the `v0.7.0` and `v0.3.0` tags exist, git-ignored `pubspec_overrides.yaml` files point Core to `../foundations`, and the auth micro app and its example to the checkouts beside them.

- [X] T073a [US4] Foundations `v0.7.0`, on the branch `004-api-call-interceptor`:
  - `foundations/lib/src/capabilities/api_call_interceptor.dart`, exported from `lib/foundations.dart` with a library-doc bullet, in the house style:

    ```dart
    abstract interface class ApiCallInterceptor {
      Future<void> onRequest(ApiCall call, ApiCallRequestHandler handler);
      Future<void> onError(ApiCall call, ApiException exception, ApiCallErrorHandler handler);
    }
    abstract interface class ApiCallRequestHandler { void next(ApiCall call); void resolve(ApiResponse response); void reject(ApiException exception); }
    abstract interface class ApiCallErrorHandler { void next(ApiException exception); void resolve(ApiResponse response); void reject(ApiException exception); void retry(); }
    final class ApiCall { /* method, uri, owner, isRetry, case-insensitive headers; toString with names only */ }
    ```

  - the docs of `ApiRequest` and `ApiClient` say an `ApiCallInterceptor` the host lists attaches credentials;
  - tests `test/capabilities/api_call_test.dart` and `api_call_interceptor_test.dart`, with recording handlers in `test/support/fakes.dart`;
  - `version: 0.7.0`, a `CHANGELOG.md` entry, and a README section.
- [X] T073b [US4] Core `v0.3.0`, on the branch `004-api-call-interceptor`, pinning Foundations `v0.7.0`:
  - delete `core/lib/src/implementations/api/core_api_interceptor.dart` and its export; `CoreConfiguration.apiInterceptors` and `copyWith` take `List<ApiCallInterceptor>`;
  - `core_api_call_handlers.dart` (internal) holds the handlers and their sealed decisions. `CoreApiRequestSender` runs every `onRequest` after the API headers, then every `onError` when a sent call fails. `retry` sends the call once more as a new `ApiCall` with `isRetry` set, and a second retry passes the exception on. An interceptor that throws, or returns without a decision, stops the call with `unknown`, and a second decision is ignored, each with a warning that names only the interceptor's type. Each sending gets `callTimeout`, and so does the `onError` chain. Each sending logs its own request record, the retry marked with the new `CoreConsoleMark.retry`;
  - `test/implementations/api/api_interceptors_test.dart` rewritten: order, each decision of both chains, a new call from `next`, no decision, two decisions, throwing in each chain, a retry with the renewed token and its `(retry)` record under the same call id, a second retry refused, `invalidRequest` reaching no interceptor, and `timeout` reaching `onError`. The harness, the credential audit, the public surface test, and the pin test follow;
  - `version: 0.3.0`, a breaking `CHANGELOG.md` entry with the migration, and a README section.
- [X] T073c [US4] The auth micro app, pinning Foundations `v0.7.0` and Core `v0.3.0`:
  - delete the public interface; rename the implementation to `final class AuthApiCallInterceptor implements ApiCallInterceptor` in `lib/src/presentation/api/auth_api_call_interceptor.dart`, not exported;
  - `onRequest(call, handler)` follows C1–C12 with `handler.next(call)` and `handler.reject(…)`, and remembers the epoch of each call it gives a token in an `Expando<int>`;
  - `onError(call, exception, handler)` follows E1–E8 ([contracts/auth-micro-app.md](contracts/auth-micro-app.md#the-api-call-interceptor)):

    ```dart
    final session = _keeper.current;
    final sentEpoch = _tokenEpochs[call];
    if (call.owner == _ownerId || exception.type != ApiExceptionType.unauthorized ||
        call.isRetry || session == null || sentEpoch != _keeper.epoch) {
      handler.next(exception);                                                    // E1–E4
      return;
    }
    if (session.tokens.isRefreshTokenExpiredAt(_now().toUtc())) {                 // E5
      await _endSession(AuthSessionEndReason.expired);
      handler.next(exception);
      return;
    }
    final currentBearer = 'Bearer ${session.tokens.accessToken}';
    if (call.headers['Authorization'] != currentBearer) {                         // E6
      handler.retry();
      return;
    }
    final outcome = await _renew();                                               // E7
    switch (outcome) {
      case AuthRenewalSucceeded(): handler.retry();
      case AuthRenewalDiscarded() || AuthRenewalRejected() || AuthRenewalUnavailable(): handler.next(exception);
    }
    ```

  - `AuthMicroApp.apiCallInterceptor` is `late final ApiCallInterceptor`, with dartdoc on both chains;
  - tests: `test/support/recording_api_call_handler.dart` (handler fakes), the harness's `newCall`, `request`, and `fail`, the existing interceptor and concurrency tests on the handlers, and the new `test/presentation/api/auth_api_call_interceptor_error_test.dart` for E1–E8, with 10 calls that come back `401` together causing 1 renewal and 10 retries (US4 scenario 8, SC-008).
- [X] T073d [US4] The example: delete `example/lib/example_auth_interceptor.dart` and its test, set `apiInterceptors: [auth.apiCallInterceptor]` in `example_configuration.dart`, and check in `wiring_test.dart` that the only interceptor is `same(auth.apiCallInterceptor)` (FR-047, E2, E5).
- [X] T073e [US4] Spec 004's documents: the 2026-12-17 clarifications, US4 scenario 8, the `401` edge case, FR-005, FR-039, FR-047, FR-054, FR-066, and SC-011 in `spec.md`; R2, R4, R8, R16, R17, R20, and the new R22 in `research.md`; the contracts, `data-model.md`, `plan.md`, and `quickstart.md`; and the `core_kit` tasks below, which build no adapter.

**Checkpoint**: T064–T066 and T073a–T073d pass: Foundations, Core, the auth micro app, and its example each report 0 analyzer and `dart doc` issues, and their tests pass. In the example, a test call shows `noConnectivity`, and Core's log shows `Authorization` masked. After 40 s, a call logs "Access token renewed" first (quickstart V7, steps 1–2).

---

## Phase 7: User Story 5 - Sign out from any micro app (Priority: P2)

**Goal**: Any micro app signs the user out through `/auth/v1/sign-out`. The session ends on the device first, then the tokens are revoked, and a renewal that answers late is discarded.

**Independent Test**: Run `flutter test test/domain/use_cases/sign_out_test.dart test/presentation/inter_module test/presentation/api/auth_late_renewal_test.dart` in `auth-microapp/`. In the example, sign out and switch to `grace` (quickstart V7, steps 4–5).

### Tests for User Story 5

- [X] T074 [P] [US5] Write `auth-microapp/test/domain/use_cases/sign_out_test.dart`, covering rules SO1–SO4 ([contracts/auth-micro-app.md](contracts/auth-micro-app.md#sign-out)):
  - the order: epoch, delete, publish, event, then revoke (US5 scenario 1);
  - with a revocation that never completes, `Unauthenticated()` is published within 2 s under `fake_async` (SC-012);
  - a revocation that doesn't succeed warns by type with no token (scenario 2);
  - signed out already, it publishes nothing (scenario 3);
  - two at once publish once and revoke once (scenario 4);
  - a delete that doesn't succeed still ends the session for this run;
  - sign out, then sign in as `grace`, publishes `Authenticated` with Grace's identity (scenario 5).

  As built: `AuthRenewalHarness` gains `signIn` and `signOut`, and `ScriptedRemoteDataSource` an `onRevoke` callback, which shows that the epoch, the delete, and the published state come before the revocation. The ended event is recorded before it too, but the events stream delivers it asynchronously, so the test checks the event on its own. `end_session_test.dart` already covers the epoch before the delete.
- [X] T075 [P] [US5] Write `auth-microapp/test/presentation/inter_module/auth_sign_out_endpoint_provider_test.dart`:
  - the endpoint is `/auth/v1/sign-out`, with no parameters;
  - it answers `success({})` once `Unauthenticated()` is published, without waiting for the revocation;
  - it answers `success({})` when signed out;
  - Core registers it, and the probe micro app requests it through its context's `communication`, on the real Core through `AuthTestHost` (FR-042, FR-044).
- [X] T076 [P] [US5] Write `auth-microapp/test/presentation/api/auth_late_renewal_test.dart` for US5 scenario 6 (C8; depends on US4):
  - a renewal is held on a `Completer`, and three calls wait on it, sent through `AuthRenewalHarness.request`, which runs `onRequest` with a recording handler (T073c);
  - sign out, then release the answer;
  - the answer's tokens are revoked, nothing is stored, every call gets `unauthorized`, `AuthLateRenewalDiscardedEvent` is recorded, and the session stays signed out;
  - repeat with `grace` signing in before the answer: her session survives.

### Implementation for User Story 5

- [X] T077 [US5] Implement `AuthSignOutUseCase` in `auth-microapp/lib/src/domain/use_cases/sign_out.dart`:

  ```dart
  Future<void>? _inFlight;
  Future<void> call() => _inFlight ??= _signOut().whenComplete(() => _inFlight = null); // SO1

  Future<void> _signOut() async {
    final ended = await _endSession(AuthSessionEndReason.signedOut); // SO3: epoch, delete, publish, event
    if (ended == null) return;                                       // SO2
    unawaited(_repository.revoke(ended.tokens));                     // last, and never awaited (SO4, SC-012)
  }
  ```

- [X] T078 [US5] Implement `AuthSignOutEndpointProvider` in `auth-microapp/lib/src/presentation/inter_module/auth_sign_out_endpoint_provider.dart`, following data-model.md Sign-out endpoint (type, parameters, answer, and errors):

  ```dart
  final class AuthSignOutEndpointProvider implements DataEndpointProvider {
    AuthSignOutEndpointProvider(this._signOut);
    final Future<void> Function() _signOut;

    @override
    InterModuleEndpoint get endpoint => const InterModuleEndpoint(url: '/auth/v1/sign-out');

    @override
    Future<InterModuleCommunicationResponse<Map<String, Object?>>> handle(
      Map<String, Object?> parameters,
    ) async {
      await _signOut();
      return const InterModuleCommunicationResponse.success({});
    }
  }
  ```

- [X] T079 [US5] Make `dataEndpoints` in `auth-microapp/lib/src/auth_micro_app.dart` return `[AuthSignOutEndpointProvider(_signOut)]`. The provider is built in the constructor, and its `_signOut` awaits `_keeper.restored`, then runs `_signOutUseCase!`, an `AuthSignOutUseCase?` field built in `initialize` and cleared in `dispose`. Core may register endpoints before `initialize`.

  As built: the provider is a `late final` field, because an initializer can't reference `this`, and `_signOut` does nothing when `dispose` has cleared the use case, as the other closures do.
- [X] T080 [US5] Add "Sign out" to `auth-microapp/example/lib/sample/sample_screen.dart`. It requests `const InterModuleEndpoint(url: '/auth/v1/sign-out')` through the context's `communication`, and Core's guard then shows sign-in (SM3, SM4).

  As built: `SampleScreen` takes the context's `communication`. `example/test/sign_out_flow_test.dart` signs `ada` out, checks the sign-in screen shows within 2 s, and signs `grace` in.

**Checkpoint**: T074–T076 pass. In the example, "Sign out" reaches the sign-in screen within 2 s, and `grace` signs in next (quickstart V7, steps 4–5).

---

## Phase 8: User Story 7 - Replace the demo data source without touching the rest (Priority: P3)

**Goal**: The layers are enforced, and the domain and presentation suites pass with a second data source unchanged.

**Why before US6**: these are mostly tests, and they belong in the auth micro app's `v0.1.0`, which `core_kit` pins.

**Independent Test**: Run `flutter test test/architecture test/domain test/presentation` in `auth-microapp/`. Every suite runs twice, once per data source.

### Tests for User Story 7

- [X] T081 [P] [US7] Write `auth-microapp/test/architecture/layer_rules_test.dart` ([research R3](research.md#r3-clean-architecture-layout-and-the-test-that-enforces-it), US7 scenario 1). It parses every `import` and `export` under `auth-microapp/lib/src/**`, and fails when:
  - `domain/` reaches `data/`, `presentation/`, `l10n/`, `package:flutter/`, or any package but Foundations, except that `domain/mappers/` may reach `data/models/`;
  - `presentation/` reaches `data/`;
  - any file reaches `package:core`, `package:core_kit`, or a micro app.
- [X] T082 [P] [US7] Add `auth-microapp/test/support/data_source_variants.dart`, and make every suite under `auth-microapp/test/domain/` and `auth-microapp/test/presentation/` run once per data source, passing the variant's data source to the use cases or to `AuthTestHost`, with 0 changes to `lib/` (US7 scenario 2, SC-007):

  ```dart
  enum AuthDataSourceVariant { demo, scripted }

  abstract final class AuthDataSourceVariants {
    static void forEach(void Function(AuthDataSourceVariant variant) body) {
      for (final variant in AuthDataSourceVariant.values) {
        group('Given the ${variant.name} data source', () => body(variant));
      }
    }
  }
  ```

- [X] T083 [P] [US7] Write `auth-microapp/test/data/repositories/auth_token_model_expiry_test.dart` (US7 scenario 3). A scripted answer with lifetimes of 90 s and 600 s arrives 5 s after the request, and the stored expiries are arrival + 90 s and arrival + 600 s, not request + lifetime.

### Implementation for User Story 7

- [X] T084 [US7] Fix every violation T081–T083 find, in the files they name under `auth-microapp/lib/src/`. If there are none, record "no change" in the auth micro app's pull request description.

**As built**:
- T081: the rules are one function, checked against every file under `lib/src/` and against a table of allowed and refused imports, so a rule that stops refusing fails the suite. `domain/` also can't import `dart:ui`.
- T082: both variants go through `ScriptedRemoteDataSource`, which records the calls and, in the demo variant, hands every call with no scripted answer to `AuthDemoRemoteDataSource`. Outcomes the demo can't produce (a rejected sign-in, an unreachable renewal, a thrown error, a late revocation) are scripted in both variants.
- T082: the 13 suites that reach a data source run twice. Six don't reach one, so they run once: `auth_session_keeper_test.dart`, `entity_copy_with_test.dart`, the two mapper suites, `auth_session_telemetry_test.dart`, and `auth_session_publisher_test.dart`.
- T083: covers a sign-in and a renewal.
- T084: no change. `lib/` had no violation.

**Checkpoint**: `flutter test` in `auth-microapp/` passes, with every domain and presentation suite that reaches a data source reported twice.

---

## Phase 9: Release Readiness: `auth_microapp` `v0.1.0`

**Purpose**: cross-cutting checks for US1–US5 and US7, then the release that `core_kit` pins.

- [X] T085 [P] Write `auth-microapp/test/privacy/privacy_audit_test.dart` (FR-058–FR-061, SC-005; quickstart V5). It drives every journey the other suites cover on the real Core through `AuthTestHost`, and records `CoreAppLogger.entries`, `CoreAnalytics.events`, `CoreCrashReporter.reports`, the probe's session states and inter-module answers, and the screen's texts:
  - each sign-in outcome;
  - a renewal, a rotation, and a late renewal;
  - expiry on resume and on a call;
  - every restore discard;
  - a write that doesn't succeed;
  - sign-out with a revocation that doesn't succeed;
  - the endpoint.

  Then it searches every recorded output for `demo-pass-1`, `demo-pass-2`, and every issued `demo-at-` and `demo-rt-` token. That covers logs, analytics, crash reports, session states, inter-module answers, on-screen texts, and `toString` of every type in data-model.md. It also searches logs, analytics, crash reports, and messages for each typed username as a whole word. Session states carry the identity by design, so they're left out of that search.
  - As built: the audit runs the demo variant on the real Core, with the interceptor listed in `AuthTestHost`. It alternates real and fake time turns (`_Audit.run`), since a future made in the fake zone never completes under `runAsync` alone. A positive control proves the search finds a planted secret. A source scan of `lib/` refuses `print`, `debugPrint`, `dart:developer`, `stdout`, and `stderr`. `test/support/recorded_output.dart` writes out every field of Core's log entries, analytics events, crash reports, and inter-module answers, since those types have no `toString` of their own: the earlier checks that searched their `toString` found nothing to search. The network request records (masked `Authorization`) go through Core's own `dart:developer` log and are covered by Core's tests.
- [X] T086 [P] Write `auth-microapp/test/privacy/to_string_test.dart`: `AuthTokenModel`, `AuthTokens`, `AuthSession`, `AuthCredentials`, `AuthException`, and `AuthStoredSessionException` show presence or type only, as data-model.md Shared rules ("No secrets in text") requires.
  - As built: also covers `AuthUserModel`, `AuthStoredSessionModel`, and an `AuthException` that carries an `ApiException` with a body, which prints only the API exception's type.
- [X] T087 [P] Finish `auth-microapp/README.md` (FR-063), with these sections:
  - what the auth micro app owns;
  - how a host wires it (`core_kit`'s `.withAuth()`, or by hand as in [contracts/auth-micro-app.md](contracts/auth-micro-app.md#wiring-by-a-host));
  - that a host that never runs `checkSessionExpiry` gets no foreground check, and one without the interceptor sends calls without a token;
  - the demo accounts and outcome usernames, from [contracts/remote-data-source.md](contracts/remote-data-source.md#accounts-fr-025);
  - how to run the example, including `--dart-define=AUTH_EXAMPLE_ENVIRONMENT=production`;
  - that a real data source comes later, with the mapping in [contracts/remote-data-source.md](contracts/remote-data-source.md#a-real-backend-later).
- [X] T088 [P] Write the `0.1.0` entry in `auth-microapp/CHANGELOG.md`.
- [X] T089 Review the dartdoc of every public declaration in `auth-microapp/lib/` against the house style. Then run `flutter analyze && dart doc --dry-run` in `auth-microapp/` and `auth-microapp/example/` until both report 0 issues (FR-062; quickstart V3).
  - As built: the review added the missing "This is **not**", "Built-in", and usage paragraphs to `AuthExceptionType`, and "Built-in" to both models. Both packages report 0 issues.
- [X] T090 Run `flutter test` in `auth-microapp/` and `auth-microapp/example/`, and quickstart V2, V4, and V5. Every suite must pass, every test must be in Gherkin notation, and every acceptance scenario of US1–US5 and US7 must have a test (SC-009).
  - As built: 417 tests pass in the package and 17 in the example (420 and 17 after T090a). A scan of every test file finds a `// Feature:` header, `Given` groups, and `When …, Then …` tests throughout. Every test task of the story phases is done, and each one named the scenarios it covers.
- [X] T090a The host's state adapter in `Injector.I`, after the Phase 9 question "can AuthSessionKeeper get the state adapter from the Injector?" and "Make the change" ([research R23](research.md#r23-the-hosts-state-adapter-in-injectori), spec clarifications of 2026-12-21):
  - Core `v0.4.0`, on the branch `004-state-adapter-in-injector` from `main`: `core_startup.dart` registers `configuration.stateAdapter` with `registerCoreService<StateAdapter>` right after the console; the dartdoc of `InjectorImpl` and `CoreConfiguration.stateAdapter`, the README, the `0.4.0` changelog entry, and `version: 0.4.0`. `test/bootstrap/injector_lifecycle_test.dart` checks that a micro app's `initialize` gets the same adapter, and that an override, an unregister, and a reset keep it, with one warning each;
  - the auth micro app: `AuthMicroApp({now})`; `AuthSessionKeeper()` with `createSessionState`, which makes the store the first time only; `initialize` reads `Injector.I.get<StateAdapter>()!` and calls it after the production check. `pubspec.yaml` and `example/pubspec.yaml` pin Core `v0.4.0`, with git-ignored `pubspec_overrides.yaml` files pointing to `../core` until the tag exists;
  - tests: every keeper is `AuthSessionKeeper()..createSessionState(adapter)`; `AuthTestHost.start` takes `stateAdapter`; the keeper tests check the `StateError` and that a second `createSessionState` keeps the first store; `test/support/recording_state_adapter.dart` lets `auth_micro_app_session_test.dart` check that one `SessionState` store is made with the host's adapter across a restart;
  - the README, the `0.1.0` changelog entry, `auth-microapp/CLAUDE.md`, and the example's docs say the host gives the adapter to Core only, and that the host runs Core `0.4.0` or later;
  - as built: Core's 472 tests pass; the auth micro app's 420 and the example's 17 pass; `flutter analyze` and `dart doc --dry-run` report 0 issues in all three.

- [X] T091 Run `auth-microapp/example/` on an iOS simulator and an Android emulator for quickstart V6, V7, and V10, and record the results in the pull request description of `modular-flutter-app-auth-microapp`:
  - the startup summary (US1 scenario 4);
  - SC-001 and SC-002;
  - every error message;
  - renewal, background expiry, sign-out, and switching users;
  - the production refusal.
  - Done on iOS (iPhone 17 simulator, 2026-12-17). Sign-in for both accounts, the wrong-password message, the test call (`noConnectivity`, as the example's address never resolves), a call inside the renewal margin that kept the session, background expiry after the refresh token ran out, sign-out in about 1 s, switching to `grace`, and the production refusal all behaved as specified. The startup summary goes to Core's `dart:developer` log, which `flutter run` doesn't print. On 2026-12-21 it was read on the same simulator by starting the example with `--start-paused` and listening to the VM service's `Logging` stream: it names the development environment and the example host type, Core's four defaults (`CoreAnalytics`, `CoreCrashReporter`, `CoreAppLogger`, `CoreFeatureFlags`), the API client's address, the session's stream and `/auth/sign-in`, and the micro apps `auth`, then `sample` (US1 scenarios 3–4). The records before it show the restore reading `auth.session` and finding nothing, with no value logged. The same day, the other messages: empty fields show "Enter your username." and "Enter your password." and send nothing; `demo.locked` shows the contact-support message and clears the password; `demo.offline` shows the can't-reach-the-server message and keeps both fields; `demo.error` shows the general message and keeps both fields. Each is in the live region.
  - Done on Android (Pixel 8 emulator, Android 16, API 36, 2026-12-21), with the same results:
    - The startup summary, read the same way, names the same environment, defaults, address, session, and micro apps. The first start logs that Core wiped secure storage after the install.
    - Signing in as `ada` shows progress on the button, then Ada Demo and `ada@example.com`, in about 1 s.
    - Each error message is as specified: empty fields; `demo.locked` clears the password; `demo.offline` and `demo.error` keep both fields; a wrong password clears the password.
    - The test call right after sign-in gets `noConnectivity`, logged as `sample` with `Authorization: ***`. At 40 s, and again at 2 minutes, the auth micro app logs "Access token renewed" before the call.
    - After 5½ minutes in the background with no call, resuming the same process shows the sign-in screen, and signing in again opens the sample screen.
    - Sign-out shows the sign-in screen 0.8 s after the tap, and `grace` shows Grace Demo.
    - The production run shows "The app couldn't start", naming `AuthDemoDataSourceInProductionException` and `AuthDemoRemoteDataSource`, and "Try again" fails the same way.
    - No token or password value appears in the log.
  - Android build: Core's `permission_handler` resolves `permission_handler_android` 14.2.1, which requires apps to compile against Android 37, while Flutter's default `compileSdk` is 36. The example's `android/app/build.gradle.kts` now sets `compileSdk = 37`; `targetSdk` and `minSdk` keep Flutter's defaults. Every Android host of Core needs the same, and Core's README doesn't say so yet.
  - Finding: while the keyboard is open, the "Sign in" button sits behind it (Android too). The keyboard's done key on the password field submits, so the form still works. Cause (2026-12-21): `DsPageScaffold` puts `primaryAction` in the `Scaffold`'s `bottomNavigationBar`, which Flutter keeps at the bottom while the body shrinks above the keyboard; every Design System page with a form and a primary action has it. The fix belongs in the Design System, released through Foundations, not in this phase.
- [ ] T092 Run quickstart V8's device checks with `auth-microapp/example/` on both platforms: the restarts (US3 scenarios 1, 2, and 8; SC-003), reinstalling (US3 scenario 6), autofill (US2 scenario 11), a screen reader (US2 scenario 9), and the largest text size (US2 scenario 10, SC-010). Record the results in the pull request description.
  - Done on iOS (same simulator). A cold restart kept the session; a reinstall started signed out; the keyboard offered password autofill and the system asked to save the password; the accessibility tree labels every field and button, and the error is a live region; at the largest text size the form scrolls and every control stays reachable. VoiceOver itself wasn't run: the iOS Simulator has no VoiceOver, and the check needs a physical device.
  - Done on Android (the T091 emulator, 2026-12-21):
    - Restarts: signed in at 0:00, with calls renewing the session at 0:40 and 2:00. A stop and start at 2:15 opens the sample screen with no sign-in screen in between (frames every 0.2 s), and a start at 6:00 is still signed in (US3 scenarios 1 and 8). Signed in, stopped, and started 5 min 21 s later: the sign-in screen (scenario 2).
    - Reinstall: an uninstall and install start signed out (scenario 6).
    - TalkBack 16.0 reads every control with its label and type ("Edit box, Username", "Edit box, Password", "Show password, Button", "Sign in, Button") and announces the wrong-password message.
    - At the largest font size (200 %), nothing is cut off or overlaps, the longest message wraps, and the form scrolls with the keyboard open. The "Sign in" button stays behind the keyboard, as in T091's finding.
    - Autofill: focusing the username field starts one autofill session that covers both fields. The emulator's autofill service (Google) has nothing to offer without a signed-in Google account and a saved password, so "offers to fill both" wasn't seen.
  - Finding: TalkBack reads a new message twice, once for `SemanticsService.sendAnnouncement` and again for the live region ("Couldn't sign in / The username or password is incorrect."). The sign-in contract asks for both. Android 16 deprecates announcements in favour of live regions.
    - Fixed 2026-12-21: the screen no longer sends the announcement, and the live region alone announces the message. Flutter's engine reads a live region on both platforms when it appears or its text changes. On iOS it posts an announcement with the region's label, so VoiceOver read the message twice too. The controller already removes the message while a sign-in runs, so a repeated failure brings a new live region and is read again. `auth_sign_in_accessibility_test.dart` checks that no announcement is sent, and that a second identical failure's message is a new semantics node. The sign-in contract and research R12 changed to match. Re-checked on the emulator with TalkBack: a first wrong password and an identical second one are each read once, from the live region.
  - Still open: VoiceOver on a physical iPhone, and Android autofill with a password manager that holds `ada`.
- [X] T093 Release, with the user's go-ahead at each outward step:
  0. first Core `v0.4.0` (T090a): open the pull request `004-state-adapter-in-injector` → `main` in `modular-flutter-app-core`, merge it, tag `v0.4.0` on the merge commit, and push the tag. Then delete the auth micro app's two `pubspec_overrides.yaml` files, run `flutter pub get` in `auth-microapp/` and `auth-microapp/example/`, and commit the locks, which now resolve Core at `v0.4.0`. Done 2026-12-21: [modular-flutter-app-core#5](https://github.com/EugenioTesio/modular-flutter-app-core/pull/5) merged as `23901eb`, tagged `v0.4.0`; the auth micro app's locks in `7754858`;
  1. open the pull request `004-auth-microapp` → `main` in `modular-flutter-app-auth-microapp`;
  2. merge it;
  3. tag `v0.1.0` on the merge commit, and push the tag (FR-004).

  Done 2026-12-21: [modular-flutter-app-auth-microapp#1](https://github.com/EugenioTesio/modular-flutter-app-auth-microapp/pull/1) merged as `fd65502`, tagged `v0.1.0`. T092's two open checks (VoiceOver, Android autofill) were left for after the release.

  ```bash
  git -C auth-microapp tag -a v0.1.0 -m "auth_microapp 0.1.0" && git -C auth-microapp push origin v0.1.0
  ```

**Checkpoint**: `git ls-remote --tags https://github.com/EugenioTesio/modular-flutter-app-auth-microapp.git v0.1.0` returns the merge commit.

---

## Phase 10: User Story 6 - Add sign-in to any host with one call through `core_kit` (Priority: P2)

**Goal**: `core_kit` re-exports Core and the auth micro app, and `.withAuth()` wires sign-in into any host in one call.

**Independent Test**: Run `flutter test` in `core/packages/core_kit/` (quickstart V9). Every suite of the [contract's test table](contracts/core-kit.md#tests-fr-056) passes.

### Setup for User Story 6

- [X] T094 [US6] Start the feature branch in Core's repository, and add `core_kit`'s folder with its development files ([research R1](research.md#r1-repositories-branches-and-release-order), [R19](research.md#r19-development-files-quality-and-documentation), FR-051):

  ```bash
  git -C core switch main && git -C core pull --ff-only && git -C core switch -c 004-core-kit
  ```

  - Create `core/packages/core_kit/` with:
    - `README.md`, a stub that T117 completes;
    - `CHANGELOG.md`, with a `## 0.1.0 - Unreleased` entry in the auth micro app's format;
    - `CLAUDE.md`, adapted from `auth-microapp/CLAUDE.md`: runtime dependencies are only `flutter`, `core` by path, and `auth_microapp`; no example app; `test/support/sample_host_startup.dart` imports only `core_kit` and the state adapter;
    - `analysis_options.yaml`, a copy of Core's.
  - Add no `.gitignore` and no pull request template: Core's repository already ignores `.dart_tool/`, `build/`, and `pubspec_overrides.yaml` at any depth, and `core_kit`'s changes go through Core's pull requests.
  - In `core/analysis_options.yaml`, add `packages/**` to the excludes, with Foundations' comment, so Core's analysis skips the nested package:

    ```yaml
      exclude:
        - build/**
        # Nested packages are analyzed on their own, with their own options.
        - packages/**
    ```

  - Leave Core's `lib/`, `pubspec.yaml`, and `test/` untouched (FR-066).

- [X] T095 [US6] Write `core/packages/core_kit/pubspec.yaml` ([contracts/public-surface.md](contracts/public-surface.md#dependencies-pubspecyaml-1), FR-052). The auth micro app's tag exists by now, so no override file is needed:

  ```yaml
  name: core_kit
  description: Core, with the auth micro app wired into a host's configuration in one call.
  version: 0.1.0
  publish_to: none
  environment:
    sdk: ^3.13.0
    flutter: ">=3.47.0"
  dependencies:
    auth_microapp:
      git:
        url: https://github.com/EugenioTesio/modular-flutter-app-auth-microapp.git
        ref: v0.1.0
    core:
      path: ../.. # the Core of the same commit (FR-052)
    flutter:
      sdk: flutter
  dev_dependencies:
    fake_async: ^1.3.3
    flutter_lints: ^6.0.0
    flutter_test:
      sdk: flutter
    switchable_state_riverpod: ^0.2.0
    yaml: ^3.1.4
  ```

- [X] T096 [P] [US6] Write `core/packages/core_kit/test/support/core_kit_test_store.dart`: `CoreKitTestStore`, an in-memory `SecureKeyValueStore`. Copy no loopback server: T105 imports Core's own `core/test/support/loopback_server.dart` by relative path, from the same commit ([research R17](research.md#r17-core_kit)). No plugin double is needed: the tests register stores through `CoreConfiguration.overrides` ([research R18](research.md#r18-test-strategy)).
- [X] T097 [P] [US6] Write the sample micro apps in `core/packages/core_kit/test/support/`:
  - `SampleMicroApp`, in `sample_micro_app.dart`. Its `/sample` route requires sign-in and is the initial location. Its screen shows the identity and offers to send `GET /me` and to sign out through `/auth/v1/sign-out`.
  - `SecondSampleMicroApp`, in the same file. It records its context's `session.changes`.
  - `FlakyMicroApp`, in `flaky_micro_app.dart`. Its `initialize` throws on the first call only, for the retry test.
- [X] T098 [US6] Write the host's startup and the test host in `core/packages/core_kit/test/support/` (after T096–T097):
  - `sample_host_startup.dart` is the startup code a host writes. It imports only `package:core_kit/core_kit.dart` and `package:switchable_state_riverpod/switchable_state_riverpod.dart`, so it builds no widget and takes its micro apps and screen builders as parameters (SC-013):

    ```dart
    abstract final class SampleHostStartup {
      static CoreConfiguration configuration({
        required List<MicroApp> microApps,
        required Uri baseUrl,
        required CoreNotFoundBuilder notFoundBuilder,
        required CoreStartupExceptionBuilder startupExceptionBuilder,
        AppInfoEnvironment environment = AppInfoEnvironment.development,
        List<ApiCallInterceptor> apiInterceptors = const [],
      }) => CoreConfiguration(
        hostType: CoreHostType.example,
        microApps: microApps,
        environment: environment,
        environmentValues: {for (final value in AppInfoEnvironment.values) value: CoreEnvironmentValues(baseUrl: baseUrl)},
        apiInterceptors: apiInterceptors,
        stateAdapter: RiverpodStateAdapter(),
        initialLocation: '/sample',
        notFoundBuilder: notFoundBuilder,
        startupExceptionBuilder: startupExceptionBuilder,
      ).withAuth();
    }
    ```

  - `sample_host_screens.dart`: `abstract final class SampleHostScreens` with `notFound` and `startupFailed`, each constructing a plain widget class. The "startup failed" screen has a "Try again" button that calls `retry`, for T109.
  - `core_kit_test_host.dart`: `CoreKitTestHost.start(tester, {required microApps, …, onStartupException})` builds the configuration through `SampleHostStartup.configuration(…)` with `SampleHostScreens`, adds `.copyWith(overrides: …)` registering one `CoreKitTestStore` as the general `KeyValueStore` and another as the unnamed `SecureKeyValueStore`, both kept for the whole test so a stored session survives a second startup, starts Core and disposes it as `auth-microapp/test/support/auth_test_host.dart` does (unawaited, driven by `tester.runAsync` turns and pumps; awaiting `CoreBootstrap.run` in a widget test never returns), and settles. It lists a test-only micro app before the auth micro app, after `.withAuth()` (`copyWith(microApps: [registrar, ...microApps])`), whose `initialize` registers its `dataSource`, by default `AuthDemoRemoteDataSource(delay: Duration.zero)`, with `Injector.I.registerSingleton<AuthRemoteDataSource>(…, instanceName: AuthMicroApp.microAppId)`, as `auth-microapp/test/support/auth_test_data_source_micro_app.dart` does. T099–T101 call `SampleHostStartup.configuration(…)` directly, to inspect the configuration without starting Core.

### Tests for User Story 6

- [X] T099 [P] [US6] Write `core/packages/core_kit/test/with_auth/order_test.dart` (K3, US6 scenario 1). A configuration with micro apps `[a, b]`, wrappers `[w1, w2]`, and interceptors `[i1, i2]` becomes data-model.md Configuration after `.withAuth()`: `microApps` `[auth, a, b]`, `sessionChanges` and `signInPath` set, `appWrappers` with the watcher's wrapper first, and `apiInterceptors` `[i1, i2, auth.apiCallInterceptor]`, the auth micro app's interceptor as it is. Every other field is unchanged.
- [X] T100 [P] [US6] Write `core/packages/core_kit/test/with_auth/conflicts_test.dart` (K1, K5, US6 scenario 4). Each conflict alone, all three together, and `.withAuth()` called twice each throw `CoreKitAuthConflictException`, whose `conflicts` and `toString` name each one.
- [X] T101 [P] [US6] Write `core/packages/core_kit/test/with_auth/data_source_test.dart` (K2, US6 scenario 5). With no data source, the auth micro app uses `AuthDemoRemoteDataSource`; with one given, it uses that one.
- [X] T102 [P] [US6] Write `core/packages/core_kit/test/lifecycle/lifecycle_watcher_test.dart`, covering rules LW1–LW4 ([contracts/core-kit.md](contracts/core-kit.md#the-lifecycle-watcher)): a resume runs the check once, pausing, hiding, and inactive run nothing, the child isn't rebuilt, and the listener is disposed.
- [X] T103 [P] [US6] Write `core/packages/core_kit/test/integration/guard_test.dart` (US6 scenario 2):
  - signed out, `/sample` leads to `/auth/sign-in`, and signing in as `ada` reaches `/sample`;
  - signed in, opening `/auth/sign-in` is left by Core's guard (spec Edge Cases).
- [X] T104 [P] [US6] Write `core/packages/core_kit/test/integration/session_test.dart`: both sample micro apps' `SessionContext` follow sign-in and sign-out (US6, FR-054).
- [X] T105 [P] [US6] Write `core/packages/core_kit/test/integration/token_test.dart`, with Core's `LoopbackServer` as the base address, imported as `'../../../../test/support/loopback_server.dart'` (US6 scenario 3, US4 scenario 1):
  - the server receives `Authorization: Bearer demo-at-…`;
  - a host interceptor that sets `Authorization: Bearer host` is overridden;
  - a `401` answer returns `unauthorized` to the sample micro app, and the session stays (spec Edge Cases).

  Core's console goes to `dart:developer` through `CoreBootstrap.run`, so this suite can't read the masked "sent" record. Core's own suite proves that interceptor-set headers are masked, and T091 checks it by hand (quickstart V7, step 1).
- [X] T106 [P] [US6] Write `core/packages/core_kit/test/integration/resume_test.dart` (US3 scenario 4 through `.withAuth()`):
  - set up `AuthDemoRemoteDataSource(delay: Duration.zero, refreshTokenLifetime: const Duration(seconds: 1))`;
  - sign in, let 2 s of real time pass in `tester.runAsync`, then pause and resume through `tester.binding.handleAppLifecycleStateChanged`;
  - expect the sign-in screen, and after signing in again, `/sample`.
- [X] T107 [P] [US6] Write `core/packages/core_kit/test/integration/sign_out_test.dart` (US5 scenarios 1 and 5):
  - the sample micro app signs out through `/auth/v1/sign-out` and lands on sign-in;
  - `grace` signs in next, and the sample screen shows Grace.
- [X] T108 [P] [US6] Write `core/packages/core_kit/test/integration/production_test.dart` (US6 scenario 5): `.withAuth()`, with no test data source registered first, started in production, reaches `onStartupException` with `AuthDemoDataSourceInProductionException`, before the first screen.
- [X] T109 [P] [US6] Write `core/packages/core_kit/test/integration/retry_test.dart` (US3 scenario 7). With `[FlakyMicroApp()]`, startup stops after the auth micro app restored. Tapping "Try again" re-runs it, and the session is followed again from its current state:
  - signed out leads to the sign-in screen;
  - with a stored session from a previous sign-in, it leads to `/sample`.
- [X] T110 [P] [US6] Write `core/packages/core_kit/test/architecture/dependency_rules_test.dart` (FR-052): the runtime dependencies are exactly `flutter`, `core` as the path `../..`, and `auth_microapp` at `v0.1.0`.
- [X] T111 [P] [US6] Write `core/packages/core_kit/test/architecture/single_import_test.dart` (SC-013, US6 scenario 6):

  ```dart
  final imports = RegExp(r"^import\s+'([^']+)';", multiLine: true)
      .allMatches(File('test/support/sample_host_startup.dart').readAsStringSync())
      .map((match) => match.group(1)!)
      .toSet();
  expect(imports, {
    'package:core_kit/core_kit.dart',
    'package:switchable_state_riverpod/switchable_state_riverpod.dart',
  });
  ```

### Implementation for User Story 6

- [X] T112 [P] [US6] Create `CoreKitAuthConflictType` and `CoreKitAuthConflictException` in `core/packages/core_kit/lib/src/exceptions/core_kit_auth_conflict_exception.dart`. The field is data-model.md `CoreKitAuthConflictException.conflicts`, which is never empty. Its `toString` follows [contracts/core-kit.md](contracts/core-kit.md#conflicts):

  ```dart
  @override
  String toString() => 'CoreKitAuthConflictException: the configuration already has '
      '${conflicts.map(_describe).join(', ')}';

  static String _describe(CoreKitAuthConflictType type) => switch (type) {
    CoreKitAuthConflictType.sessionChanges => 'a session stream (sessionChanges)',
    CoreKitAuthConflictType.signInPath => 'a sign-in path (signInPath)',
    CoreKitAuthConflictType.authMicroApp => 'the auth micro app (a micro app with the id auth)',
  };
  ```

- [X] T113 [P] [US6] No task: `core_kit` has no interceptor of its own, because `.withAuth()` lists the auth micro app's `ApiCallInterceptor` as it is ([contracts/core-kit.md](contracts/core-kit.md#the-interceptor), T073a–T073c). Mark it done once T115 lists the interceptor directly.
- [X] T114 [P] [US6] Create the internal `CoreKitAuthLifecycleWatcher` in `core/packages/core_kit/lib/src/core_kit_auth_lifecycle_watcher.dart`. It has the contract's widget and `wrapperFor`, and the same `State` as T062: it owns an `AppLifecycleListener(onResume: () => unawaited(widget.onResume()))`, disposes it, and its `build` returns `widget.child` (LW1–LW4).
- [X] T115 [US6] Implement the `CoreKitAuth` extension in `core/packages/core_kit/lib/src/core_kit_auth.dart` (after T112 and T114), with the dartdoc of [contracts/core-kit.md](contracts/core-kit.md#corekitauth). It follows data-model.md Configuration after `.withAuth()`:

  ```dart
  extension CoreKitAuth on CoreConfiguration {
    CoreConfiguration withAuth() {
      final conflicts = {
        if (sessionChanges != null) CoreKitAuthConflictType.sessionChanges,
        if (signInPath != null) CoreKitAuthConflictType.signInPath,
        if (microApps.any((app) => app.id == AuthMicroApp.microAppId)) CoreKitAuthConflictType.authMicroApp,
      };
      if (conflicts.isNotEmpty) throw CoreKitAuthConflictException(conflicts: conflicts); // K1, K5
      final auth = AuthMicroApp(); // K2: it reads the state adapter from Injector.I and registers its own data source
      return copyWith(                                                                      // K3
        microApps: [auth, ...microApps],
        sessionChanges: auth.sessionChanges,
        signInPath: auth.signInPath,
        appWrappers: [CoreKitAuthLifecycleWatcher.wrapperFor(auth), ...appWrappers],
        apiInterceptors: [...apiInterceptors, auth.apiCallInterceptor],
      );
    }
  }
  ```

- [X] T116 [US6] Write `core/packages/core_kit/lib/core_kit.dart`, with library dartdoc and the four exports of [contracts/public-surface.md](contracts/public-surface.md#exports-libcore_kitdart) (FR-053).
- [X] T117 [P] [US6] Write the documentation:
  - `core/packages/core_kit/README.md` (FR-063): what `core_kit` owns, the host's dependency and the one-call integration from [contracts/core-kit.md](contracts/core-kit.md#a-hosts-dependency), the rule to depend on it in place of `core`, the conflicts, and the default demo with its production refusal;
  - `core/packages/core_kit/CHANGELOG.md`: the `0.1.0` entry, stating the Core and auth micro app versions it builds on;
  - `core/README.md`: a short section, "Sign-in with `core_kit`", that points hosts that need sign-in to `packages/core_kit/` and says to depend on it in place of `core` (FR-053, FR-066).
- [X] T118 [US6] Run `flutter analyze && dart doc --dry-run && flutter test` in `core/packages/core_kit/` until there are 0 issues and every suite passes (FR-062, FR-056; quickstart V9). Then run `flutter analyze && flutter test` in `core/`: Core still reports 0 issues and passes, with the nested package excluded (FR-066).
- [X] T119 [US6] Release, with the user's go-ahead at each outward step: open the pull request `004-core-kit` → `main` in `modular-flutter-app-core`, and merge it. Then tag the merge commit `core_kit-v0.1.0` and push the tag. Core gets no `vX.Y.Z` tag, because its package didn't change:

  ```bash
  git -C core switch main && git -C core pull --ff-only && git -C core tag core_kit-v0.1.0 && git -C core push origin core_kit-v0.1.0
  ```

**As built** (2026-12-21), where it differs from the tasks above:

- T094: the branch is `004-core-kit`. Core's `004-auth-microapp` already exists: it is the merged branch of Core `v0.2.0`.
- T096–T098: `test/support/` also has `sample_screen.dart`, `header_interceptor.dart`, and `core_kit_test_data_source_micro_app.dart`, the micro app that registers the test's data source first. `CoreKitTestHost` pumps 1 ms per turn: a pump with no duration runs no timers, and Core's network client waits on some.
- T101: `data_source_test.dart` starts Core instead of inspecting the configuration, because the auth micro app registers its data source in `initialize`.
- T105: the suite turns off the test binding's HTTP stub to reach the loopback server, and waits out the HTTP client's 3 s keep-alive before each test ends. The `401` case also checks the single retry, with a renewed token.
- T112: `CoreKitAuthConflictException` compares by value, as the conventions ask of exceptions.
- T118: `core_kit` has 30 tests and Core 472, all passing, with 0 analyzer and doc issues. Core's `lib/`, `pubspec.yaml`, and `test/` are the same as in `v0.4.0`.
- T119: [modular-flutter-app-core#6](https://github.com/EugenioTesio/modular-flutter-app-core/pull/6) merged as `5cb3ff8`, tagged `core_kit-v0.1.0`. A new package that depends on the tag resolves `core_kit` 0.1.0 with Core 0.4.0 from the same commit, and analyzes with 0 issues.

**Checkpoint**: `core_kit-v0.1.0` is tagged in Core's repository. A host adds sign-in with 1 dependency change and 1 call (SC-013).

---

## Phase 11: Polish & Cross-Cutting Concerns: the Container

**Purpose**: pin the auth micro app's release and Core's repository at `core_kit-v0.1.0` in the container, record `core_kit`'s role, and validate the whole feature.

- [X] T120 On the container's `004-auth-microapp` branch, pin `auth-microapp/` at `v0.1.0` and move `core/` to `core_kit-v0.1.0`. Check that `.gitmodules` lists `auth-microapp` with `branch = main` and has no `core-kit` entry (FR-002, FR-051; quickstart V1):

  ```bash
  git -C auth-microapp checkout v0.1.0 && git -C core checkout core_kit-v0.1.0 && git add auth-microapp core .gitmodules
  ```

- [X] T121 [P] Add the `core_kit` bullet of [contracts/core-kit.md](contracts/core-kit.md#container-documentation-fr-057) to "Where implementations live" in `CLAUDE.md` (FR-057).
- [X] T122 From a fresh clone of the container, run quickstart V1, V2, V3, V9, and V11 across `auth-microapp/`, `core/packages/core_kit/`, `foundations/`, and `core/`. V1 is US1 scenario 1 at the release pins. `git diff main --stat -- foundations` must show only the pointer's move to `v0.7.0`, and `git -C core diff --stat v0.4.0 core_kit-v0.1.0 -- lib pubspec.yaml test` must print nothing (FR-066, SC-011).
  Done 2026-12-21, from a fresh clone of `004-auth-microapp`:

  - V1: `auth-microapp` is at `v0.1.0` and `core` at `core_kit-v0.1.0`; the listed files are there.
  - V2, V3, V9: tests, `flutter analyze`, and `dart doc --dry-run` pass with 0 issues in `foundations/` (284 tests), `core/` (472), `core/packages/core_kit/` (30), `auth-microapp/` (422), and `auth-microapp/example/` (17).
  - V11: Core's `lib/`, `pubspec.yaml`, and `test/` don't differ between `v0.4.0` and `core_kit-v0.1.0`.

- [X] T123 With the user's go-ahead, open the container's pull request from `004-auth-microapp`. It contains the new `auth-microapp` submodule, the moved `core` pointer, `.gitmodules`, `CLAUDE.md`, and `specs/004-auth-microapp/`.

  Done 2026-12-21: [modular-flutter-app-container#13](https://github.com/EugenioTesio/modular-flutter-app-container/pull/13), ready for review. T092's two open checks are listed in it.

---

## Dependencies & Execution Order

### Phase Dependencies

| Phase | Depends on | Blocks |
|-------|------------|--------|
| 1 Setup | nothing (T001 needs the user's approval) | everything |
| 2 Foundational | Setup | every story |
| 3 US1 | Foundational | US2–US5 (they extend `auth_micro_app.dart` and the example) |
| 4 US2 | US1 | the release |
| 5 US3 | US1 | the release |
| 6 US4 | US1 | US5's T076, the release |
| 7 US5 | US1; T076 also needs US4 | the release |
| 8 US7 | US2–US5, whose suites it runs twice; T081 can start right after Phase 2 | the release |
| 9 Release `auth_microapp` | US1–US5, US7 | US6 |
| 10 US6 `core_kit` | the auth micro app's `v0.1.0` tag (T093) | Phase 11 |
| 11 Container | US6 released (T119) | the feature's pull request |

### User Story Dependencies

- **US1 (P1)**: needs only the foundation. It creates `AuthMicroApp`, the screen's layout, and the example.
- **US2 (P1)**: adds behavior to US1's screen and route. Its domain and widget tests need nothing from other stories.
- **US3, US4, US5 (P2)**: each adds one member to `auth_micro_app.dart` and one piece to the example. Their tests don't depend on each other, except T076, which needs US4's renewal.
- **US7 (P3)**: guards what US1–US5 built.
- **US6 (P2)**: lives in Core's repository, in `packages/core_kit/`, and starts only once the auth micro app is released.

### Within Each User Story

- Write the tests first, and see them fail.
- Then build entities, use cases, presentation, and the composition root, in that order.
- Example changes come last.
- The story's checkpoint passes before its pull request is updated.

### Parallel Opportunities

- **Setup**: T005 and T006, after T004.
- **Foundational**:
  - T007–T010 together;
  - T011 and T012;
  - T013–T015;
  - all tests T016–T023;
  - the implementations T025–T029, and then T031–T033.
- **Every story**: its test tasks marked [P].
- **After US1**: US3, US4, and US5 can be built by different people. Only `auth_micro_app.dart` and `example_configuration.dart` are shared, each gaining a member, so merge them in story order.
- **US6**: every test, T099–T111, and T112–T114 together.

---

## Parallel Example: Foundational

```bash
# Types with no dependencies:
Task: "T007 AuthException in auth-microapp/lib/src/exceptions/auth_exception.dart"
Task: "T008 AuthStoredSessionException in auth-microapp/lib/src/exceptions/auth_stored_session_exception.dart"
Task: "T009 AuthCredentials in auth-microapp/lib/src/domain/entities/auth_credentials.dart"
Task: "T010 AuthTokens in auth-microapp/lib/src/domain/entities/auth_tokens.dart"

# Then all foundation tests at once (T016–T023), then the independent implementations:
Task: "T025 AuthStoredSessionModel in auth-microapp/lib/src/data/models/auth_stored_session_model.dart"
Task: "T026 AuthSessionLocalStore in auth-microapp/lib/src/data/local/auth_session_local_store.dart"
Task: "T027 AuthDemoRemoteDataSource in auth-microapp/lib/src/data/data_sources/auth_demo_remote_data_source.dart"
Task: "T028 AuthAnalyticsEvents and AuthSessionTelemetry in auth-microapp/lib/src/presentation/analytics/"
Task: "T029 AuthLocalizations in auth-microapp/lib/src/l10n/"
```

## Parallel Example: User Story 1

```bash
Task: "T035 dependency rules test in auth-microapp/test/architecture/dependency_rules_test.dart"
Task: "T036 AuthTestHost and AuthProbeMicroApp in auth-microapp/test/support/"
Task: "T037 MicroApp contract test in auth-microapp/test/micro_app/auth_micro_app_contract_test.dart"
Task: "T038 example startup test in auth-microapp/example/test/startup_test.dart"
Task: "T039 example wiring and sample tests in auth-microapp/example/test/"
# Then:
Task: "T040 AuthDemoDataSourceInProductionException"
Task: "T041 sign-in screen layout"
Task: "T044 ExampleScreens"
Task: "T045 SampleMicroApp and SampleScreen"
```

## Parallel Example: User Story 2

```bash
Task: "T047 sign-in use case test"
Task: "T048 screen behavior test"
Task: "T049 accessibility test"
Task: "T050 example sign-in flow test"
Task: "T051 AuthSignInFormState"
Task: "T052 AuthSignInUseCase"
```

## Parallel Example: User Story 3

```bash
Task: "T056 restore test"
Task: "T057 expiry check test"
Task: "T058 AuthMicroApp session test"
Task: "T059 example lifecycle watcher test"
Task: "T060 AuthCheckExpiryUseCase"
Task: "T062 ExampleAuthLifecycleWatcher"
```

## Parallel Example: User Story 4

```bash
Task: "T064 renewal test"
Task: "T065 interceptor rules test"
Task: "T066 concurrency test"
Task: "T067 example adapter test"           # later deleted by T073d
Task: "T069 AuthApiCallInterceptor interface"  # later replaced by T073c
Task: "T072 ExampleAuthInterceptor"        # later deleted by T073d
# Then, in order: T073a Foundations, T073b Core, T073c the auth micro app, T073d the example; T073e alongside.
```

## Parallel Example: User Story 5

```bash
Task: "T074 sign-out test"
Task: "T075 endpoint test"
Task: "T076 late renewal test"
```

## Parallel Example: User Story 7

```bash
Task: "T081 layer rules test"
Task: "T082 data source variants"
Task: "T083 expiry-on-arrival test"
```

## Parallel Example: User Story 6

```bash
# All suites at once:
Task: "T099 order"
Task: "T100 conflicts"
Task: "T101 data source"
Task: "T102 lifecycle watcher"
Task: "T103 guard"
Task: "T104 session"
Task: "T105 token"
Task: "T106 resume"
Task: "T107 sign-out"
Task: "T108 production"
Task: "T109 retry"
Task: "T110 dependency rules"
Task: "T111 single import"
# Then the two internal pieces:
Task: "T112 CoreKitAuthConflictException"
Task: "T114 CoreKitAuthLifecycleWatcher"
```

---

## Implementation Strategy

### MVP first (User Story 1)

1. Phase 1 (Setup): T001 waits for the user's approval to create the repositories.
2. Phase 2 (Foundational).
3. Phase 3 (US1).
4. **Stop and validate**: the example opens on the sign-in screen from a fresh checkout, the dependency audit passes, and production is refused.

Then add US2 straight away. It's also P1, and it's what makes the screen sign the user in.

### Incremental delivery

1. US1, then US2: the user signs in with a demo account.
2. US3: the session survives restarts and ends when it should.
3. US4: other micro apps' calls carry the token.
4. US5: sign-out from anywhere.
5. US7: the layers are guarded, and the suites run on two data sources.
6. Release `auth_microapp` `v0.1.0` (Phase 9).
7. US6: `core_kit-v0.1.0` in Core's repository, so every host gets sign-in in one call.
8. The container pins both releases (Phase 11).

Each step ends at a checkpoint that runs on its own. Commit after each task or logical group, in the submodule that owns it.

### Parallel team strategy

After Phase 2 and US1:
- Developer A: US2;
- Developer B: US3, then US5;
- Developer C: US4, then US7's tests.

They merge `auth_micro_app.dart` and `example_configuration.dart` in story order. US6 waits for the release.

---

## Requirement Coverage

| Requirements | Tasks |
|--------------|-------|
| FR-001–FR-004 | T001–T003, T087–T088, T093, T120 |
| FR-005–FR-009 | T004, T030, T035, T042, T081 |
| FR-010–FR-012 | T037, T042, T055, T061, T071, T079 |
| FR-013–FR-022 | T029, T041, T048–T049, T051–T055 |
| FR-023–FR-031 | T012, T019, T027, T030, T037, T040 |
| FR-032–FR-037 | T010, T020, T024–T026, T030–T033, T056, T058 |
| FR-038–FR-040 | T057, T060–T061, T064–T066, T068–T071 |
| FR-041–FR-044 | T074–T080 |
| FR-045–FR-050 | T005, T038–T039, T044–T046, T050, T062–T063, T072–T073, T080 |
| FR-051–FR-057 | T094–T119, T121 |
| FR-058–FR-061 | T028, T030, T085–T086, T105 |
| FR-062–FR-066 | T089–T090, T117–T118, T122; the conventions above |
| SC-001, SC-002 | T050, T091 |
| SC-003, SC-004 | T037, T056, T092 |
| SC-005 | T085, T086 |
| SC-006 | T035 |
| SC-007 | T015, T082 |
| SC-008 | T066 |
| SC-009 | T090, T118 |
| SC-010 | T049, T092 |
| SC-011 | T122 |
| SC-012 | T074 |
| SC-013 | T098, T111 |

---

## Notes

- [P] tasks touch different files and don't depend on unfinished tasks. [USn] labels map tasks to stories.
- Verify that the tests fail before implementing.
- Stop at any checkpoint to validate a story on its own.
- A fragment shows a shape, not every line. The contracts and the data model stay the reference, and dartdoc is required even where a fragment leaves it out.
- Code goes in the submodules, `auth-microapp/` and `core/packages/core_kit/`. Edit their files with Edit or Write, not through the shell, so the submodules' own hooks run (container `CLAUDE.md`).
