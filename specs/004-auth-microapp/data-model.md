# Data Model: Auth Micro App, Its Core Example, and `core_kit`

The auth micro app keeps one piece of data: the stored session, in its secure store. Everything else is in-memory state with rules: the session it holds, the renewals and sign-outs in flight, and the sign-in form. `core_kit` and the example keep no data. Exact signatures are in [contracts/](contracts/). Each entry names the spec requirements it satisfies, and follows the spec's Key Entities.

## Shared rules

- **Immutability**: entities and value types are `@immutable` `final class`es with value equality where tests compare them. `AuthMicroApp`, the session keeper, and the use cases hold state on purpose.
- **Exceptions**: every error type is named `…Exception`, `implements Exception`, and lives in `lib/src/exceptions/`, one file each. Data sources and use cases return `AuthException` in an `Err`. Only wiring mistakes throw: `AuthDemoDataSourceInProductionException` and `CoreKitAuthConflictException` ([research R14](research.md#r14-exceptions-and-names)).
- **No secrets in text**: every type that holds a password or a token overrides `toString` to show only whether it's present. No type puts a password, a token, or the username in a log, an event, a report, a state, or a message (FR-058, FR-061).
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

The one in-memory holder of the session, created in `AuthMicroApp`'s constructor and kept for its whole life.

| Field | Type | Rules |
|-------|------|-------|
| `current` | `AuthSession?` | `null` when signed out. |
| `epoch` | `int` | Starts at 0. Incremented on every sign-in and every end of session. A renewal is valid only under the epoch it started in. |
| `restored` | `Future<void>` | Completes when `initialize` has restored the session. A new, uncompleted future replaces it on `dispose`. |
| `changes` | broadcast `Stream<SessionState>` | Internal. One state per change that the publisher forwards. Never closed. |
| `lastPublished` | `SessionState?` | A state equal to it is not published again. |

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

### Token grant (`AuthTokenGrant`, public; FR-023)

What a data source gives for a successful sign-in or renewal, in the shape of an OAuth 2.0 token response.

| Field | Type | Sign-in | Renewal |
|-------|------|---------|---------|
| `accessToken` | `String` | required | required |
| `accessTokenLifetimeSeconds` | `int`, > 0 | required | required |
| `refreshToken` | `String?` | required | optional: absent keeps the current one |
| `refreshTokenLifetimeSeconds` | `int?`, > 0 | required with `refreshToken` | required with `refreshToken` |
| `identity` | `UserIdentity?` | required | optional: absent keeps the stored identity |

A sign-in grant without a refresh token or an identity, or a grant with a lifetime of 0 or less, is treated by the repository as `backendError` (an invalid answer).

### Auth exception (`AuthException`, public; FR-023)

| Field | Type | Rules |
|-------|------|-------|
| `type` | `AuthExceptionType` | `invalidCredentials`, `accountLocked`, `unreachable`, `tokenRejected`, `backendError`. |
| `apiException` | `ApiException?` | The call's own exception, when the outcome came from one. The API call interceptor stops calls with it ([research R8](research.md#r8-the-api-call-interceptor-one-renewal-at-a-time-and-late-renewals-discarded)). |

### Stored session (key `auth.session`; FR-032, FR-034, FR-036)

One JSON value in the auth micro app's secure store, the only key in its `storedKeys`. The format is in [research R6](research.md#r6-the-stored-session-one-key-versioned-json).

| Field | JSON type | Rules |
|-------|-----------|-------|
| `version` | number | `1`. Any other value is an unknown format. |
| `accessToken`, `refreshToken` | string | Not empty. |
| `accessTokenExpiresAt`, `refreshTokenExpiresAt` | string | UTC ISO-8601. |
| `identity.userId` | string | Not empty. |
| `identity.displayName`, `identity.email` | string or absent | |

Lifecycle:

| Event | Stored session |
|-------|----------------|
| Sign-in succeeds | Written, replacing any earlier value. If the write fails, the session lives in memory for this run (FR-036). |
| Renewal succeeds (same epoch) | Rewritten with the new tokens, and the new identity when there is one. |
| Restore finds it unreadable, incomplete, of an unknown format, or with an expired refresh token | Deleted. Starts signed out with a warning naming the cause. |
| Sign-out, expiry, rejection | Deleted before `Unauthenticated()` is published. If the delete fails, a warning is logged, and the session still ends for this run. |
| First start after an install | Emptied by Core (spec 003 FR-059), so the user starts signed out. |

### Demo data source state (`AuthDemoBackendDataSource`, public; FR-024–FR-030)

| Field | Type | Rules |
|-------|------|-------|
| `delay` | `Duration` | Default 600 ms. Applied before every answer. |
| `accessTokenLifetime` | `Duration` | Default 15 minutes. |
| `refreshTokenLifetime` | `Duration` | Default 30 days. |
| retired and revoked refresh tokens | in-memory `Set<String>` | Lost when the app stops. |
| revoked access tokens | in-memory `Set<String>` | Lost when the app stops. |

The demo accounts, the usernames that reproduce outcomes, and the token format are in [contracts/backend-data-source.md](contracts/backend-data-source.md#the-demo-data-source).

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

### API call interceptor outcomes (`AuthApiCallInterceptor`; FR-039, FR-040)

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
| `apiInterceptors` | `[i1, i2]` | `[i1, i2, CoreKitAuthInterceptor]` (runs last) |
| every other field | as given | unchanged |

## Lifecycle of an `AuthMicroApp`

```text
 constructed (keeper not restored; stream, expiry check, and interceptor ready)
      │  initialize()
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
