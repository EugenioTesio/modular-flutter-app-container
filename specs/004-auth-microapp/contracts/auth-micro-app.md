# Contract: `AuthMicroApp` and What It Gives Hosts

This contract covers FR-006–FR-012, FR-022, FR-031–FR-044, FR-058–FR-061, and SC-003, SC-004, SC-008, and SC-012. It's the auth micro app's side of spec 003's [session contract](../../003-core-module/contracts/session.md). The decisions behind it are in [research R4–R10](../research.md#r4-authmicroapp-the-composition-root).

## `AuthMicroApp`

```dart
/// Micro app that signs the user in and out, keeps the tokens, and
/// publishes the session to the host.
final class AuthMicroApp implements MicroApp {
  /// Creates the auth micro app.
  ///
  /// Parameters:
  /// * [now] - Optional source of the current time; defaults to
  ///   [DateTime.now]. Tests pass a controlled one, which the demo data
  ///   source also uses.
  AuthMicroApp({DateTime Function() now = DateTime.now});

  /// Identifier of the auth micro app: `auth`.
  static const String microAppId = 'auth';

  /// Path of the sign-in route: `/auth/sign-in`.
  static const String signInRoutePath = '/auth/sign-in';

  // Host pieces, ready from construction (FR-012).
  Stream<SessionState> get sessionChanges;
  String get signInPath;                    // == signInRoutePath
  Future<void> checkSessionExpiry();        // run on every return to the foreground
  ApiCallInterceptor get apiCallInterceptor; // Foundations' contract, implemented internally

  // MicroApp
  @override String get id;                  // 'auth'
  @override Set<String> get storedKeys;     // {'auth.session'}
  @override Future<void> initialize();
  @override List<MicroAppRouteNode> get routes;
  @override List<LocalizationsDelegate<Object?>> get localizationsDelegates; // [AuthLocalizations.delegate]
  @override List<DataEndpointProvider> get dataEndpoints;                     // [sign-out]
  @override List<WidgetEndpointProvider> get widgetEndpoints;                 // []
  @override Future<void> dispose();
}
```

### Routes (FR-010, FR-011)

| Path | Requires sign-in | Presentation | Builds |
|------|------------------|--------------|--------|
| `/auth/sign-in` | no | page | `StateScope.group(owns: [authSignInFormState], child: AuthSignInScreen(…))` |

The auth micro app declares no other route. Core's checks pass: the route at `signInPath` exists, and doesn't need sign-in (spec 003 FR-084).

### Wiring by a host

```dart
final auth = AuthMicroApp(); // it brings its own data source, and reads Core's state adapter

CoreConfiguration(
  // …
  stateAdapter: const RiverpodStateAdapter(),         // the host's choice, given to Core only
  microApps: [auth, ...others],                       // first
  sessionChanges: auth.sessionChanges,
  signInPath: auth.signInPath,
  appWrappers: [LifecycleWatcherOf(auth.checkSessionExpiry), ...wrappers], // outermost
  apiInterceptors: [...interceptors, auth.apiCallInterceptor],             // last, as it is
);
```

`core_kit`'s `.withAuth()` does exactly this, with its own lifecycle watcher ([core-kit.md](core-kit.md)), and the example does it by hand with a copy of it ([example-host.md](example-host.md)). The interceptor needs no adapter: it is Foundations' `ApiCallInterceptor`, which Core runs directly. The auth micro app holds no widget for the app's lifecycle and no Core type. A host that never runs the expiry check gets no check on returning to the foreground. One that leaves out the interceptor sends calls without a token. The README says so.

## `initialize` and `dispose`

| # | Rule | Requirement |
|---|------|-------------|
| L1 | `initialize` reads its context as `Injector.I.get<MicroAppContext>(instanceName: 'auth')!`, and uses only its capabilities: the secure store, the logger, analytics, the crash reporter, app information, and, for a real data source, the API client. | FR-006 |
| L1a | `initialize` registers the auth micro app's data source, `final authRemoteDataSource = Injector.I.registerSingleton<AuthRemoteDataSource>(…, instanceName: 'auth')`: for now an `AuthDemoRemoteDataSource` with 60-second access tokens, 5-minute refresh tokens, and the micro app's `now`. When a data source is already registered there, registering does nothing and returns that one (Core's `InjectorImpl`). `initialize` passes the returned instance to the repository; there is no separate `get`. A test that needs another data source registers it under `auth` before the auth micro app initializes, from a test-only micro app listed first. Each start of Core makes a new `Injector.I`, so that micro app registers it again on a restart or a retry. | FR-009 |
| L1b | `initialize` reads the host's state adapter as `Injector.I.get<StateAdapter>()!`, unnamed, which Core registers from `v0.4.0` on, and gives it to the keeper's `createSessionState` after the production check (L2). The keeper makes the session state store with it the first time; a later `initialize`, after a restart or a retry, keeps that store and its listeners. The host gives the adapter to Core only. | FR-033 |
| L2 | When `appInfo.environment` is `production` and the registered data source is an `AuthDemoRemoteDataSource`, `initialize` throws `AuthDemoDataSourceInProductionException` before it touches any store. Until a real data source exists, that is every production start. Core's startup stops, and its "startup failed" screen shows the exception's message in non-release builds. | FR-031, US1 scenario 5, US6 scenario 5 |
| L3 | `initialize` restores the session from the secure store only, with no network call, and completes the keeper's restore. The first state reaches the listener within 1 second of `initialize` starting. | FR-034, SC-004 |
| L4 | A restore that finds an unreadable, incomplete, or unknown-format value, or an expired refresh token, deletes it, starts signed out, and logs a warning that names the cause without any value. | FR-034, US3 scenarios 2–3 |
| L5 | `dispose` cancels pending work, drops the context, and resets the keeper's restore. It doesn't close `sessionChanges`. | FR-037 |
| L6 | `initialize` after `dispose` works the same as the first time. | FR-037, US3 scenario 7 |

## The session stream

`sessionChanges` is one `Stream<SessionState>` for the life of the `AuthMicroApp` object.

| # | Rule | Requirement |
|---|------|-------------|
| SS1 | On each listen, the stream waits for the current restore, then adds the current state: `Authenticated(identity)` or `Unauthenticated()`. | FR-033 |
| SS2 | After that, it adds one state per sign-in, sign-out, expiry, rejection, and change of identity details, and never a state equal to the last one. | FR-033 |
| SS3 | A listener that comes after the previous one cancelled, as Core's retry does, first gets the current state (SS1). | FR-033, FR-037 |
| SS4 | The stream never adds an error and never closes. | spec 003 S5 |
| SS5 | No state holds a token. The identity holds `userId`, and optionally `displayName` and `email`. | FR-035 |

## The expiry check

```dart
/// Checks whether the session's refresh token has expired, and ends the
/// session when it has.
///
/// Returns when the check is done. It never throws.
Future<void> checkSessionExpiry();
```

| # | Rule | Requirement |
|---|------|-------------|
| W1 | A host runs it on every return to the foreground. `core_kit`'s lifecycle watcher, and the example's copy, call it from `AppLifecycleListener.onResume` ([core-kit.md](core-kit.md#the-lifecycle-watcher)). | FR-038 |
| W2 | It waits for the current restore, then checks the refresh token. If it has expired, the session ends with reason `expired`: the stored session is deleted, then `Unauthenticated()` is published. | FR-038, US3 scenario 4 |
| W3 | Otherwise nothing changes and nothing is published. Time in the background ends nothing by itself. Signed out, it does nothing. | FR-038, US3 scenario 5 |
| W4 | It never renews and never navigates. Core's guard moves the user to sign-in. | FR-038 |
| W5 | Called before `initialize` or after `dispose`, it waits for the next restore, like the interceptor. | FR-037 |

## The API call interceptor

The contract is Foundations' `ApiCallInterceptor` (Foundations `v0.7.0`, [research R22](../research.md#r22-the-api-call-interceptor-contract-in-foundations)). The auth micro app implements it internally as `AuthApiCallInterceptor`, and gives hosts the one instance as `AuthMicroApp.apiCallInterceptor`:

```dart
// package:foundations/foundations.dart
abstract interface class ApiCallInterceptor {
  Future<void> onRequest(ApiCall call, ApiCallRequestHandler handler);
  Future<void> onError(ApiCall call, ApiException exception, ApiCallErrorHandler handler);
}
// ApiCallRequestHandler: next(call), resolve(response), reject(exception)
// ApiCallErrorHandler:   next(exception), resolve(response), reject(exception), retry()

// auth_microapp, lib/src/presentation/api/auth_api_call_interceptor.dart (not exported)
final class AuthApiCallInterceptor implements ApiCallInterceptor { … }
```

Before the call (`onRequest`):

| # | Rule | Requirement |
|---|------|-------------|
| C1 | `call.owner == 'auth'`: `handler.next(call)`, headers unchanged. | FR-039, US4 scenario 7 |
| C2 | Waits for the current restore before deciding. | FR-033 |
| C3 | Signed out: `handler.next(call)`, headers unchanged. | US4 scenario 2 |
| C4 | Refresh token expired: the session ends with reason `expired`, then `handler.reject(ApiException(type: unauthorized))`. | FR-039, US4 scenario 5 |
| C5 | Access token expires more than 30 seconds from now: `call.headers['Authorization'] = 'Bearer <access token>'`, `handler.next(call)`. | FR-039, US4 scenario 1 |
| C6 | Otherwise renew. One renewal at a time: a call that needs one while one runs waits for it. | FR-039, US4 scenarios 3–4, SC-008 |
| C7 | Renewal succeeds in the same epoch: the tokens are stored (the refresh token and its full lifetime replaced when the answer brings one), the identity is updated when it changed, the new access token is set, `handler.next(call)`. | FR-029, FR-032, US4 scenario 3, US3 scenario 8 |
| C8 | Renewal answers after the epoch changed: the answer is discarded, nothing is stored, its tokens are revoked without waiting, every waiting call gets `handler.reject(unauthorized)`. | FR-039, US5 scenario 6 |
| C9 | Renewal `tokenRejected`, `invalidCredentials`, or `accountLocked`, or an identity with another user id: the session ends with reason `rejected`, `handler.reject(unauthorized)`. | FR-039, US4 scenario 5 |
| C10 | Renewal `unreachable`: `handler.reject` with its `ApiException`, or `noConnectivity`. The session stays. | FR-039, US4 scenario 6 |
| C11 | Renewal `backendError`: `handler.reject` with its `ApiException`, or `serverError`. The session stays. | FR-039 |
| C12 | The token is written only into `call.headers`. It is never returned, logged, or published. When it sets one, the interceptor remembers the session's epoch for that call. | FR-040 |

When a sent call fails (`onError`):

| # | Rule | Requirement |
|---|------|-------------|
| E1 | `call.owner == 'auth'`: `handler.next(exception)`. | FR-039 |
| E2 | Any exception other than `unauthorized`: `handler.next(exception)`. | FR-039 |
| E3 | `call.isRetry`: `handler.next(exception)`. Core sends a call again at most once. | FR-039, US4 scenario 8 |
| E4 | The call got no token from this interceptor, or the epoch changed since (sign-out, expiry, or a new sign-in): `handler.next(exception)`. | FR-039 |
| E5 | Refresh token expired: the session ends with reason `expired`, then `handler.next(exception)`. | FR-039 |
| E6 | The session's access token is no longer the one in the call's `Authorization`, because another call renewed it: `handler.retry()`, with no renewal. | FR-039, US4 scenario 8 |
| E7 | Otherwise renew, sharing the renewal of C6. Success: `handler.retry()`, and Core sends the call again through `onRequest`, which sets the new token. Rejected (the session ends with reason `rejected`), unreachable, or discarded: `handler.next(exception)`. | FR-039, US4 scenario 8, SC-008 |
| E8 | No token appears in a decision, a log, an analytics event, a state, or an event. | FR-040 |

## Sign-out

| # | Rule | Requirement |
|---|------|-------------|
| SO1 | The sign-out use case runs one sign-out at a time. Concurrent requests share it, so `Unauthenticated()` is published once and the tokens revoked once. | FR-043, US5 scenario 4 |
| SO2 | Signed out already: returns at once, publishes nothing. | FR-042, US5 scenario 3 |
| SO3 | Order: take the tokens, advance the epoch, delete the stored session, publish `Unauthenticated()`, log `auth_session_ended` with reason `signed_out`, then revoke through the data source. | FR-041, SC-012 |
| SO4 | A revocation that doesn't succeed logs a warning with its exception type only. A delete that fails logs a warning, and the session still ends for this run. | FR-041, US5 scenario 2 |

### The sign-out endpoint (FR-042, FR-044)

```dart
const InterModuleEndpoint(url: '/auth/v1/sign-out'); // no parameters
```

- Answers `InterModuleCommunicationResponse.success(const {})` once SO3 has published, without waiting for the revocation, or at once when nobody is signed in.
- It's the only way another micro app changes the session. No endpoint signs in, reads a token, or changes the session in any other way.

```dart
// From any micro app:
final response = await context.communication.request(
  endpoint: const InterModuleEndpoint(url: '/auth/v1/sign-out'),
);
```

## Telemetry and privacy

- Logs and analytics are those of [research R15](../research.md#r15-privacy-logs-and-analytics). Every warning names its cause by type, never with a value (FR-061).
- When a sign-in's session can't be stored, the auth micro app logs a warning, and records a handled error with the crash reporter (reason `auth session not stored`) whose `StorageException` names only the key and the type (FR-036).
- No password, token, or username appears in any output (FR-058, SC-005).
