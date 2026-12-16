# Contract: The Remote Data Source, and Its Demo Implementation

This contract covers FR-009, FR-023–FR-031, FR-035, and SC-007. The data source is how the auth micro app signs in, renews, and revokes. This feature ships one implementation, the demo, and a later feature adds a real backend by implementing the same contract. The decisions behind it are in [research R11](../research.md#r11-the-demo-data-source) and [R14](../research.md#r14-exceptions-and-names).

## `AuthRemoteDataSource`

```dart
/// Contract through which the auth micro app signs the user in, renews the
/// tokens, and revokes them.
///
/// Use this to connect the auth micro app to a backend: implement it, and
/// pass it to [AuthMicroApp].
///
/// This is **not** the API client: a real implementation sends its calls
/// through the auth micro app's [ApiClient].
abstract interface class AuthRemoteDataSource {
  /// Signs a user in with a username and a password.
  Future<Result<AuthTokenModel, AuthException>> signIn({
    required String username,
    required String password,
  });

  /// Renews the tokens with a refresh token.
  Future<Result<AuthTokenModel, AuthException>> renew({
    required String refreshToken,
  });

  /// Revokes an access token and a refresh token.
  Future<Result<void, AuthException>> revoke({
    required String accessToken,
    required String refreshToken,
  });
}
```

| # | Rule | Requirement |
|---|------|-------------|
| D1 | Every method answers with a `Result` and never throws. An implementation that throws is treated as `backendError` by the repository. | FR-023 |
| D2 | `signIn` succeeds with a token model that has both tokens, both lifetimes, and a user. | FR-023 |
| D3 | `renew` succeeds with a token model that has an access token and its lifetime. The refresh token, its lifetime, and the user are optional; absent ones keep the stored values. | FR-023, clarification 2026-12-14 |
| D4 | `signIn` answers `invalidCredentials` for an unknown combination, `accountLocked` for a locked or disabled account, `unreachable` when the backend can't be reached, and `backendError` for anything else. | FR-023, FR-016 |
| D5 | `renew` answers `tokenRejected` for an expired, revoked, retired, or unknown refresh token, and `unreachable` or `backendError` as above. | FR-023, FR-029 |
| D6 | `revoke` is best effort: its outcome is only logged. | FR-041 |
| D7 | Lifetimes are whole seconds, as OAuth 2.0's `expires_in` gives them. The auth micro app computes each expiry on receipt. | FR-032 |
| D8 | The user id is opaque and stable, never an email address or a phone number. | FR-035 |

### A real backend, later

A real implementation sends its calls through the auth micro app's API client, which it reads as `Injector.I.get<ApiClient>(instanceName: AuthMicroApp.microAppId)!` when called, so the contract needs no context. Core's API client reaches only paths under the environment's base address, so its sign-in, renewal, and revocation endpoints are on that backend. Its own calls pass the API call interceptor unchanged (rule C1 in [auth-micro-app.md](auth-micro-app.md#the-api-call-interceptor)). On success it returns `Ok(AuthTokenModel.fromJson(body))`; a body that doesn't parse throws a `FormatException`, which the repository turns into `backendError`. A typical mapping of the other outcomes: `noConnectivity` and `timeout` become `unreachable`; an OAuth `invalid_grant` becomes `invalidCredentials` on sign-in and `tokenRejected` on renewal; a lockout answer becomes `accountLocked`; anything else becomes `backendError`, with the `ApiException` kept.

## `AuthTokenModel`

```dart
/// Model that a data source returns for a successful sign-in or renewal.
final class AuthTokenModel extends Equatable {
  const AuthTokenModel({
    required this.accessToken,
    required this.accessTokenLifetimeSeconds,
    this.refreshToken,
    this.refreshTokenLifetimeSeconds,
    this.user,
  });

  /// Reads an OAuth 2.0 token response: access_token, expires_in, and
  /// optionally refresh_token, refresh_expires_in, and user. Throws a
  /// FormatException that names the field, never its value.
  factory AuthTokenModel.fromJson(Map<String, Object?> json);

  final String accessToken;
  final int accessTokenLifetimeSeconds;
  final String? refreshToken;
  final int? refreshTokenLifetimeSeconds;
  final AuthUserModel? user;

  /// Writes the same keys, leaving out absent values.
  Map<String, Object?> toJson();

  @override
  List<Object?> get props => [accessToken, accessTokenLifetimeSeconds,
      refreshToken, refreshTokenLifetimeSeconds, user];

  @override
  String toString() => 'AuthTokenModel(access: present, '
      'refresh: ${refreshToken == null ? 'absent' : 'present'}, '
      'user: ${user == null ? 'absent' : 'present'})';
}
```

Its field rules and JSON keys are in [data-model.md](../data-model.md#token-model-authtokenmodel-public-fr-023).

## `AuthUserModel`

```dart
/// Model of the user a backend signed in, as a data source reads it.
final class AuthUserModel extends Equatable {
  const AuthUserModel({required this.userId, this.displayName, this.email});

  /// Reads user_id, and optionally display_name and email.
  factory AuthUserModel.fromJson(Map<String, Object?> json);

  /// Keeps only the id, the display name, and the email.
  factory AuthUserModel.fromEntity(UserIdentity identity);

  final String userId;
  final String? displayName;
  final String? email;

  Map<String, Object?> toJson();

  /// The entity the rest of the app sees.
  UserIdentity toEntity();
}
```

Its `toString` says only which values are present. Its field rules are in [data-model.md](../data-model.md#user-model-authusermodel-public-fr-023-fr-035).

## `AuthException`

```dart
/// Type of outcome when signing in, renewing, or revoking doesn't succeed.
enum AuthExceptionType { invalidCredentials, accountLocked, unreachable, tokenRejected, backendError }

/// Exception returned when the backend doesn't sign the user in, renew the
/// tokens, or revoke them.
final class AuthException extends Equatable implements Exception {
  const AuthException({required this.type, this.apiException});
  final AuthExceptionType type;
  final ApiException? apiException;

  @override
  List<Object?> get props => [type, apiException];
}
```

`toString` names the type, and the `ApiException`'s type when there is one, and nothing else.

## The demo data source

```dart
/// Data source that answers like a backend, with demo accounts and no
/// network calls.
///
/// Built-in: the auth micro app refuses to start with it in the production
/// environment.
final class AuthDemoRemoteDataSource implements AuthRemoteDataSource {
  AuthDemoRemoteDataSource({
    Duration delay = const Duration(milliseconds: 600),
    Duration accessTokenLifetime = const Duration(minutes: 15),
    Duration refreshTokenLifetime = const Duration(days: 30),
    DateTime Function() now = DateTime.now,
  });
}
```

### Accounts (FR-025)

| Username | Password | User id | Display name | Email |
|----------|----------|---------|--------------|-------|
| `ada` | `demo-pass-1` | `u-1f6c0a2e` | Ada Demo | `ada@example.com` |
| `grace` | `demo-pass-2` | `u-8b41d7c3` | Grace Demo | `grace@example.com` |

### Usernames that reproduce outcomes (FR-026)

Any non-empty password works with these.

| Username | `signIn` answers |
|----------|------------------|
| `demo.locked` | `AuthException(type: accountLocked)` |
| `demo.offline` | `AuthException(type: unreachable, apiException: ApiException(type: noConnectivity))` |
| `demo.error` | `AuthException(type: backendError, apiException: ApiException(type: serverError, statusCode: 503))` |
| anything else not in the accounts table | `AuthException(type: invalidCredentials)` |

Usernames are compared exactly, after the screen has trimmed the spaces around them. Passwords are compared exactly.

### Behavior

| # | Rule | Requirement |
|---|------|-------------|
| DM1 | No network call. Every answer comes after `delay`. | FR-024, FR-027 |
| DM2 | Tokens: `demo-at-<22 random base64url characters>` and `demo-rt-<22 random base64url characters>-<expiry in milliseconds since the epoch, base 36>`, from `Random.secure()`. No user id, name, or email in them. | FR-030 |
| DM3 | `signIn` for an account: both tokens, lifetimes from the settings in whole seconds, and the account's user as an `AuthUserModel`. | FR-025 |
| DM4 | `renew`: a `demo-rt-` token whose embedded expiry is after `now()`, and that wasn't retired or revoked in this run, gets a new access token and a new refresh token with a full lifetime. The old refresh token is retired. No user is returned. It works after a restart. | FR-029, clarification 2026-12-14 |
| DM5 | `renew` with an expired, malformed, retired, or revoked token: `tokenRejected`. | FR-029 |
| DM6 | `revoke`: both tokens go into the in-memory revoked sets, `Ok`. | FR-029 |
| DM7 | The retired and revoked sets last only while the app runs. | spec Assumptions |
| DM8 | In the production environment, the auth micro app refuses it ([auth-micro-app.md](auth-micro-app.md#initialize-and-dispose) L2). | FR-031 |

### Settings in use

| Where | `delay` | `accessTokenLifetime` | `refreshTokenLifetime` |
|-------|---------|-----------------------|------------------------|
| defaults | 600 ms | 15 minutes | 30 days |
| the example | 800 ms | 60 seconds | 5 minutes |
| tests | zero | per test | per test |

With the example's values, a call made after 30 seconds renews (the 30-second margin), and a session with no renewal for 5 minutes ends (FR-028).

## The test-only data source

`test/support/scripted_remote_data_source.dart` implements the same contract with answers, delays, and revocation outcomes scripted per test. The domain and presentation suites run against it as well as the demo, and pass unchanged (SC-007, US7 scenario 2).
