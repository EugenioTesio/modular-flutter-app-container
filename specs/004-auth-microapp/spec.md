# Feature Specification: Auth Micro App, Its Core Example, and `core_kit`

**Feature Branch**: `004-auth-microapp`

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Create auth_microapp repo, attaching it to the container. It should depend only on foundation repo and the example project folder it should add the core to bootstrapping all the capabilities."

## Clarifications

### Session 2026-12-11

- Q: Besides the repository, the submodule, and an example that starts Core, what does this feature deliver? → A: Working sign-in: the auth micro app as spec 003 designed it, with a sign-in screen, the tokens in its own secure store, a session that survives restarts, expiry checks on every return to the foreground and before each call, the access token added to each call, and sign-out with revocation. The example wires Core itself. *(Changed on 2026-12-14: `core_kit` is part of this feature; see Session 2026-12-14.)*
- Q: How do users sign in? → A: "A username and password screen in the auth micro app. It should have an demo datasource implementations (it should use clean architecture). A real implementation won't be cover". The auth micro app follows clean architecture, and its remote data source has only a demo implementation in this feature. A real backend implementation comes later (FR-007, FR-023, FR-024).
- Q: Which real backend does the example sign in against? → A: None. The demo data source answers in its place (FR-024, FR-050).

### Session 2026-12-14

- Q: What happens once the auth micro app is built? → A: "ones the auth microapp is built, it should add it to the core_kit with the interceptors so it can be integrated seamless on the rest of the microapps". This feature also builds `core_kit`, after the auth micro app's first release. It re-exports Core and adds `.withAuth()`, which wires the auth micro app, its session stream, its sign-in path, a lifecycle widget that runs its expiry check, and its API call interceptor into a host's configuration in one call (FR-051–FR-057).
- Q: When the auth micro app renews the access token, what happens to the refresh token? → A: It rotates, with a sliding lifetime. Each renewal returns a new refresh token with a full lifetime and retires the old one, so a session ends only after a full refresh lifetime with no renewal. A renewal answer without a refresh token keeps the current one and its expiry (FR-023, FR-028, FR-029, FR-032).
- Q: The user signs out while a token renewal is still waiting for the backend. What happens when that renewal answers? → A: It's discarded. A renewal belongs to the session that started it. Once that session has ended, by sign-out, expiry, or another user's sign-in, the answer is thrown away and nothing is stored. The calls waiting on it stop with `unauthorized`, and the user stays signed out (FR-039).
- Q: Should the session also end after the app has sat in the background for a while, even when its tokens are still valid? → A: No. The session ends only when its refresh token expires, which the backend controls through its lifetimes. A time limit in the background can come in a later feature (FR-038).
- Q: Should a locked or disabled account get its own outcome on the sign-in screen? → A: Yes, now. The data source contract has a locked-account exception type, the demo reproduces it with a documented username, and the screen shows its own message telling the user to contact support. The lockout rules themselves stay with the backend (FR-016, FR-023, FR-026).
- Q: Where does the widget that checks the session on every return to the foreground live? → A: In `core_kit` (plan review). The App Shell uses it as a top-level widget, so it belongs with the host wiring. The auth micro app gives hosts only its expiry check, and `core_kit`'s lifecycle widget runs it; `.withAuth()` puts that widget outermost among the app wrappers. In the same review, the check that runs before each call was named the API call interceptor (FR-012, FR-038, FR-039, FR-047, FR-054).

### Session 2026-12-15

- Q: Should the auth micro app's tests copy fakes of Foundations' capabilities, or use Core? → A: "is this truly needed, core should be used instead", and "what about if we use the core as dev_dep" (tasks review). Core is a development dependency of `auth_microapp` (`v0.1.0` then; `v0.2.0` since 2026-12-16). Tests that need a host start the real Core as an example host, with Core's own telemetry recording every output and in-memory stores registered through `CoreConfiguration.overrides`. The runtime rule is unchanged: only Flutter and Foundations at runtime, and no Core import under `lib/` (FR-005, FR-064, SC-006).
- Q: Where does `core_kit` live? → A: "core_kit is an internal core package project", then "inside core package, add a packages folder and a core_kit subfolder" (implementation of the setup phase). `core_kit` is a package at `packages/core_kit/` in Core's repository, not a repository or submodule of its own. It depends on the Core beside it by path, and is released with tags `core_kit-vX.Y.Z` in Core's repository. Core's own package stays as released, apart from the Foundations pin moved on 2026-12-16 (FR-051, FR-052, FR-053, FR-066, SC-011).

### Session 2026-12-16

- Q: Should `core_kit` be released with its own `core_kit-vX.Y.Z` tags in Core's repository, or as a new Core version, such as `v0.2.0`? → A: "Keep core_kit tags". `core_kit` has its own tags, starting at `core_kit-v0.1.0`, and Core's `vX.Y.Z` tags keep meaning Core's package (FR-051, FR-066).
- Q: How do entities and models relate in the auth micro app's clean architecture? → A: "entities are the bridge between data models (coming from datasources) and the presentation layer. Model should have fromJson y toJson. Entities, extending from equatable o freezed to ensure immutability." (Phase 2 review.) Every data-layer model ends in `Model`, lives in `data/models/`, and has `fromJson` and `toJson`. The repository turns models into entities, and only entities reach the domain and presentation layers. Entities, and the other value types, extend Equatable (chosen over freezed: no code generation). Earlier in the same review, the backend contract was renamed `AuthRemoteDataSource` and its answer `AuthTokenModel` (FR-007, FR-023).
- Q: The auth micro app may depend only on Flutter and Foundations at runtime. How does Equatable reach it? → A: "Re-export from Foundations". Foundations `v0.6.0` pins `equatable` exactly and re-exports it unchanged, as it does `switchable_state`, so every micro app resolves one version and keeps two runtime dependencies. Core `v0.2.0` moves its Foundations pin to `v0.6.0` and changes nothing else; the auth micro app moves to both (FR-005, FR-045, FR-066, SC-011).
- Q: Where do the conversions between models and entities live, and which types extend Equatable? → A: "the fromEntity and toEntity should be in a mapper folder on the domain layer in other to improve separation of concerns", and "Models don't extends from equatable, only entities and all entities should have a copyWith". Mappers live in `lib/src/domain/mappers/`, the one domain folder that may import `data/models/`. Only entities extend Equatable, and each has `copyWith`. Models, session events, and exceptions are plain classes; events and exceptions keep value equality with hand-written `==` and `hashCode`, and the events move to `domain/events/`.
- Q: Shouldn't the session the keeper holds be part of the state management? → A: "isn't like a app state. A state that is created at the app launch and held as long as the app is used or at least until the session expires?", then "Split the keeper" (Phase 2 review). The published session state, which holds the identity and no token, lives in a `switchable_state` store made with the host's state adapter and owned by the auth micro app for its whole life. The tokens and the renewal epoch stay plain private fields of the keeper, out of reach of the host's state observers. `AuthMicroApp` took the host's state adapter, which `core_kit`'s `.withAuth()` passed from the configuration, until 2026-12-21, when it began reading it from `Injector.I` (FR-033, FR-035, FR-047, FR-054).
- Q: Who provides the auth micro app's remote data source? → A: "The host shouldn't have to provide this datasource as it is auth's microapp ownership. For the time being it will use the mocked data source. Also use Injector to inject the impl." (Phase 3 review.) `AuthMicroApp` takes no data source. When it initializes, it registers its own, for now the demo data source with 60-second access tokens and 5-minute refresh tokens, in `Injector.I` under `auth`, and resolves it from there. `.withAuth()` takes no data source either. Until a real data source exists, every production start stops (FR-009, FR-031, FR-054, US6 scenario 5).
- Q: How does the auth micro app get its data source out of `Injector.I`? → A: "use final authRemoteDataSource Injector.I.get<AuthRemoteDataSource>. Get rid of _AuthInjectedRemoteDataSource" (Phase 3 review). `initialize` hands the repository the one instance it got from `Injector.I`; there is no delegate that resolves it at every call. Then: "Injector.I.registerLazySingleton<AuthRemoteDataSource> returns the instance, so this line isn't needed". `registerLazySingleton` returns `void`, so `initialize` registers with `registerSingleton`, which returns the instance, or the one already registered, and drops the separate `get`. A test that needs another data source registers it under `auth` before the auth micro app initializes, from a test-only micro app listed first, and the auth micro app's own registration then does nothing (FR-009).

### Session 2026-12-17

- Q: Where does the API call interceptor's contract live? → A: "The ApiCallInterceptor should be in the Foundations package with onRequest and onError methods (check Dio interceptors). In this package should only live the impl and the core_kit should and the auth_microapp example project should be the ones that attach the interceptors" (Phase 6 review). Foundations `v0.7.0` adds `ApiCallInterceptor`. Core `v0.3.0` runs it and drops its own `CoreApiInterceptor` and `CoreApiCall`. The auth micro app keeps only an internal implementation, which it gives hosts as `AuthMicroApp.apiCallInterceptor`. The example and `.withAuth()` list that object as it is, with no adapter (FR-005, FR-039, FR-047, FR-054, FR-066, SC-011).
- Q: How does an interceptor say what happens to a call? → A: "Dio-style handlers". Each method gets a handler and calls exactly one of its methods: in `onRequest`, `next`, `resolve`, or `reject`; in `onError`, the same three or `retry`. Core implements both handlers.
- Q: What does the auth micro app's `onError` do when a call comes back `unauthorized`? → A: "Renew and retry once". If the call carried the current access token, it renews it, sharing the one renewal in flight, and asks Core to send the call once more. If another call already renewed the token, it asks for the retry without renewing. A refused renewal ends the session, and the caller gets the `401` (FR-039, US4 scenario 8).
- Q: Must an interceptor write both methods? → A: "Interface, write both". `ApiCallInterceptor` is an interface. An interceptor with nothing to do on failure passes the exception on in one line, and Foundations holds no implementation code.

### Session 2026-12-21

- Q: Can the session keeper get the state adapter from `Injector.I`, instead of the host passing it to `AuthMicroApp`? → A: "can AuthSessionKeeper get the state adapter from the Injector?", then "Make the change" (Phase 9). Core `v0.4.0` registers `CoreConfiguration.stateAdapter` in `Injector.I`, unnamed, as one of its own services, which no micro app can override or unregister. `AuthMicroApp()` takes no state adapter: its `initialize` reads the adapter from `Injector.I`, and the keeper makes the session state store with it the first time. A host gives the adapter to Core only, and `.withAuth()` creates the auth micro app with no arguments (FR-005, FR-033, FR-045, FR-054, FR-066, SC-011).

## User Scenarios & Testing *(mandatory)*

The auth micro app is the first micro app built on Foundations and Core. It owns everything about authentication: the sign-in screen, the calls that sign the user in, renew the session, and sign out, the tokens, and their storage. It publishes only the session state, identity only, and Core delivers that state to every micro app. Spec 003 designed this split, and Core already has the hooks it needs.

- **App users** sign in and out in any host that includes the auth micro app.
- **Micro app teams** run their micro app's example, and add sign-in to it through `core_kit` with one call.
- **The auth micro app team** builds the auth micro app and its example, and later replaces the demo data source with a real backend implementation.
- **The App Shell team** adds sign-in to the App Shell through `core_kit`, in its own feature.

The auth micro app depends on Foundations alone. Its example adds Core and starts it with every capability, the way any micro app's example will. `core_kit` packages that wiring, so every other host gets sign-in without repeating it.

### User Story 1 - Run the auth micro app in its own example on the full Core (Priority: P1)

A developer clones the container, fetches the auth micro app's submodule, and runs its example. The example depends on the auth micro app and on Core, and starts through Core's single bootstrap as an example host. The auth micro app gets every capability Core provides: app information, the API client, analytics, crash reporting, logging, feature flags, general and secure storage, navigation, the session, device permissions, and inter-module communication. The cross-cutting concerns use Core's default implementations. The auth micro app package itself depends on Flutter and Foundations only. A signed-out user lands on the auth micro app's sign-in screen, because the example's first screen needs sign-in.

**Why this priority**: Every other story builds on it: the repository, its place in the container, its dependency rules, and a host that runs it. It's also exactly what was asked for.

**Independent Test**: From a fresh clone of the container, fetch the submodules, run the example on a phone or simulator, and confirm that the sign-in screen appears with nothing to set up. Run the package's dependency check, and read Core's startup summary.

**Acceptance Scenarios**:

1. **Given** a fresh clone of the container, **When** the developer fetches its submodules, **Then** the auth micro app's repository is checked out at `auth-microapp`, at the commit the container pins.
2. **Given** the auth micro app package, **When** its dependencies are checked, **Then** its only runtime dependencies are Flutter and Foundations, by release tag, **And** no file under its `lib/` imports Core, `core_kit`, or another micro app.
3. **Given** the example, **When** the developer runs it with no backend, account, key, or configuration file, **Then** Core starts as an example host with the auth micro app listed first, **And** gives it every capability, **And** the first screen the user sees is the sign-in screen.
4. **Given** the running example, **When** the developer opens the debug log, **Then** Core's startup summary names the environment, each capability's implementation, and the micro apps in order, **And** each record the auth micro app causes names it.
5. **Given** the example set to the production environment, **When** it starts with the demo data source, **Then** startup stops before the first screen with an exception that names the demo data source.

---

### User Story 2 - Sign in with a demo account (Priority: P1)

The user types a username and a password on the auth micro app's sign-in screen and signs in. The screen checks the fields before sending, shows progress while it waits, and says what went wrong when sign-in doesn't succeed: wrong credentials, a locked account, a backend it can't reach, or any other error. In this feature, a demo data source answers in place of a backend. It knows the demo accounts that the README documents. Once the user is signed in, the auth micro app publishes the signed-in state, and Core's guard takes the user where they were going.

**Why this priority**: Signing in is the reason the auth micro app exists, and every screen that needs a signed-in user depends on it.

**Independent Test**: Run the sign-in screen's widget tests and the example. Sign in with each demo account, with wrong credentials, with empty fields, and with the demo usernames that reproduce a locked account, an unreachable backend, and a backend error.

**Acceptance Scenarios**:

1. **Given** the sign-in screen, **When** the user submits a demo account's username and password, **Then** progress shows, and the sign-in action stays disabled until the answer arrives, **And** the auth micro app publishes the signed-in state with that user's identity, **And** Core's guard opens the location the user asked for, or the initial location when there was none.
2. **Given** the sign-in screen, **When** the user submits with the username or the password empty, **Then** nothing is sent, **And** each empty field shows its own message.
3. **Given** the sign-in screen, **When** the user submits credentials the demo data source doesn't know, **Then** the screen says the credentials are wrong, **And** keeps the username, **And** clears the password, **And** the session stays signed out.
4. **Given** the sign-in screen, **When** the backend can't be reached, **Then** the screen says so, **And** keeps both fields, so the user can try again.
5. **Given** the sign-in screen, **When** the backend answers with an error, **Then** the screen shows a general error message, **And** keeps both fields, so the user can try again.
6. **Given** a sign-in in progress, **When** the user taps the sign-in action again, **Then** nothing more is sent.
7. **Given** a username typed with spaces before or after it, **When** the user signs in, **Then** the spaces are ignored.
8. **Given** the password field, **When** the user switches the control that shows or hides the password, **Then** the password is shown or hidden, **And** the control says which.
9. **Given** a screen reader, **When** the user moves through the screen, **Then** each field and action is read with its label, **And** a message is read out when it appears.
10. **Given** the largest system text size, **When** the screen shows, **Then** nothing is cut off or overlaps, **And** every control can be reached by scrolling.
11. **Given** a password manager with a saved account, **When** the user focuses the username or the password field, **Then** the password manager offers to fill it.
12. **Given** the sign-in screen, **When** the user signs in to an account the backend reports as locked, **Then** the screen says the account is locked and tells the user to contact support, **And** keeps the username, **And** clears the password, **And** the session stays signed out.

---

### User Story 3 - Stay signed in across restarts, and leave when the session can't be renewed (Priority: P2)

A user who signed in stays signed in when the app restarts. At startup, the auth micro app restores the session from its secure store, with no network call, so the first screen opens signed in. A session lasts as long as its refresh token, and each renewal replaces the refresh token with a new one that has a full lifetime. So a user who keeps using the app stays signed in, and a session ends after a full refresh lifetime with no renewal. When the refresh token has expired, the auth micro app ends the session and Core sends the user to sign in. It checks at startup and on every return to the foreground.

**Why this priority**: Without it, users sign in on every start. It also makes sure a session ends when it should.

**Independent Test**: Sign in, restart before the refresh token expires, and confirm the first screen opens signed in. Restart after it expires, and confirm the sign-in screen. Leave the app in the background past the expiry, bring it back, and confirm the user lands on sign-in. The example's short demo lifetimes, or a controlled clock in tests, make this quick.

**Acceptance Scenarios**:

1. **Given** a signed-in user, **When** the app restarts before the refresh token expires, **Then** the first state the auth micro app publishes is signed in with the same identity, **And** it arrives within 1 second of the auth micro app's initialization, **And** the first screen opens signed in.
2. **Given** a signed-in user, **When** the app restarts after the refresh token has expired, **Then** the first published state is signed out, **And** the stored session is deleted, **And** a screen that needs sign-in sends the user to the sign-in screen.
3. **Given** a stored session that can't be read, is incomplete, or is in a format the auth micro app doesn't know, **When** the app starts, **Then** the first state is signed out, **And** the stored values are deleted, **And** a warning names the cause without any stored value.
4. **Given** a signed-in user on a screen that needs sign-in, **When** the app returns to the foreground after the refresh token has expired, **Then** the auth micro app deletes the stored session and publishes signed out, **And** Core sends the user to the sign-in screen, **And** after the next sign-in the user lands on the initial location.
5. **Given** a signed-in user, **When** the app returns to the foreground before the refresh token expires, **Then** the session stays as it is, **And** no state is published.
6. **Given** an app that was reinstalled, **When** it starts, **Then** the user is signed out, because Core empties the secure store on the first start after an install.
7. **Given** a Core startup that stopped with an exception after it began following the session, **When** the user retries from the "startup failed" screen, **Then** the auth micro app initializes again, **And** Core follows the session again, first receiving its current state.
8. **Given** a signed-in user whose access token was renewed, **When** the app restarts after the refresh token from sign-in would have expired, but before the renewed one expires, **Then** the first published state is signed in with the same identity.

---

### User Story 4 - Give other micro apps' backend calls the access token (Priority: P2)

Other micro apps call their backend through Core's API client, and they never see a token. Before each call, the auth micro app's API call interceptor, an implementation of Foundations' `ApiCallInterceptor` that the host lists, adds the access token when a user is signed in. When the access token is about to expire, the interceptor renews it first, with a single renewal for all the calls waiting on it. When the session can no longer be renewed, the interceptor ends it and stops the call. When a call it gave a token comes back `unauthorized`, it renews the token and has Core send the call once more.

**Why this priority**: Most backend calls need the signed-in user's token. Without it, signing in changes nothing on the backend.

**Independent Test**: In tests, run the interceptor on calls in each session condition: signed out, a valid access token, an access token about to expire, an expired refresh token, a rejected renewal, a renewal that can't reach the backend, concurrent calls, and calls that come back `unauthorized`. In the example, send the sample micro app's test call and read Core's log.

**Acceptance Scenarios**:

1. **Given** a signed-in user with a valid access token, **When** a micro app sends a call, **Then** the call carries the access token in a bearer `Authorization` header, **And** the micro app never sees the token, **And** Core's log shows the header by name, with its value masked.
2. **Given** a signed-out user, **When** a micro app sends a call, **Then** the call goes on without a token.
3. **Given** an access token that expires within 30 seconds and a valid refresh token, **When** a micro app sends a call, **Then** the interceptor renews the access token first, **And** stores the renewed tokens, including the new refresh token and its full lifetime, **And** adds the new access token to the call.
4. **Given** an access token that needs renewal, **When** several calls start at the same time, **Then** exactly one renewal happens, **And** every call waits for it and carries the new access token.
5. **Given** a refresh token that has expired, or a renewal the backend rejects, **When** a micro app sends a call, **Then** the call is stopped with `unauthorized` before it leaves, **And** the auth micro app deletes the stored session and publishes signed out, **And** Core sends the user from a screen that needs sign-in to the sign-in screen.
6. **Given** a renewal that can't reach the backend, **When** a micro app sends a call, **Then** the call is stopped with the connection exception the renewal got, **And** the user stays signed in, **And** the next call tries to renew again.
7. **Given** a call the auth micro app sends itself, **When** it reaches the interceptor, **Then** it goes on unchanged.
8. **Given** a call that carried the current access token, **When** the backend answers `401`, **Then** the interceptor renews the token, with the one renewal every such call shares, **And** Core sends the call once more with the new token, **And** the micro app gets the answer to that second call. When another call already renewed the token, the call is sent again without a second renewal. A refused renewal ends the session, and the micro app gets the `401`. A second `401` goes to the micro app.

---

### User Story 5 - Sign out from any micro app (Priority: P2)

The user signs out, for example from a button on another micro app's screen. Other micro apps can't sign out themselves. They ask the auth micro app, through inter-module communication, and it ends the session: it deletes the stored session, publishes signed out, and revokes the tokens. A sign-out always ends the session on the device, even when the revocation doesn't succeed.

**Why this priority**: Users need to be able to leave, and on a shared device signing out protects their data. Sign-out buttons live on other micro apps' screens.

**Independent Test**: From the example's sample micro app, sign out, and confirm the sign-in screen. Then sign in as the other demo user. In tests, sign out twice, at the same time, while signed out, and with a revocation that doesn't succeed.

**Acceptance Scenarios**:

1. **Given** a signed-in user, **When** a micro app asks the auth micro app to sign out through its inter-module endpoint, **Then** the auth micro app deletes the stored session and publishes signed out, **And** answers success, **And** revokes both tokens, **And** the user sees the sign-in screen within 2 seconds.
2. **Given** a revocation that doesn't succeed, **When** the user signs out, **Then** the session still ends on the device, **And** a warning names the cause, without any token.
3. **Given** a signed-out user, **When** a micro app asks for sign-out, **Then** the endpoint answers success, **And** no state is published.
4. **Given** two sign-out requests at the same time, **When** both run, **Then** signed out is published once, **And** the tokens are revoked once.
5. **Given** a user who signed out, **When** another demo user signs in, **Then** every micro app reads the new identity, **And** Core forgets any location it remembered for the previous user.
6. **Given** a renewal still waiting for the backend, **When** the user signs out and the renewal then answers, **Then** its answer is discarded, **And** nothing is stored, **And** the tokens it brought are revoked, **And** the calls waiting on it stop with `unauthorized`, **And** the user stays signed out.

---

### User Story 6 - Add sign-in to any host with one call through `core_kit` (Priority: P2)

Once the auth micro app is released, `core_kit` brings it to every other host. A micro app's example, or the App Shell, depends on `core_kit` instead of Core, and adds `.withAuth()` to its Core configuration. That one call does the following:
- lists the auth micro app first among the micro apps;
- connects its session stream and its sign-in path;
- puts `core_kit`'s lifecycle widget, which runs the auth micro app's expiry check on every return to the foreground, among the app wrappers;
- adds the auth micro app's API call interceptor to Core's API interceptors.

Every micro app in that host gets the session, and every call gets the token. `core_kit` re-exports Core, so apart from that call the host's startup code stays the same.

**Why this priority**: This is what makes sign-in seamless for the rest of the micro apps. Without it, each host would repeat the auth micro app's wiring by hand.

**Independent Test**: `core_kit`'s tests start Core with `.withAuth()`, the demo data source, and a sample micro app whose screen needs sign-in. They check the guard, the session in every micro app, the token on calls, the foreground check, sign-out, and the refusal of the demo data source in production.

**Acceptance Scenarios**:

1. **Given** a host's configuration with its own micro apps, app wrappers, and API interceptors, **When** it calls `.withAuth()`, **Then** the auth micro app comes first among the micro apps, followed by the host's in their order, **And** the session stream and the sign-in path are set, **And** `core_kit`'s lifecycle widget is the outermost app wrapper, **And** the auth micro app's interceptor runs after the host's own interceptors.
2. **Given** a host started with `.withAuth()`, **When** a signed-out user opens a screen that needs sign-in, **Then** the user goes to the auth micro app's sign-in screen, **And** after signing in reaches that screen.
3. **Given** a host started with `.withAuth()` and a signed-in user, **When** a micro app sends a call, **Then** the call carries the access token, **And** the auth micro app's `Authorization` header replaces any that a host interceptor set before it.
4. **Given** a configuration that already has a session stream, a sign-in path, or a micro app with the auth micro app's id, **When** `.withAuth()` is called on it, **Then** the call is refused with an exception that names each conflict.
5. **Given** a host that calls `.withAuth()`, **When** it starts outside the production environment, **Then** the auth micro app's demo data source is used. **When** it starts in the production environment, **Then** startup stops before the first screen with an exception that names the demo data source.
6. **Given** a host that depends on `core_kit`, **When** its developer writes the startup code, **Then** one import gives them Core and everything they need for sign-in.

---

### User Story 7 - Replace the demo data source without touching the rest (Priority: P3)

The auth micro app follows clean architecture. Its domain (the session rules and use cases) and its presentation (the sign-in screen and the API call interceptor) don't depend on how the backend is reached. A later feature adds a real remote data source by implementing the same contract, and the host chooses it when it creates the auth micro app.

**Why this priority**: The demo data source is temporary. The structure that makes it replaceable matters for the next feature, not for the first sign-in.

**Independent Test**: Run the domain and presentation tests with a second, test-only data source, and run the architecture test that checks each layer's imports.

**Acceptance Scenarios**:

1. **Given** the package, **When** its layers are checked, **Then** the domain depends only on itself and Foundations' value types, **And** neither the domain nor the presentation layer depends on the demo data source or any other data source implementation.
2. **Given** a second implementation of the remote data source contract, **When** the auth micro app is created with it, **Then** every domain and presentation test passes unchanged.
3. **Given** an implementation of the remote data source contract, **When** it answers a sign-in or a renewal, **Then** it gives the access token, the refresh token, each token's lifetime in seconds, and the user's identity, **And** the auth micro app computes each expiry from its lifetime when the answer arrives.

---

### Edge Cases

- **Stored session**:
  - A stored session that can't be read, is incomplete, or is in an unknown format is deleted, and the user starts signed out with a warning.
  - When the secure store can't be written after a sign-in, the user stays signed in for this run, and the next start is signed out. A warning and a handled-error report name the cause.
  - When the stored session can't be deleted, sign-out still ends the session for this run, and a warning names the cause. A restored session whose tokens were revoked ends at its next renewal.
- **Sign-out**:
  - When revocation doesn't succeed, for example because the backend is unreachable, the session still ends on the device.
  - Concurrent sign-outs publish signed out once and revoke once.
  - A sign-out request while signed out answers success and changes nothing.
  - A renewal that answers after its session ended, by sign-out, expiry, or another user's sign-in, is discarded. Nothing is stored, the tokens it brought are revoked, and the calls waiting on it stop with `unauthorized`.
- **Navigation**:
  - The sign-in screen, opened while signed in (for example by a deep link), is left by Core's guard. The auth micro app doesn't handle it.
  - When a user leaves the sign-in screen without signing in, the session stays signed out, and Core completes the redirected navigation as cancelled.
  - An app moved to the background during a sign-in finishes the sign-in, and the foreground check runs when the user comes back.
- **Startup**:
  - When Core's startup retries after an exception, the auth micro app initializes again, and Core follows the session again, receiving its current state first.
  - The demo data source in the production environment stops startup before the first screen, with an exception that names it.
- **Wiring**:
  - `.withAuth()` called twice, or on a configuration that already connects a session stream, a sign-in path, or a micro app with the auth micro app's id, is refused with an exception that names each conflict.
  - A host that wires the auth micro app by hand and doesn't run its expiry check on returning to the foreground gets no check then. One that leaves out its API call interceptor sends its calls without a token, and endpoints that need one answer `unauthorized`. The README says so.
- **Backend answers**:
  - A backend that answers `401` to a call with an unexpired access token, for example after revoking it, makes the interceptor renew the token and ask for one retry (US4 scenario 8). If the backend rejects the renewal, the session ends and the calling micro app gets `unauthorized`. If the retry gets `401` again, the micro app gets it and the session stays until the next rejected renewal or the refresh token's expiry.
  - A renewal answered with a backend error stops the call with that error and keeps the session.
  - A renewal answer without a new refresh token keeps the current refresh token and its expiry, as OAuth 2.0 allows.
- **Input**:
  - Very long or non-Latin usernames and passwords are accepted as typed. Only the spaces around the username are removed.
  - An identity with no display name or email address carries only the user id, and screens that show it fall back to a generic label.
- **Clock**: Expiries follow the device clock, so changing the clock by hand moves them.

## Requirements *(mandatory)*

### Functional Requirements

#### Auth micro app repository and container

- **FR-001**: The auth micro app MUST live in its own public repository, `modular-flutter-app-auth-microapp`, under the same GitHub account as the other modules. The `auth_microapp` package sits at the repository's root, and its example project in `example/`.
- **FR-002**: The container MUST include the repository as a git submodule at `auth-microapp`, tracking `main` like the other modules, and MUST pin the commit of the auth micro app's release.
- **FR-003**: The repository MUST carry the same development files as Foundations:
  - a README;
  - a CHANGELOG;
  - a `CLAUDE.md` that points to the container's conventions;
  - lint settings that require documentation and check its references;
  - a pull request template.
- **FR-004**: The auth micro app MUST be released as git tags `vX.Y.Z`, following semantic versioning and starting at `v0.1.0`. `core_kit` and every host depend on a tag, never a branch.

#### Dependencies and structure

- **FR-005**: The `auth_microapp` package's runtime dependencies MUST be only the Flutter SDK and Foundations, by release tag (`v0.7.0`, which re-exports Equatable and holds the `ApiCallInterceptor` contract). Development-only dependencies are allowed, including Core (`v0.4.0`), so the tests run the micro app on the real Core. Its host MUST run Core `0.4.0` or later, which gives it the host's state adapter (FR-033). An automated test MUST fail when another runtime dependency appears, or when a file under `lib/` imports Core, `core_kit`, or another micro app.
- **FR-006**: Everything the auth micro app needs from the platform MUST come through the Foundations capabilities that the host registers under its id: calls, storage, logging, analytics, crash reporting, navigation, app information, and inter-module communication.
- **FR-007**: The package MUST follow clean architecture, in three layers:
  - **domain**: the session and token entities, the repository contract, and the use cases (sign in, restore, renew, check the expiry, and sign out);
  - **data**: the remote data source contract and its demo implementation, the models, the local store of the session over Foundations' secure store, and the repository implementation;
  - **presentation**: the sign-in screen and its state, and the API call interceptor.

  The domain MUST depend only on itself and Foundations' value types. Neither the domain nor the presentation layer may depend on a data source implementation. An automated test MUST check these rules.

  Entities are the bridge between the models that data sources return and the presentation layer:
  - every data-layer model is named `…Model`, lives in `data/models/`, and has `fromJson` and `toJson`;
  - mappers in `domain/mappers/` turn models into entities, and entities into models; the repository calls them, so no model reaches the presentation layer, and neither a model nor an entity knows the other;
  - only entities extend Equatable, from Foundations, so they're immutable and compare by value, and every entity has `copyWith`. Models are plain classes. A type that holds a token, a password, or personal data overrides `toString`.
- **FR-008**: The auth micro app MUST implement no Foundations capability contract. It implements `MicroApp`, the endpoint provider contracts it offers, and its own internal contracts.
- **FR-009**: The auth micro app MUST own its remote data source; the host never chooses it. When it initializes, it registers the implementation in `Injector.I` under its id, unless one is registered there already, and resolves it from there once. A data source a test registers under that id first is kept instead. Until a later feature adds a real data source, it registers the demo data source.

#### The micro app

- **FR-010**: The auth micro app MUST implement Foundations' `MicroApp`:
  - the id `auth`;
  - routes under `/auth`;
  - the stored keys it uses;
  - its own localizations delegate;
  - the inter-module endpoints it provides.
- **FR-011**: It MUST declare its sign-in route at `/auth/sign-in` with `requiresAuthentication: false`, and MUST give hosts that path for Core's `signInPath`.
- **FR-012**: It MUST give hosts these four pieces, using Flutter and Foundations types only:
  - the session stream;
  - the sign-in path;
  - the expiry check, which a host runs on every return to the foreground;
  - the API call interceptor, an implementation of Foundations' `ApiCallInterceptor` that a host lists among Core's API interceptors as it is.

#### Sign-in screen

- **FR-013**: The sign-in screen MUST have a username field, a password field, and a sign-in action. It MUST be built from the Design System components that Foundations re-exports, and follow the nearest brand.
- **FR-014**: It MUST require both fields before sending, show a message under each empty field, and remove the spaces around the username.
- **FR-015**: While a sign-in is running, it MUST show progress and disable the sign-in action, so a repeated tap sends nothing.
- **FR-016**: It MUST give each of these outcomes its own message: wrong credentials, a locked account, a backend it can't reach, and any other error. The locked-account message tells the user to contact support. After wrong credentials or a locked account, it keeps the username and clears the password. After the other two, it keeps both fields.
- **FR-017**: The password MUST be hidden by default. A control MUST show or hide it, and say which it will do.
- **FR-018**: The fields MUST carry username and password autofill hints. The keyboard's action MUST move from the username to the password, and submit from the password.
- **FR-019**: The screen MUST meet the accessibility guidelines that Foundations' components follow:
  - every control has a label for screen readers;
  - messages are read out when they appear;
  - touch targets are at least 48 by 48;
  - colors have enough contrast;
  - nothing is cut off or overlaps at the largest system text size.
- **FR-020**: Every text MUST come from the auth micro app's own translation files, through its localizations delegate. This feature ships English.
- **FR-021**: The screen MUST keep its state through the state-management contract that Foundations re-exports, so it works with whichever adapter the host picks.
- **FR-022**: After a successful sign-in, the auth micro app MUST publish the signed-in state, and MUST NOT navigate. Core's guard takes the user to the location they asked for, or to the initial location.

#### Remote data source and its demo implementation

- **FR-023**: The data layer MUST define the remote data source contract: sign in with a username and a password, renew with a refresh token, and revoke the tokens.
  - Each call answers with a result and never throws.
  - A successful sign-in gives the access token, the refresh token, each token's lifetime in seconds, and the user's identity details, as a token model that reads and writes the JSON of an OAuth 2.0 token response.
  - A successful renewal gives the same, except that the refresh token and its lifetime may be absent. When they are, the current refresh token and its expiry stay.
  - Every other outcome is an exception whose type says what happened: wrong credentials, a locked account, an unreachable backend, a rejected token, or a backend error.
- **FR-024**: This feature MUST ship one implementation of that contract: the demo data source, which answers without any network call. A real backend implementation is out of scope.
- **FR-025**: The demo data source MUST know at least two demo users. Each has a username, a password, an opaque user id, a display name, and an email address, and the README documents them. Any other combination of username and password is answered as wrong credentials.
- **FR-026**: The demo data source MUST reproduce a locked account, an unreachable backend, and a backend error, each through a demo username that the README documents, so the example and the tests can show every message.
- **FR-027**: The demo data source MUST answer after a delay that the host can set, so the example shows progress. Tests set it to zero.
- **FR-028**: The demo data source's token lifetimes MUST be settable, with documented defaults. The example MUST use lifetimes short enough to show a renewal within 2 minutes of signing in, and a refresh token's expiry within 10 minutes of the last renewal.
- **FR-029**: The demo data source MUST renew while the refresh token is valid, including after the app restarts. Each renewal MUST return a new refresh token with a full lifetime and retire the one it replaces. It MUST reject a refresh token that has expired, and one it retired or revoked while the app was running.
- **FR-030**: The demo data source's tokens MUST be opaque values that carry no personal data.
- **FR-031**: The auth micro app MUST refuse to start in the production environment with the demo data source. It does so before the first screen, with an exception that names the demo data source. Until a real data source exists (FR-009), that is every production start.

#### Session

- **FR-032**: On each sign-in and renewal, the auth micro app MUST:
  - compute each token's expiry from its lifetime when the answer arrives, never from the token's content;
  - store the tokens, their expiries, and the identity in its secure store, under its declared stored keys, replacing any earlier session;
  - on a renewal, replace the refresh token and its expiry only when the answer brings a new refresh token.
- **FR-033**: The auth micro app MUST publish the session as a stream of Foundations session states, which one listener at a time can follow.
  - The first state a listener receives is the session restored in `initialize`, signed out included.
  - A listener that comes after the previous one cancelled, as Core's startup retry does, first receives the current state.
  - After that, the stream publishes one state for each sign-in, sign-out, expiry, and switch to another user.
  - The state published is held in a `switchable_state` store made with the state adapter the host gives Core. Core registers it in `Injector.I`, and the auth micro app reads it there when it first initializes; the host never passes it to the auth micro app. No token ever goes into a store.
- **FR-034**: Restoring MUST read only the secure store, with no network call, so the first state arrives within 1 second of initialization. A stored session MUST be deleted and restored as signed out when its refresh token has expired, or when it can't be read, is incomplete, or is in an unknown format.
- **FR-035**: The identity's user id MUST be opaque and stable, and never an email address or a phone number. The display name and the email address go in their own fields. No session state may ever hold a token.
- **FR-036**: When the secure store can't be written after a sign-in, the user MUST stay signed in for this run. The auth micro app MUST log a warning and report a handled error that name the cause without any value. The next start is signed out.
- **FR-037**: The auth micro app MUST be able to initialize again after it was disposed, restoring the session again, as Core's startup retry requires.

#### Expiry checks

- **FR-038**: The auth micro app MUST provide an expiry check that a host runs on every return to the foreground. The check asks whether the refresh token has expired. If it has, it ends the session: it deletes the stored session and publishes signed out. It doesn't renew the access token. Time spent in the background never ends a session whose refresh token is still valid. `core_kit`'s lifecycle widget runs the check (FR-054), and Core never asks it anything.
- **FR-039**: The auth micro app MUST provide an API call interceptor, an internal implementation of Foundations' `ApiCallInterceptor`, that a host runs around each call through Core's API client. Before each call (`onRequest`):
  - signed out: the call goes on without a token;
  - an access token valid for more than 30 seconds: the interceptor adds it as a bearer `Authorization` header;
  - any other access token: the interceptor renews it first, with one renewal at a time shared by every waiting call, stores the renewed tokens, and adds the new access token;
  - an expired refresh token, or a renewal the backend rejects: the interceptor ends the session and stops the call with `unauthorized`;
  - a renewal that can't reach the backend, or that the backend answers with an error: the interceptor stops the call with the matching exception and keeps the session;
  - a renewal that answers after the session that started it has ended, by sign-out, expiry, or another user's sign-in: the interceptor discards the answer, stores nothing, revokes the tokens it brought, and stops every call waiting on it with `unauthorized`;
  - a call the auth micro app sends itself goes on unchanged.

  When a call fails (`onError`), the interceptor passes the exception on, except for a `401` on a call it gave the current session's token that isn't already a retry. Then:
  - an expired refresh token: the interceptor ends the session and passes the `401` on;
  - an access token another call already renewed: the interceptor asks Core for one retry, without renewing;
  - otherwise it renews, with the same one renewal at a time. A renewal that succeeds asks Core for one retry, which carries the new token. A rejected, unreachable, or discarded renewal passes the `401` on, and a rejected one ends the session.
- **FR-040**: A token the interceptor adds MUST reach only the outgoing call, never the calling micro app, a session state, or a log.

#### Sign-out

- **FR-041**: Signing out MUST first end the session on the device, by deleting the stored session and publishing signed out. It then revokes the tokens through the data source. A revocation that doesn't succeed is logged as a warning, and doesn't bring the session back.
- **FR-042**: The auth micro app MUST provide an inter-module data endpoint at `/auth/v1/sign-out` that any micro app can call to sign the user out. The endpoint answers success once the session has ended, and also when nobody was signed in.
- **FR-043**: Concurrent sign-outs MUST publish signed out once and revoke once.
- **FR-044**: Other micro apps MUST NOT be able to sign in, read a token, or change the session in any other way.

#### The auth micro app's example

- **FR-045**: The example MUST be a runnable app for Android and iOS. It depends on the auth micro app by path, on Core by release tag (`v0.4.0`), and on the state-management adapter it picks, which it gives Core only.
- **FR-046**: The example MUST start through Core's single bootstrap as an example host. It passes no implementation of analytics, crash reporting, logging, or feature flags, so Core's defaults log what the auth micro app sends.
- **FR-047**: The example MUST wire the auth micro app into Core's configuration itself, the way `core_kit`'s `.withAuth()` does:
  - the auth micro app first among the micro apps;
  - its session stream and its sign-in path;
  - a lifecycle widget of its own, as the outermost app wrapper, that runs the auth micro app's expiry check on every return to the foreground;
  - its API call interceptor, listed as it is as the only API interceptor.
- **FR-048**: The example MUST include a small sample micro app whose screen needs sign-in and is the initial location. That screen:
  - shows the signed-in identity from its session context;
  - sends a test call through its API client, so Core's log shows the masked token on the call and any renewal;
  - signs out by asking the auth micro app through inter-module communication.
- **FR-049**: The example MUST provide its own "not found" and "startup failed" screens and their texts, since Core has none.
- **FR-050**: The example MUST run with no backend, account, key, or configuration file to set up. It uses the demo data source, and nothing needs to answer at its environment's base address. The screen shows the test call's outcome, whether a response or an exception.

#### `core_kit`

- **FR-051**: `core_kit` MUST be a package inside Core's repository, `modular-flutter-app-core`, in the folder `packages/core_kit/`. It gets no repository or submodule of its own.
  - It MUST carry its own README, CHANGELOG, `CLAUDE.md`, and lint settings, as in FR-003. Core's repository's ignore rules and pull requests cover it.
  - It MUST be released as tags `core_kit-vX.Y.Z` in Core's repository, starting at `core_kit-v0.1.0`. Core's own releases keep the `vX.Y.Z` tags.
  - Hosts depend on it by git: Core's repository, the folder `packages/core_kit`, and a `core_kit-vX.Y.Z` tag.
- **FR-052**: `core_kit` MUST depend on the Core beside it by path, so each of its releases carries the Core of the same commit. It MUST depend on the auth micro app by release tag, and be built after the auth micro app's first release. Its runtime dependencies MUST be only Flutter, Core, and the auth micro app, and an automated test MUST check them.
- **FR-053**: `core_kit` MUST re-export Core unchanged, and give a host everything it needs for sign-in through the same import. A host that needs sign-in then depends on `core_kit` instead of Core, never on both: a second dependency on Core, at another tag, can't be resolved next to the Core that `core_kit` brings.
- **FR-054**: `core_kit` MUST add `.withAuth()` to Core's configuration. Using the configuration's `copyWith`, it creates the auth micro app with no arguments: the auth micro app reads the configuration's state adapter from `Injector.I` (FR-033), and brings its own data source (FR-009). It returns a configuration with:
  - the auth micro app first among the micro apps, followed by the host's in their order;
  - the auth micro app's session stream and sign-in path;
  - `core_kit`'s lifecycle widget, which runs the auth micro app's expiry check on every return to the foreground, as the first, outermost app wrapper, followed by the host's;
  - the host's API interceptors, followed by the auth micro app's API call interceptor as it is, with no adapter, so the auth micro app's `Authorization` header wins.
- **FR-055**: `.withAuth()` MUST refuse a configuration that already has a session stream, a sign-in path, or a micro app with the auth micro app's id. It refuses with an exception that names each conflict.
- **FR-056**: `core_kit` MUST include tests that start Core with `.withAuth()`, the demo data source, and a sample micro app whose screen needs sign-in. They cover:
  - the guard;
  - the session in every micro app;
  - the token on calls;
  - the foreground check;
  - sign-out;
  - the refusal in production.

  Like Core, `core_kit` has no example app.
- **FR-057**: The container's `CLAUDE.md` MUST name `core_kit` as the place that adapts the auth micro app to Core's host hooks, next to where implementations live.

#### Privacy and telemetry

- **FR-058**: No password or token may appear in any log, console line, analytics event, crash report, session state, inter-module answer, or message that the auth micro app or `core_kit` produces or passes to Core.
- **FR-059**: The password MUST stay only in the sign-in screen's memory until it's sent, and MUST never be stored.
- **FR-060**: The auth micro app MUST log analytics events for these, never with the username or any other personal data:
  - a successful sign-in;
  - a sign-in that doesn't succeed, with only its exception type;
  - the end of a session, with only its reason: signed out, expired, or rejected.
- **FR-061**: The auth micro app's warnings MUST name their cause, and never include stored values, tokens, or credentials.

#### Documentation and quality

- **FR-062**: Every public declaration of the auth micro app and `core_kit` MUST have documentation in the house style that the container's `CLAUDE.md` describes. The analyzer and the documentation generator MUST report 0 issues in the auth micro app, its example, `core_kit`, and Core with `core_kit` beside it.
- **FR-063**: Each README MUST explain what its package owns and how a host uses it.
  - The auth micro app's README MUST also list the demo accounts and the demo usernames for each error, explain how to run the example, and say that a real remote data source comes later.
  - `core_kit`'s README MUST show the one-call integration.
- **FR-064**: Both packages MUST include automated tests for every behavior this specification defines. The tests are written in Gherkin notation. Tests that need a host start the real Core with in-memory stores through its overrides; the few fakes Core can't provide are kept in `test/`.
- **FR-065**: Names MUST follow the house rules:
  - error types end in `Exception` and live in `lib/src/exceptions/`;
  - classifications say "type", not "kind";
  - names are scoped to their feature.
- **FR-066**: This feature MUST change Foundations and the Core package only to deliver Equatable and the API call interceptor contract, and to give micro apps the host's state adapter. It ships against Foundations `v0.7.0` and Core `v0.4.0`:
  - Foundations `v0.6.0` adds `equatable`, pinned exactly and re-exported unchanged, and changes nothing else;
  - Core `v0.2.0` moves its Foundations pin from `v0.5.0` to `v0.6.0`, with its changelog and the test that checks the pin, and changes nothing in its `lib/`;
  - Foundations `v0.7.0` adds `ApiCallInterceptor`, its two handler contracts `ApiCallRequestHandler` and `ApiCallErrorHandler`, and the value `ApiCall`;
  - Core `v0.3.0` moves its Foundations pin to `v0.7.0`, takes `ApiCallInterceptor`s in `apiInterceptors`, implements both handlers, runs `onError` with at most one retry, and removes `CoreApiInterceptor` and `CoreApiCall`;
  - Core `v0.4.0` registers `CoreConfiguration.stateAdapter` in `Injector.I`, unnamed, as one of its own services: it survives a reset, and a micro app's override or unregister has no effect. It is compatible with `v0.3.0`. Nothing in its `lib/`, `pubspec.yaml`, or `test/` changes after `v0.4.0`;
  - Core's repository gains only `packages/core_kit/`, an analyzer exclusion so that Core's own analysis skips the nested package, and a README section that points hosts to `core_kit`.

### Key Entities

- **Auth micro app**: The micro app with the id `auth`. It owns sign-in, the tokens, and the session's lifetime, and publishes only session states.
- **Credentials**: The username and password the user types. They exist only until they're sent, and are never stored or logged.
- **Tokens**: The access token and the refresh token, each with the moment it expires, computed from its lifetime when the answer arrived. A renewal replaces the access token, and also the refresh token when the backend sends a new one.
- **Stored session**: The tokens and the user's identity, kept in the auth micro app's secure store under its declared keys. The session is restored from it at startup.
- **Session state and user identity**: Foundations' signed-in and signed-out states. The identity holds an opaque user id and an optional display name and email address, and never a token.
- **Remote data source**: The contract through which the auth micro app signs in, renews, and revokes. Its demo implementation knows the demo accounts and answers without a network.
- **Demo account**: A documented username and password that the demo data source accepts, with its identity. Other documented demo usernames reproduce errors.
- **Expiry check**: The auth micro app's check of the refresh token's expiry, which ends the session when it has passed.
- **Lifecycle widget**: `core_kit`'s app wrapper, the top-level widget around every screen, that runs the expiry check on every return to the foreground.
- **API call interceptor**: The auth micro app's implementation of Foundations' `ApiCallInterceptor`, which Core runs around each call through its API client. It adds the access token, renews it, ends the session, or, after a `401`, renews and asks for one retry.
- **Sign-out endpoint**: The inter-module data endpoint at `/auth/v1/sign-out` that other micro apps call.
- **`core_kit`**: The package that re-exports Core and adds `.withAuth()`, which wires the auth micro app into a host's configuration.
- **Sample micro app**: A micro app in the auth micro app's example, with a screen that needs sign-in. It shows how another micro app sees the session, sends calls, and signs out.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From a fresh clone of the container, a developer with the Flutter toolchain reaches the example's sign-in screen in under 10 minutes. It takes one submodule fetch and one run command, with no backend, account, key, or configuration file to set up.
- **SC-002**: A user signs in with a documented demo account and reaches the signed-in screen in under 30 seconds.
- **SC-003**: In 100% of restarts before the refresh token expires, the app opens signed in without showing the sign-in screen. In 100% of restarts after it expires, the app opens on the sign-in screen.
- **SC-004**: The auth micro app publishes its first session state within 1 second of its initialization on a mid-range phone, so Core's 5-second wait for the first state never runs out in the example.
- **SC-005**: Across both packages' full test suites, 0 recorded outputs contain a demo password or a token. Recorded outputs are log records, console lines, analytics events, crash reports, session states, inter-module answers, and on-screen messages.
- **SC-006**: The auth micro app package has exactly 2 runtime dependencies, Flutter and Foundations, and 0 of its files under `lib/` import Core.
- **SC-007**: Adding a second remote data source changes 0 files in the domain and presentation layers, as a test-only implementation proves.
- **SC-008**: When several calls start at once with an access token that needs renewal, exactly 1 renewal happens.
- **SC-009**: Every acceptance scenario in this specification has at least one automated test. The analyzer and the documentation generator report 0 issues in the auth micro app, its example, `core_kit`, and Core.
- **SC-010**: The sign-in screen passes the accessibility guideline checks (labeled controls, 48-by-48 touch targets, and contrast), and nothing is cut off or overlaps at 200% text size.
- **SC-011**: The feature changes Foundations only by delivering `equatable` (`v0.5.0` to `v0.6.0`) and adding the API call interceptor contract (`v0.7.0`), and Core only by moving its Foundations pin (`v0.1.0` to `v0.2.0`), running that contract (`v0.3.0`), and registering the host's state adapter in `Injector.I` (`v0.4.0`). Core's `lib/`, `pubspec.yaml`, and `test/` have 0 changes between the `v0.4.0` and `core_kit-v0.1.0` tags.
- **SC-012**: After a sign-out from any micro app, the user sees the sign-in screen within 2 seconds, whether or not the revocation succeeds.
- **SC-013**: A host adds sign-in with exactly 1 dependency change, `core_kit` in place of Core, and 1 call, `.withAuth()`, with no other import, as `core_kit`'s tests prove.

## Assumptions

- **Scope**: This feature builds the auth micro app and its example in a new repository, added to the container as a submodule, and `core_kit` as a package inside Core's repository. It changes neither Foundations nor the Core package. The App Shell, Home, Accounts, and Transfers adopt `core_kit` in their own features. Their repositories hold only a README today.
- **Real backend**: A real remote data source is a later feature.
  - The data source contract follows the shape of an OAuth 2.0 token response (the access token, the refresh token, and lifetimes in seconds, with the refresh token optional on a renewal), so either an OAuth 2.0 backend or a custom one fits it.
  - Core's API client reaches only paths under the environment's base address, so a real implementation expects the sign-in, renewal, and revocation endpoints on that backend.
- **The demo data source and spec 003's rule against mocked backends**: Spec 003's FR-079, under which Core offers no mocked backend responses, still holds. The demo data source belongs to the auth micro app, replaces only the auth micro app's own backend calls, and the production environment refuses it. It remembers the refresh tokens it retired or revoked only while the app runs.
- **Local storage is real**: The demo stands in for the backend only. The session is stored for real in the auth micro app's secure store, through Core.
- **The example wires Core by hand**: Depending on `core_kit`, which depends on the auth micro app, would make the example consume its own package through dependency overrides. So one small piece is written twice, once in the example and once in `core_kit`: the lifecycle widget that runs the expiry check. The API call interceptor needs no adapter: it is Foundations' `ApiCallInterceptor`, which Core runs directly.
- **No example app for `core_kit`**: Like Core, it proves its integration in its tests and shows it in its README.
- **Release order**: the auth micro app's `v0.1.0` comes first, then `core_kit-v0.1.0` in Core's repository, and then the container's submodule pointers: `auth-microapp` at its `v0.1.0`, and `core` at `core_kit-v0.1.0`.
- **Repository names**: the auth micro app's follows the other modules, `modular-flutter-app-auth-microapp`, public and under the same account, at the submodule path `auth-microapp`. `core_kit` adds no repository: in the container it sits at `core/packages/core_kit/`.
- **Renewal margin**: the interceptor renews an access token that expires within 30 seconds.
- **Clock**: expiries follow the device clock. A clock changed by hand moves them, and this is accepted.
- **Platforms and language**: the example runs on Android and iOS, and the texts are in English.
- **Out of scope**:
  - registration and password reset;
  - multi-factor authentication and biometrics;
  - social or browser-based sign-in;
  - remembering the username, and several accounts at once;
  - a time limit in the background or for inactivity;
  - the lockout rules themselves, which belong to the backend;
  - a real backend.
