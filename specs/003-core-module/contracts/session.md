# Contract: Session Input and Core's Session Context

This contract covers FR-044, FR-045, FR-054–FR-058, FR-078, FR-082–FR-084, and SC-006, SC-018, SC-020–SC-023, and SC-025. Core knows nothing about authentication: the host connects a stream of session states, and Core builds from it the one session context that every micro app reads. The decision behind it is in [research R28](../research.md#r28-session-input-and-core_kit).

## Foundations 0.5.0: no session types

Foundations 0.5.0 adds no session types. `SessionContext`, `SessionState` (`Authenticated(identity)`, `Unauthenticated()`), and `UserIdentity` are unchanged: read-only, identity only, never holding a token (SC-020). The release changes only:

- the documentation of `SessionContext`: Core implements it from the stream of session states that the host connects, and the auth micro app owns sign-in, sign-out, and the tokens;
- the README's "The session" section, with the rules below for the auth micro app's team;
- the CHANGELOG.

### What the auth micro app does

Documentation rules for the auth micro app's team, in the Foundations README (the auth micro app is built in a later feature):

- Sign the user in and out, and keep the tokens in your own secure store, under your declared `storedKeys`. Refresh them, and revoke them on sign-out, as your backend requires. Check their expiry when you initialize, through a lifecycle widget that the host puts in `appWrappers` on every return to the foreground, and through an API interceptor in `apiInterceptors` before each call. `core_kit` adds both for the host.
- Publish the session as a single-subscription `Stream<SessionState>`. Its first event is the session you restored in `initialize`, signed out included. Then publish one state for every sign-in, sign-out, expiry, and user switch.
- End the session yourself, by publishing `Unauthenticated()`, when the user signs out, a refresh is rejected, or the refresh token expires. Core never ends a session.
- Never put a token in a `SessionState`. Use an opaque, stable `UserIdentity.userId`, never an email or a phone number: Core uses it as the crash reporter's pseudonymous id.
- Attach the access token to each call from your API interceptor. Core sends that header and masks it, and never stores it.
- Declare your sign-in route with `requiresAuthentication: false`, and give its path to the host.
- Be listed first in the host's `microApps`, so your first state is usually ready before the first screen. `core_kit` does that for the host.

## Wiring

```text
 auth micro app ── Stream<SessionState> ──▶ host (or core_kit) ── sessionChanges, signInPath ──▶ Core
                                                                                                  │
                         every micro app's MicroAppContext.session ◀── one CoreSessionContext ◀───┘
```

The host passes the stream and the sign-in path in `CoreConfiguration` ([bootstrap.md](bootstrap.md#coreconfiguration)). Nothing else sits between them.

### Through `core_kit` (a later feature)

`core_kit` is a package in its own repository (illustrative URL `https://github.com/EugenioTesio/modular-flutter-app-core-kit.git`), built with the auth micro app. It depends on `core` and `auth_microapp` by git tag, re-exports Core, and adds one configuration extension. Its likely shape, for illustration only:

```dart
extension CoreKitAuth on CoreConfiguration {
  CoreConfiguration withAuth() {
    final auth = AuthMicroApp(/* its settings */);
    return copyWith(
      microApps: [auth, ...microApps],
      sessionChanges: auth.sessionChanges,
      signInPath: auth.signInPath,
      appWrappers: [auth.lifecycleWrapper, ...appWrappers],
      apiInterceptors: [...apiInterceptors, auth.apiInterceptor],
    );
  }
}
```

The host still calls `CoreBootstrap.run` itself. The App Shell, and every micro app example that needs sign-in, depend on `core_kit`; examples without sign-in depend on `core`.

### Without the auth micro app

An example, or a test, connects its own stream. A `StreamController<SessionState>` is a test input, not a mocked backend (FR-079):

```dart
final sessions = StreamController<SessionState>();

await CoreBootstrap.run(
  runApp,
  configuration: CoreConfiguration(
    hostType: CoreHostType.example,
    microApps: [TransfersMicroApp()],
    sessionChanges: sessions.stream,
    signInPath: '/sign-in',
    // environment, stateAdapter, initialLocation, …
  ),
);

sessions.add(const Authenticated(UserIdentity(userId: 'demo-user')));
```

A host that leaves `sessionChanges` out stays signed out.

## Core's session context

`CoreSessionContext` is internal, in `core/lib/src/implementations/session/core_session_context.dart`. It implements `SessionContext`.

### Rules

| # | Rule | Requirement |
|---|------|-------------|
| S1 | In startup step 6, before any micro app initializes, Core creates one session context and subscribes it to `sessionChanges` when the host gives one. `current` starts as `Unauthenticated()`. Core keeps the host's `microApps` order: it moves no micro app. | FR-054, FR-082 |
| S2 | Every micro app's `MicroAppContext.session` is that same instance. No micro app gets a token. | FR-054, FR-058 |
| S3 | Before passing the first screen to the runner, Core waits for the stream's first state, for up to 5 seconds. After that, startup continues signed out, Core prints a `session` warning, and the first state still applies when it arrives. Without a stream, there is no wait. | FR-054, SC-021 |
| S4 | A state equal to `current` (`==`) is skipped. Every other state replaces `current` and goes out on `changes`, a broadcast stream that doesn't replay earlier states to new listeners. | FR-054, FR-055, SC-023 |
| S5 | A stream error never reaches a micro app: Core keeps `current` and prints a `session` warning. When the stream ends, Core keeps `current` and prints a `session` warning; `changes` stays open. | FR-054, SC-022 |
| S6 | Teardown cancels the subscription and closes `changes`. A Core started again subscribes to the stream its new configuration gives. | FR-019, FR-054 |
| S7 | On the first state, and on each state S4 lets through, Core sets the crash reporter's user identifier to `identity.userId`, or clears it when signed out, prints one `session` record with only the user id, and runs the route guard again. | FR-027, FR-044, FR-045, FR-057 |
| S8 | On a sign-out or a switch to another user, Core drops any location the guard remembered for sign-in ([routing.md](routing.md#sign-in-guard-fr-044-fr-045-fr-084) G1). | FR-056 |
| S9 | Core never ends a session itself. A signed-out state comes only from the stream. | FR-078 |
| S10 | Core stores, attaches, and refreshes no token. The auth micro app's API interceptor attaches the access token; Core sends that header, masks it, and gives it to no micro app. A call with no interceptor carries no token, and a 401 returns `unauthorized` with no refresh ([api-client.md](api-client.md)). | FR-050, FR-058, FR-090 |
| S11 | Tokens never appear in console lines, logs, analytics, crash reports, traces, or session states. | FR-029, FR-058, SC-006 |
| S12 | When the session ends on a guarded route, the user goes to `signInPath`, and after the next sign-in lands on `initialLocation`, whoever signs in. | FR-045, SC-025 |

### Startup checks (FR-084)

After the registries close (startup step 9), startup stops with a `CoreStartupException` when:

| Problem type | When |
|--------------|------|
| `signInRouteNotDeclared` | `signInPath` is given, and no route is declared at it. |
| `signInRouteRequiresSignIn` | The route at `signInPath` needs sign-in, by its own flag or an ancestor's. |
| `signInPathMissing` | A route needs sign-in, and `signInPath` is `null`. |

### Reading the session in `initialize`

A micro app reads its session as `Injector.I.get<SessionContext>(instanceName: id)`, or as its context's `session`: the same instance ([dependency-injection.md](dependency-injection.md)). One that reads `session.current` in its `initialize` may see `Unauthenticated()`, because the first state may not have arrived yet. The first screen always opens after the first state, or after the 5-second wait. A micro app that depends on the session follows `changes`.
