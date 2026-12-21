# Data Model: Auth Micro App, Its Core Example, and `core_kit`

The auth micro app keeps one piece of data: the stored session, in its secure store. Everything else is in-memory state with rules: the session it holds, the renewals and sign-outs in flight, and the sign-in form. `core_kit` and the example keep no data. Exact signatures are in [contracts/](contracts/). Each entry names the spec requirements it satisfies, and follows the spec's Key Entities.

## Shared rules

- **Immutability**: the entities `AuthCredentials`, `AuthTokens`, and `AuthSession` are `final class`es that extend `Equatable`, re-exported by Foundations (since `v0.6.0`), list their fields in `props`, and have `copyWith`. `Equatable` is `@immutable`, so every field is final, and equality is by value. Models are plain `final class`es with final fields and no equality. Session events (`domain/events/`) and the auth micro app's exceptions are plain `final class`es with final fields and hand-written `==` and `hashCode`. `AuthMicroApp`, the session keeper, and the use cases hold state on purpose ([research R21](research.md#r21-entities-models-and-mappers-equatable-through-foundations)).
- **Entities and models**: entities are the bridge between the models that data sources return and the presentation layer. Every data-layer model is named `…Model`, lives in `data/models/`, and has `fromJson` and `toJson`. Mappers in `domain/mappers/` (`AuthUserMapper`, `AuthStoredSessionMapper`) turn models into entities, and back, with `toEntity` and `fromEntity`; the repository calls them, so no model reaches the presentation layer.
- **Exceptions**: every error type is named `…Exception`, `implements Exception`, and lives in `lib/src/exceptions/`, one file each. Data sources and use cases return `AuthException` in an `Err`. Only wiring mistakes throw: `AuthDemoDataSourceInProductionException` and `CoreKitAuthConflictException` ([research R14](research.md#r14-exceptions-and-names)).
- **No secrets in text**: every type that holds a password, a token, or personal data overrides `toString` to show only whether it's present, since `Equatable.toString` prints every prop in debug builds, and models keep the same presence-only description. No type puts a password, a token, or the username in a log, an event, a report, a state, or a message (FR-058, FR-061).
- **Time**: every expiry is an absolute UTC instant, computed as `now() + lifetime` when the answer arrives, never read from a token (FR-032, [research R7](research.md#r7-time-expiry-and-the-renewal-margin)).

## Domain

### Credentials (`AuthCredentials`, internal; FR-014, FR-059)

| Field | Type | Rules |
|-------|------|-------|
| `username` | `String` | Trimmed of spaces before and after. Not empty. Any length and script. |
| `password` | `String` | As typed. Not empty. Never trimmed, stored, or logged. |

Created by the sign-in screen at submit time, passed to the sign-in use case, and dropped when the answer arrives.

### Tokens (`AuthTokens`, internal; FR-032, FR-039)

| Field | Type | Rules |
|-------|------|-------|
| `accessToken` | `String` | Not empty. Opaque. |
| `accessTokenExpiresAt` | `DateTime` (UTC) | `now() + accessTokenLifetimeSeconds` at receipt. |
| `refreshToken` | `String` | Not empty. Opaque. |
| `refreshTokenExpiresAt` | `DateTime` (UTC) | `now() + refreshTokenLifetimeSeconds` at receipt. |

Derived rules, with `now()` from [research R7](research.md#r7-time-expiry-and-the-renewal-margin):

- **Usable access token**: `accessTokenExpiresAt` is more than 30 seconds after `now()`.
- **Expired refresh token**: `refreshTokenExpiresAt` is at or before `now()`.
- **After a renewal**: the access token and its expiry are replaced. When the answer brings a refresh token, that token and its full new expiry replace the old ones (rotation with a sliding lifetime). Otherwise the old refresh token and its expiry stay.

### Session (`AuthSession`, internal; FR-032, FR-035)

| Field | Type | Rules |
|-------|------|-------|
| `tokens` | `AuthTokens` | As above. |
| `identity` | `UserIdentity` (Foundations) | `userId` not empty, opaque, stable, and never an email address or a phone number. `displayName` and `email` are optional. `phoneNumber` and `customProperties` stay empty. Never holds a token. |

### Session end reason (`AuthSessionEndReason`, internal; FR-060)

`signedOut`, `expired` (the refresh token's expiry passed), `rejected` (the backend rejected a renewal, or answered it for another user).

### Session keeper (`AuthSessionKeeper`, internal; FR-033, FR-037, FR-039, FR-043)

The one in-memory holder of the session, created in `AuthMicroApp`'s constructor and kept for its whole life. It's split in two ([research R5](research.md#r5-the-session-stream-replay-on-listen-wait-for-the-restore-never-close)): the published state is a `switchable_state` store made with the host's adapter, and the tokens and the epoch stay plain private fields, out of reach of the host's state observers.

| Field | Type | Rules |
|-------|------|-------|
| `sessionState` | `StateStore<SessionState>` | Made with the host's `StateAdapter`, starting at `Unauthenticated()`, by `createSessionState`, which the auth micro app's first `initialize` calls with the adapter it reads from `Injector.I`; a later call keeps the first store. Read before then, it throws a `StateError`. Holds the published state: the identity, never a token. Only the keeper writes it; `replace` skips a state equal to the one held. Never closed. |
| `current` | `AuthSession?` | Private, with the tokens. `null` when signed out. |
| `epoch` | `int` | Starts at 0. Incremented on every sign-in and every end of session. A renewal is valid only under the epoch it started in. |
| `restored` | `Future<void>` | Completes when `initialize` has restored the session. A new, uncompleted future replaces it on `dispose`. |
| `events` | broadcast `Stream<AuthSessionEvent>` | The events the telemetry records. Never closed. |

### Session states published

```text
                    initialize: restore
                           │
          ┌──── valid ─────┴───── none, unreadable, incomplete, unknown, expired ───┐
          ▼                                                                           ▼
   Authenticated(identity) ◀────────── sign-in succeeds ─────────────────────── Unauthenticated()
          │   ▲                                                                       ▲
          │   └── renewal with a changed identity, same user id ──┐                   │
          │                                                       │                   │
          ├── renewal (rotation) ─▶ stays Authenticated ──────────┘                   │
          │                                                                           │
          └── sign-out, refresh token expired (resume or call), renewal rejected ─────┘
```

- The first state a listener receives is the current one, once the restore has completed ([research R5](research.md#r5-the-session-stream-replay-on-listen-wait-for-the-restore-never-close)).
- Signing in again after a sign-out publishes `Authenticated` with the new identity. Core drops any remembered location on that change.

## Data

### Token model (`AuthTokenModel`, public; FR-023)

What a data source gives for a successful sign-in or renewal. Its JSON is an OAuth 2.0 token response, read with `AuthTokenModel.fromJson` and written with `toJson`.

| Field | JSON key | Type | Sign-in | Renewal |
|-------|----------|------|---------|---------|
| `accessToken` | `access_token` | `String`, not empty | required | required |
| `accessTokenLifetimeSeconds` | `expires_in` | `int`, > 0 | required | required |
| `refreshToken` | `refresh_token` | `String?`, not empty | required | optional: absent keeps the current one |
| `refreshTokenLifetimeSeconds` | `refresh_expires_in` | `int?`, > 0 | required with `refreshToken` | required with `refreshToken` |
| `user` | `user` | `AuthUserModel?` | required | optional: absent keeps the stored identity |

`fromJson` throws a `FormatException` naming the field, never the value, when a required field is missing, a token is empty, or a field has the wrong type. A sign-in token model without a refresh token or a user, or a token model with a lifetime of 0 or less, is treated by the repository as `backendError` (an invalid answer); so is a data source that throws.

### User model (`AuthUserModel`, public; FR-023, FR-035)

The user a backend signed in. `AuthUserMapper.toEntity` gives Foundations' `UserIdentity`, and `AuthUserMapper.fromEntity` takes one, dropping its phone number and custom properties.

| Field | JSON key | Type | Rules |
|-------|----------|------|-------|
| `userId` | `user_id` | `String` | Not empty. Opaque, stable, never an email address or a phone number. |
| `displayName` | `display_name` | `String?` | Absent from the JSON when `null`. |
| `email` | `email` | `String?` | Absent from the JSON when `null`. |

### Auth exception (`AuthException`, public; FR-023)

| Field | Type | Rules |
|-------|------|-------|
| `type` | `AuthExceptionType` | `invalidCredentials`, `accountLocked`, `unreachable`, `tokenRejected`, `backendError`. |
| `apiException` | `ApiException?` | The call's own exception, when the outcome came from one. The API call interceptor stops calls with it ([research R8](research.md#r8-the-api-call-interceptor-one-renewal-at-a-time-and-late-renewals-discarded)). |

### Stored session (key `auth.session`; FR-032, FR-034, FR-036)

One JSON value in the auth micro app's secure store, the only key in its `storedKeys`: the internal `AuthStoredSessionModel`, which `AuthStoredSessionMapper` converts to and from `AuthSession`. The format is in [research R6](research.md#r6-the-stored-session-one-key-versioned-json).

| JSON key | JSON type | Rules |
|----------|-----------|-------|
| `version` | number | `1`. Any other value is an unknown format. |
| `access_token`, `refresh_token` | string | Not empty. |
| `access_token_expires_at`, `refresh_token_expires_at` | string | UTC ISO-8601. |
| `user.user_id` | string | Not empty. |
| `user.display_name`, `user.email` | string or absent | |

Lifecycle:

| Event | Stored session |
|-------|----------------|
| Sign-in succeeds | Written, replacing any earlier value. If the write fails, the session lives in memory for this run (FR-036). |
| Renewal succeeds (same epoch) | Rewritten with the new tokens, and the new identity when there is one. |
| Restore finds it unreadable, incomplete, of an unknown format, or with an expired refresh token | Deleted. Starts signed out with a warning naming the cause. |
| Sign-out, expiry, rejection | Deleted before `Unauthenticated()` is published. If the delete fails, a warning is logged, and the session still ends for this run. |
| First start after an install | Emptied by Core (spec 003 FR-059), so the user starts signed out. |

### Demo data source state (`AuthDemoRemoteDataSource`, public; FR-024–FR-030)

| Field | Type | Rules |
|-------|------|-------|
| `delay` | `Duration` | Default 600 ms. Applied before every answer. |
| `accessTokenLifetime` | `Duration` | Default 15 minutes. |
| `refreshTokenLifetime` | `Duration` | Default 30 days. |
| retired and revoked refresh tokens | in-memory `Set<String>` | Lost when the app stops. |
| revoked access tokens | in-memory `Set<String>` | Lost when the app stops. |

The demo accounts, the usernames that reproduce outcomes, and the token format are in [contracts/remote-data-source.md](contracts/remote-data-source.md#the-demo-data-source).

## Presentation

### Sign-in form state (`AuthSignInFormState`, internal; FR-014–FR-017, FR-021)

| Field | Type | Rules |
|-------|------|-------|
| `usernameError` | `AuthSignInFieldError?` | `required` when the trimmed username was empty at the last submit. Cleared when the field changes. |
| `passwordError` | `AuthSignInFieldError?` | `required` when the password was empty at the last submit. Cleared when the field changes. |
| `outcome` | `AuthExceptionType?` | The last attempt's exception type, shown as a message. Cleared at the next submit. |
| `isSubmitting` | `bool` | `true` from a sent sign-in until its answer. The sign-in action is disabled, and a tap sends nothing. |
| `isPasswordVisible` | `bool` | `false` by default. |

Declared as `AppState.grouped` and owned by the sign-in route's `StateScope.group`, so it closes when the screen does. The text itself stays in the screen's controllers, never in this state.

```text
 idle ── submit, a field empty ──▶ idle with field errors
  │
  └── submit, both filled ──▶ submitting ──┬─ success ──▶ idle (Core's guard leaves the screen)
                                           ├─ invalidCredentials, accountLocked ──▶ idle + message, password cleared
                                           └─ unreachable, backendError ──▶ idle + message, both fields kept
```

### API call interceptor outcomes (`AuthApiCallInterceptor`, which implements Foundations' `ApiCallInterceptor`; FR-039, FR-040)

Before the call (`onRequest`); "goes on" is `handler.next(call)`, and "stopped" is `handler.reject(…)`:

| Session condition when a call starts | Outcome for the call | Session |
|--------------------------------------|----------------------|---------|
| The call's owner is `auth` | goes on unchanged | unchanged |
| Signed out | goes on without a token | unchanged |
| Access token usable | `Authorization: Bearer …` set | unchanged |
| Access token not usable, refresh token valid, renewal succeeds in the same epoch | renewed tokens stored, new token set | stays signed in |
| Renewal succeeds after the epoch changed | stopped with `unauthorized`, the answer's tokens revoked | unchanged (already ended) |
| Refresh token expired | stopped with `unauthorized` | ends with reason `expired` |
| Renewal rejected (`tokenRejected`, `invalidCredentials`, `accountLocked`, or another user id) | stopped with `unauthorized` | ends with reason `rejected` |
| Renewal `unreachable` | stopped with its `ApiException`, or `noConnectivity` | stays signed in |
| Renewal `backendError` | stopped with its `ApiException`, or `serverError` | stays signed in |

Concurrent calls that need a renewal share one in-flight renewal (SC-008).

When a sent call fails (`onError`); "passed on" is `handler.next(exception)`:

| Condition when the call failed | Outcome for the call | Session |
|--------------------------------|----------------------|---------|
| The owner is `auth`, the exception isn't `unauthorized`, or the call is already a retry | passed on | unchanged |
| The call got no token from the interceptor, or the epoch changed since | passed on | unchanged |
| `unauthorized`, refresh token expired | passed on | ends with reason `expired` |
| `unauthorized`, another call already renewed the access token | `handler.retry()`, no renewal | unchanged |
| `unauthorized`, renewal succeeds | `handler.retry()`; the retry carries the new token | stays signed in |
| `unauthorized`, renewal rejected | passed on | ends with reason `rejected` |
| `unauthorized`, renewal `unreachable`, `backendError`, or discarded | passed on | unchanged |

A retry that fails goes to the caller: Core sends a call again at most once.

### Sign-out endpoint (`/auth/v1/sign-out`; FR-042)

| Field | Value |
|-------|-------|
| Type | data endpoint (`DataEndpointProvider`) |
| Parameters | none |
| Answer | `200` with an empty map, once the session has ended on the device, or at once when nobody is signed in |
| Errors | none: sign-out always ends the session on the device |

### Analytics events (FR-060)

| Name | Properties | When |
|------|------------|------|
| `auth_sign_in_succeeded` | none | a sign-in published `Authenticated` |
| `auth_sign_in_failed` | `exception_type` | a sign-in answered with an `AuthException` |
| `auth_session_ended` | `reason`: `signed_out`, `expired`, `rejected` | the session ended |

## `core_kit`

### Auth conflict (`CoreKitAuthConflictException`, public; FR-055)

| Field | Type | Rules |
|-------|------|-------|
| `conflicts` | `Set<CoreKitAuthConflictType>` | Not empty: `sessionChanges` (a stream is already set), `signInPath` (a path is already set), `authMicroApp` (a micro app with id `auth` is listed). |

### Configuration after `.withAuth()` (FR-054)

| Field | Before | After |
|-------|--------|-------|
| `microApps` | `[a, b]` | `[auth, a, b]` |
| `sessionChanges` | `null` | `auth.sessionChanges` |
| `signInPath` | `null` | `/auth/sign-in` |
| `appWrappers` | `[w1, w2]` | `[CoreKitAuthLifecycleWatcher.wrapperFor(auth), w1, w2]` (outermost first) |
| `apiInterceptors` | `[i1, i2]` | `[i1, i2, auth.apiCallInterceptor]` (runs last, as it is) |
| every other field | as given | unchanged |

## Lifecycle of an `AuthMicroApp`

```text
 constructed (keeper not restored; stream, expiry check, and interceptor ready)
      │  initialize()
      ▼
 registers its data source in Injector.I under auth (for now the demo)
      │
      ▼
 production with the demo? ── yes ──▶ throws AuthDemoDataSourceInProductionException (startup stops)
      │ no
      ▼
 restoring ──▶ ready (restore completed; first state to the listener)
      │  dispose()
      ▼
 disposed (timers cancelled; keeper not restored; stream still open)
      │  initialize() again (Core's retry)
      ▼
 restoring ──▶ ready (the new listener gets the current state)
```
