# Phase 0 Research: Core Module

Every open question in the plan's Technical Context is resolved here. Each entry gives the decision, the reasoning, and the alternatives that were considered. Package versions are the latest on pub.dev as of 2026-12-04.

## R1. Repository, packages, and SDK

- **Decision**:
  - The code goes in the `core/` git submodule (repository `modular-flutter-app-core`, which holds only a README today), on a branch named `003-core-module`. The specs stay in this container repo.
  - The repository holds one Flutter package and no example app (user, 2026-12-04):

    | Folder | Package | Contents |
    |--------|---------|----------|
    | `core/` (root) | `core` | The bootstrap and every implementation: inter-module communication, the router and navigator, the API client, the session context, storage, device permissions, app information, the console implementations of the cross-cutting concerns, which are the default, and the stand-ins. It also defines the four adapter contracts that a host's own cross-cutting implementations follow (R5). |

  - It is a plain Flutter package, not a plugin: Core writes no platform code of its own. It requires `sdk: ^3.13.0` and `flutter: ">=3.47.0"`, like Foundations, and sets `publish_to: none`.
  - Inside `lib/src/`, `implementations/` holds one folder per Foundations capability: `telemetry/`, `inter_module/`, `routing/`, `api/`, `session/`, `storage/`, `permissions/`, and `app_info/`. Beside it sit `bootstrap/`, `adapters/` (the four adapter contracts), `console/`, `l10n/`, and `exceptions/`. `test/` mirrors the layout (user, 2026-12-04).
  - The sample micro apps, the loopback server, the platform fakes, the recording implementations of the Foundations contracts, and the console capture live in `test/support/`, and Core's tests start them with a stub and the permissions stand-in. Session tests drive Core with their own `StreamController<SessionState>` (FR-077). The checks that need an app on a device run in the first host that adopts Core (R24).
- **Rationale**:
  - Core depends on no vendor SDK, so no example links one. FR-004 then holds by construction, and a dependency audit can prove it (SC-009). Examples also build faster, which helps SC-003.
  - The user decided on 2026-12-04 that Core has no example app. Core runs as an app only in the App Shell and the micro app examples, and its tests start the same samples.
  - Firebase raises the minimum platform versions of every app that links it. Only the App Shell, which implements the cross-cutting concerns with Firebase in its own repository, pays that cost (R5).
- **Alternatives considered**:
  - **One `core` package that links Firebase, and leaves it uninitialized in examples.** Rejected: every example would build the Firebase SDKs, FR-004 would hold only by convention, and the Firebase minimum platform versions would apply to every example.
  - **A second package, `core_firebase`, in the Core repository, with the Firebase implementations.** Planned earlier on 2026-12-04, then dropped when the user decided that the cross-cutting implementations live in the App Shell only (R2).
  - **An example app in the Core repository** (`core/example/`), running the sample micro apps, the stand-ins, and the on-device checks. Planned earlier, then dropped by the user on 2026-12-04.

## R2. How hosts depend on Core

- **Decision**:
  - Every host depends on `core` alone among the Core repository's packages, through a git tag, and imports `package:core/core.dart`. That library gives it `CoreBootstrap`, `CoreConfiguration`, the contracts of the cross-cutting concerns, and every other shared type.
  - The App Shell also depends on the Firebase SDKs, for its own implementations of the cross-cutting concerns, which it passes to Core in its configuration (R5, R27). Examples add nothing.
  - `core` re-exports `package:foundations/foundations.dart` unchanged.
  - For work across repositories, a git-ignored `pubspec_overrides.yaml` at the root can point `foundations` at `../foundations`, as Foundations does for the Design System.
  - Once `core_kit` exists (a later feature), the App Shell and every example that needs sign-in depend on it instead, and it re-exports `package:core/core.dart` ([R28](#r28-session-input-and-core_kit)). Examples without sign-in keep depending on `core`.
- **Rationale**:
  - The user decided on 2026-12-04 that the cross-cutting implementations live in the App Shell only, and that Core takes them as parameters. Core then has one package, and every host names one Core release.
  - Examples keep one dependency and no Firebase (R1).
- **Alternatives considered**:
  - A `core_firebase` package in the Core repository that the App Shell declares next to `core`. Dropped by the user's decision above. It also needed both packages at one tag: when `core_firebase` depended on `core` by path, or when a host named the two at different refs, version solving failed (verified with Dart 3.13.7 on 2026-12-04).
  - One Dart pub workspace for the hosts. Rejected: the App Shell and each micro app's example live in separate repositories, and a workspace can't span them (see also 001 research R3). This answers the spec's "Dependency resolution" assumption: each host has its own lock file, and the Foundations tag that Core names keeps one version of Foundations, `design_system`, and `switchable_state` everywhere.

## R3. Foundations addition: the session owner (superseded by R28)

- **Status**: superseded on 2026-12-06 by [R28](#r28-session-input-and-core_kit). Foundations 0.5.0 adds no session types, and Core knows nothing about authentication. The designs below were tried and dropped in the same Foundations pull request (#5), and none of them shipped.
- **Superseded design** (2026-12-04, replaced on 2026-12-06 in the same pull request): the auth micro app implemented a `SessionSource`, and Core gave it a `SessionKeeper` through `attach`. The source called `keeper.grant(SessionGrant)` on sign-in and `keeper.signOut()` on sign-out, which returned the `SessionTokens` held so the source could revoke them, and got fresh clients from `keeper.freshClient({Uri? baseUrl})`. Core ended sessions with a `SessionEndReason` (`refreshRejected` or `refreshTokenExpired`), and refreshes failed with a `SessionRefreshException`. The user rejected it: the auth micro app should own a stream of session events, and the App Shell should rebroadcast them, instead of calling into an object that Core hands it.
- **Dropped session broadcast** (earlier on 2026-12-06, removed the same day in the same pull request): an abstract `AppSessionBroadcast` (`events`, `broadcast`, `close`) that the App Shell implemented and subscribed with `owner.sessionEvents.listen(broadcast.broadcast)`. Core read it, and broadcast its own `AppSessionRefreshed` after each refresh and `AppSessionEnded` when it ended the session. The bootstrap took a `sessionBroadcast` next to `sessionOwner`. The user dropped it because `SessionContext` already streams the session state to every micro app, so a second channel was redundant, and the App Shell had to implement it for nothing. `AppSessionRefreshed` went with it, because only Core sent it, on the broadcast.
- **Dropped session value with events** (earlier on 2026-12-06, replaced the same day in the same pull request): the auth micro app implemented an `AppSessionOwner` with a `sessionEvents` stream, created in its constructor, that emitted `AppSessionStarted(AppSession)` on sign-in and `AppSessionEnded(AppSessionEndReason.signedOut)` on sign-out. `AppSession` held the identity, both tokens, their expiries, and the scheme, with `copyWith`. Core kept the `AppSession` under `core.session` in its secure store, restored it and passed it to `attach(freshClient, restored)`, checked the refresh token's expiry itself, called `refresh(AppSession)` and kept the result, and called `onSessionEnded(reason)` with `refreshRejected` or `refreshTokenExpired` when it ended the session. Refreshes failed with `AppSessionRefreshException`. The user dropped it because `SessionContext` is enough: the auth micro app now implements it and keeps the tokens.
- **Dropped session owner in Foundations** (later on 2026-12-06, replaced the same day in the same pull request): the auth micro app implemented `SessionOwner implements SessionContext` (`microAppId`, `signInPath`, `attach(FreshApiClientFactory freshClient)`, `accessToken`, and `refresh(SessionAccessToken expired)`), with a `SessionAccessToken` value and a sealed `SessionRefreshException` (`SessionRefreshRejectedException`, `SessionRefreshFailedException`). Core initialized the owner's micro app first, gave the owner to every micro app as its `SessionContext`, attached `owner.accessToken` to each call, refreshed through the owner on a 401 or 30 seconds before expiry, and gave it fresh clients for its token calls (R10). `DemoSession` was Core's own `SessionOwner`. Dropped by the user, because it still put token knowledge in Foundations and Core.

## R4. Startup sequence and `CoreBootstrap`

- **Decision**: A host's `main` awaits `CoreBootstrap.run`, as its first statement, and hands it Flutter's `runApp`:

  ```dart
  Future<void> main() async {
    await CoreBootstrap.run(runApp, configuration: CoreConfiguration(…));
  }
  ```

  - `CoreBootstrap` is a class with a static `run` method. Dart can't await a constructor, and `runApp(…)` written as an argument would run before Core starts, so the host passes the `runApp` function itself.
  - Core calls that runner with the app it built, and again with the new app after a retry. A test passes `tester.pumpWidget`, and a host can wrap the app first: `(app) => runApp(Wrapper(child: app))`.
  - `run` returns a `CoreRuntime` once the runner has the first screen or the startup exception screen. It never throws. `CoreRuntime.dispose()` tears everything down.
  - Startup runs before the runner is called, so the native splash screen stays up until the first screen, with no deferred or blank frame.
- **Startup, in order**, inside Core's guarded zone (R18):
  1. **Guard.** Enter the zone, call `WidgetsFlutterBinding.ensureInitialized()` inside it, install the error hooks (R18), and build the console (R7). Bind the console to Core's defaults for the concerns the host left `null` (R29). The crash reporter in use exists from here on, so every uncaught error reaches it.
  2. **Check the configuration**, which needs no I/O. Core collects every problem into one `CoreStartupException` (FR-016):
     - stand-ins and stubs in production (FR-081);
     - missing environment values, and a base address that isn't an absolute http or https address (FR-013);
     - an authorization API header, two API headers with the same name, or a name that isn't a valid header name (FR-087);
     Then Core creates the attempt's injector and installs it as `Injector.I`, which fails with an `InjectorAlreadyInitializedException` while another bootstrap is live, and, with the example host type, runs the configuration's overrides against a staging injector ([R30](#r30-one-injector-injectori-locked-in-the-app-shell)).
  3. **Read the app information** (R17) and the stored collection choice, in parallel. The host's implementations started before `CoreBootstrap.run` (R29), so Core starts none. Every exception is reported, a failing `initialize` included (FR-064).
  4. **Act on the remaining configuration problems.** If step 2 found any, Core reports the `CoreStartupException` through crash reporting, then stops. A wiring mistake in a production build is reported too.
  5. **Check the install marker**, and delete earlier secure values on a fresh install (R15, FR-059).
  6. **Listen to the session stream**: create Core's session context, which starts signed out, and subscribe it to `sessionChanges` when the host gives one ([R28](#r28-session-input-and-core_kit)).
  7. **Build the shared services and the context factory.** Core's shared services go into `Injector.I` as unexported types: the request sender, the registry, and `CoreServices`, which groups the capabilities (R33); the factory reads them and the staged overrides (R30). The initialization order is the host's `microApps` order, unchanged. Every context's `session` is the same session context.
  8. **Run `ModularAppContainer.bootstrap`** with Core's communication and context factory (FR-008). The container's own checks are not repeated.
  9. **Close the registries** (FR-037). Check the sign-in path, as FR-084 requires: a route must be declared at it (`container.microAppIdOf`, or a host route), that route must not need sign-in (`container.requiresAuthentication`), and when any route needs sign-in, `signInPath` must be given.
  10. **Build the router and the app**, wait for the session's first state for up to 5 seconds ([R28](#r28-session-input-and-core_kit)), print the startup summary in non-release builds (FR-015), and pass the app to the runner.

  If any step fails, Core:

  - reports the exception through the crash reporter in use;
  - tears down what it built, including `container.dispose()` after step 8;
  - calls the host's `onStartupException`;
  - passes the startup exception screen to the runner (FR-017). Retry tears down and runs steps 2 to 10 again on a fresh runtime, in the same zone, then passes the new app to the runner.

  After `container.dispose()`, teardown also removes the attempt's injector from `Injector.I` and resets both of its get_it instances (R30).

  Teardown happens on `CoreRuntime.dispose()` or before a retry. It runs `container.dispose()` (reverse order; exceptions reported), then releases Core's own resources: the subscription to the session stream, the lifecycle listener, streams, the HTTP client, and the error hooks (R18). `CoreRuntime.dispose()` also disposes Core's own defaults and unbinds its console from them; the host's implementations stay the host's to dispose (R29). A new `CoreBootstrap.run` then starts from nothing (FR-019).

- **What runs outside the zone**: `run`'s arguments, such as the micro apps' constructors, are evaluated before Core's zone exists. They should do no work, because work belongs in `initialize`. The host also never calls `WidgetsFlutterBinding.ensureInitialized()` itself: a binding and a `runApp` in different zones is the zone mismatch Flutter reports in debug builds (R18). Starting a vendor SDK before `run` conflicts with this rule; see the open point in R29.
- **Slow initialization**: The spec sets no time limit, so Core sets none. In non-release builds, Core logs a warning naming the micro app whose `initialize` is still running after 10 seconds, so a hang shows up in the console instead of as a silent splash screen.
- **Hot restart**: `main` runs again, and Dart state starts over. The plugins tolerate being started again, and the host's implementations must too. The App Shell's Firebase ones do: `initializeApp` returns the default app that the platform already holds (R27).
- **Rationale**:
  - The user asked for the cross-cutting concerns to start as early as possible. They start right after a configuration check that takes no I/O. Before them, Core reads only the app information. The rest of storage, the session, the network, and every micro app come after them. The guarded zone and the error hooks are in place before any of that.
  - SC-013: the native splash stays until the first screen, with no blank frame.
  - FR-017: the exception screen and the retry stay in Core, because Core calls the runner itself.
  - FR-005: each `run` owns a runtime object, so two hosts in one process share nothing.
  - SC-002: an example's whole startup is one `CoreBootstrap.run` call.
  - Widget tests run the real startup by passing `tester.pumpWidget`.
- **Alternatives considered**:
  - A `CoreApp` widget that defers the first frame and starts Core in `initState`. Rejected: nothing could start before `runApp`, the host couldn't await startup, and the first-frame deferral is extra machinery.
  - A bootstrap that returns the app widget for the host's own `runApp`. Rejected: showing the exception screen, and the app after a retry, would need the host to call `runApp` again.
  - An awaited constructor, `await CoreBootstrap(…)`. Rejected: a Dart constructor can't be awaited unless the class implements `Future`, which neither the lints nor readers expect. A static method also follows the house rule for helpers.

## R5. Configuration, cross-cutting implementations, and per-capability replacement

> The four adapter contracts below are superseded by [R29](#r29-cross-cutting-implementations-are-foundations-implementations) (user, 2026-12-07): the configuration takes the Foundations contracts themselves. `CoreOverrides` and the rest of this decision still apply.

- **Decision**:
  - `CoreConfiguration` is an immutable value that holds everything FR-007 lists. Its shape is in [contracts/bootstrap.md](contracts/bootstrap.md).
  - It takes one optional parameter for each cross-cutting concern, typed by a public contract in `core` ([contracts/telemetry.md](contracts/telemetry.md)):
    - `analytics: CoreAnalyticsAdapter?`;
    - `crashReporting: CoreCrashReportingAdapter?`;
    - `logging: CoreLoggingAdapter?`;
    - `featureFlags: CoreFeatureFlagsAdapter?`.
  - **By default** (`null`), Core uses its console implementation of that concern, which prints and sends nothing. For feature flags, the default is an empty `CoreExampleFeatureFlags`, and an example that sets flag values in code passes `featureFlags: CoreExampleFeatureFlags({…})`.
  - The App Shell passes its own Firebase implementations, built in its repository (R27). Core's tests pass recording ones. Core never refers to a vendor.
  - Core prints each cross-cutting call itself and then hands it to the host's implementation, if any (R6, R7). The lines are therefore the same in every host, and no implementation prints them.
  - A silent concern (FR-014) is a silenced console topic with no implementation of the host's, so Core needs no silent classes.
  - `CoreOverrides` replaces any other single capability (FR-012): the API client, the general and secure backing stores, device permissions (the stand-in included), and app information, each with a custom instance. The session is replaced by connecting another stream of session states: the auth micro app's, an example's own, or a test's ([R28](#r28-session-input-and-core_kit)). *(Superseded on 2026-12-09 by [R30](#r30-one-injector-injectori-locked-in-the-app-shell): a micro app's example registers replacements in its `overrides` function, a `CoreInjectorOverrides`, and the App Shell can't replace them.)*
  - The startup summary names each capability's implementation, by the `description` each adapter gives.
  - The four contracts are named adapters: each one adapts a vendor SDK, such as Firebase, to Core, the way the host already picks a state adapter.
- **Rationale**:
  - The user decided on 2026-12-04 that the cross-cutting implementations live in the App Shell only, and that Core has parameters to use them.
  - An example's startup passes none. The App Shell's passes four, plus their imports (SC-001). Replacing one capability changes one entry (SC-010).
  - The contracts are Core's own, not Foundations' `Analytics`, `CrashReporter`, `AppLogger`, and `FeatureFlags`. Those serve one micro app each, while an adapter serves every micro app, and needs what only Core knows: the calling micro app's id, the route, uncaught errors, breadcrumbs, the collection choice, and a start step.
  - The default has a cost: an App Shell that forgot to pass its crash reporting would send no crash reports. The startup summary warns when production runs without the host's analytics or crash reporting (FR-015), and the App Shell's own tests check what it passes.
- **Alternatives considered**:
  - A preset that bundles the four adapters (`CorePreset`), with an App Shell preset in a `core_firebase` package. Planned earlier on 2026-12-04, then dropped by the user's decision (R2).
  - Naming the contracts `…Engine`. Rejected by the user on 2026-12-04: the word suggests a Flutter engine.
  - Foundations' contracts as the parameters' types. Rejected for the reason above.
  - A `CoreOverride<T>` wrapper with console, silent, and custom choices. Rejected: with nullable parameters and silenced topics, console and silent need no wrapper.
  - A service locator. Rejected by FR-005.

## R6. Per-micro-app facades over shared services

- **Decision**:
  - Every `MicroAppContext` field is a thin facade bound to the micro app's id. Each facade delegates to one service per capability, shared by all micro apps.
  - Facades for the host (id `null`) serve host endpoints, stubs, and Core's own work.
  - The facades give diagnostics and crash reports the caller's identity (FR-020, FR-038).
  - The stores and the crash reporter add the per-micro-app rules on top: declared keys only (FR-059), and the micro app's id on every report (FR-067).
  - For a cross-cutting concern, the micro app's wrapper adds `micro_app_id` and hands the call to the one implementation in use, the host's or Core's default, (R29).
- **Rationale**: FR-009 shares the state (registries, session, cache), but only a facade per micro app can name the caller.
- **Alternatives considered**:
  - Zone values that carry the caller. Rejected: callbacks and providers run in their caller's zone, so attribution would be wrong across micro apps.
  - One shared instance. Rejected: it can't say which micro app called.

## R7. Console output: one sink, one record per event (amended by R31)

- **Decision**:
  - Each bootstrap prints through one sink. By default the sink is `debugPrint`, and tests can replace it with `CoreConsoleOptions.printer`.
  - An event prints as one record: one line, plus indented continuation lines for stack frames. The format is in [contracts/console-lines.md](contracts/console-lines.md).
  - In a release build of the production environment, the sink is off, whatever implementations the host passes (FR-029). In every other build, Core prints its lines in every host, the App Shell included, and a host silences the topics it doesn't want (FR-028).
  - The guarded zone's `print` hook (R18) sees every `print` and `debugPrint` call made inside Core's zone, by Core, a library, or a micro app:
    - in a release build of the production environment, it drops them all, so no Dart code inside the zone writes to the device log (FR-029);
    - in other builds, it passes them through unchanged, and Core's tests use it to catch any line that isn't Core's (SC-004).
- **Printing that Core turns off**, verified earlier (FR-085):

  | Library | Prints by itself | What Core does |
  |---------|------------------|----------------|
  | `dio` | Nothing by default. Its `LogInterceptor` prints every request and response, with the authorization header unmasked. | Never adds `LogInterceptor`. Core's own request sender prints each call (R9). |
  | `go_router` | Its route diagnostics when `debugLogDiagnostics` is true (default false). | Sets `debugLogDiagnostics: false` explicitly. |
  | The Flutter runtime | "Unhandled Exception" for uncaught asynchronous errors, unless `PlatformDispatcher.onError` returns true. | Returns true once the error is recorded. |
  | The framework | Its report of a framework error, also in release builds. | Keeps it, except in a release build of the production environment (FR-085, FR-029). |

  Vendor SDKs live in the host's own implementations, so what they print is the host's to turn off (the spec's edge case "A host's own implementation"). R27 lists what the App Shell turns off in Crashlytics.

- **Rationale**: `debugPrint` reaches both the `flutter run` terminal and an IDE's debug console, once. `dart:developer`'s `log` reaches only the IDE's logging view, so using both would print twice in an IDE.
- **Alternatives considered**:
  - `dart:developer` `log`. Rejected: nothing shows in the terminal.
  - `package:logging`. Rejected: its root logger is global.
  - Keeping dio's `LogInterceptor` with a filter. Rejected: its lines don't follow Core's format, and it prints the authorization header unless every caller remembers to filter it.

## R8. Credential masking and quoted-input removal

- **Decision**:
  - Two classes with static methods, `CoreCredentialMasker` and `CoreQuotedInputScrubber`, apply the same rules to everything that leaves Core: console lines, log entries, crash reports, breadcrumbs, traces, and the startup exception screen's error text.
  - **Masking** (FR-025, FR-029, FR-058, FR-087). Values become `***`:
    - headers: `Authorization`, `Proxy-Authorization`, `Cookie`, `Set-Cookie`, and every API header name;
    - body fields, by case-insensitive name: `password`, `passcode`, `pin`, `otp`, `secret`, `client_secret`, `token`, `access_token`, `refresh_token`, `id_token`, `code_verifier`, and `assertion`. The host can extend the list. Masking reaches into nested maps and lists, and into form-encoded bodies;
    - any string value shaped like a JWT (three base64url segments), as a safety net;
    - every body of a call to a path the host marks as sensitive, which isn't printed at all.
  - **Quoted-input removal** (FR-068):
    - a `FormatException` keeps its type and message, and loses its `source` and `offset`;
    - an `ArgumentError` loses its `invalidValue`.

    The scrubbed text is what gets printed and handed over. The crash reporting implementation receives a `CoreScrubbedErrorException`, an internal exception whose `toString` is the scrubbed text, starting with the original error's type name, with the original stack trace.
- **Rationale**: SC-006 audits that no token appears anywhere. One implementation keeps the console and the host's implementations consistent.
- **Alternatives considered**: Masking only the headers. Rejected: bodies can carry passwords and tokens, for example when a micro app talks to an identity provider.

## R9. HTTP transport and the API request sender

- **Decision**:
  - `dio` **5.11.1** carries the calls, as a bare transport with no interceptors. Core's own request sender does the rest (full rules in [contracts/api-client.md](contracts/api-client.md)):
    1. **Validate** the request (path, headers, JSON-encodable body), or return `invalidRequest`.
    2. **Resolve the address**: the base address's path, then the request's path.
    3. **Set the headers**: the request's, then the API headers (R12).
    4. **Interceptors**: the host's API interceptors, in list order. They can add or replace headers, the auth micro app's `Authorization` included, or stop the call with an `ApiException` ([R28](#r28-session-input-and-core_kit)). Core adds no token itself.
    5. **Send**, with a timer for the whole call and a `CancelToken` (FR-052).
    6. **Classify** the outcome into exactly one `ApiExceptionType` (FR-051).
    7. **Print** the request and outcome lines (R7).
    8. **On a 401**, return `unauthorized`, with no refresh and no resend.
  - Response decoding:
    - JSON content is decoded;
    - text stays a `String`;
    - an empty body is `null`;
    - content that fails to decode is `invalidResponse`.
  - A request whose `Content-Type` is `application/x-www-form-urlencoded` sends its map form-encoded, which OAuth token endpoints need.
- **Rationale**: Core's own request sender prints each call once, and runs the host's API interceptors itself, so authenticated calls need no dio interceptors ([R28](#r28-session-input-and-core_kit)).
- **Alternatives considered**:
  - `package:http`. Rejected: cancellation, total timeouts, and certificate classification would all be manual.
  - dio interceptors for authentication. Rejected earlier, when Core refreshed tokens: they queue every request during a refresh. Core now refreshes nothing ([R28](#r28-session-input-and-core_kit)).

## R10. Fresh clients (superseded by R28)

- **Status**: superseded on 2026-12-06 by [R28](#r28-session-input-and-core_kit). Core gives no fresh clients: the auth micro app makes its own token calls. History: a `FreshApiClientFactory` that Core attached to the session owner returned an `ApiClient` backed by a new `Dio` per call, without the token, the expiry check, the refresh, and the retry, keeping the API headers, the timeout, the classification, and masked console lines marked `(fresh client)`.

## R11. The session service (superseded by R28)

- **Status**: superseded on 2026-12-06 by [R28](#r28-session-input-and-core_kit). Core keeps no tokens and refreshes nothing. History: Core read the session owner's access token before each call and asked the owner to refresh it on a 401, or before a call when the known expiry was less than 30 seconds away, one refresh at a time; it initialized the owner's micro app first, and asked for no refresh before it had initialized.
- **Still holds**: the pseudonymous id (FR-057) is `UserIdentity.userId`, unchanged. Foundations documents it as opaque and safe for this use, and support can search crash reports by it. Core sets no analytics user id, because Foundations' `Analytics` has none. Token expiries and the device clock are the auth micro app's concern.

## R12. API headers

- **Decision**:
  - The host lists `CoreApiHeader(name: …, value: (method, address) async => …, timeLimit: const Duration(seconds: 2))` in `CoreConfiguration.apiHeaders`.
  - Before every call, Core awaits each provider within its time limit:
    - a `null` answer leaves the header out;
    - an exception or a timeout skips the header and logs a warning that names it, never its value.
  - An API header replaces any header of the same name. `Authorization`, which is reserved for API interceptors such as the auth micro app's ([R28](#r28-session-input-and-core_kit)), or two headers with one name, is a startup problem (R4). Console lines show API headers by name, with their values masked.
- **Rationale**: FR-087 and SC-024. Tools such as Incognia compute a token per call.
- **Alternatives considered**: Fixed header values set at startup. Rejected: such tools change the value per call.

## R13. Router and navigator

- **Decision**:
  - `go_router` **18.1.5**, built from `container.routes`, the host's first (FR-040).
  - Core starts from Foundations' example host (`ExampleGoRoutes.fromNodes`, `ExampleNavigator`, `ExampleSignInGuard`), moves that code into Core, and passes the behaviors in Foundations' reference router tests (FR-049, SC-008).
  - **Pages**: each route builds a `MaterialPage`, with `fullscreenDialog` set from the route's presentation (FR-042). Path and query parameters are merged, and the body comes from `state.extra`; a deep link has none (FR-041).
  - **Groups**: a route group becomes a `ShellRoute`. The micro app's group builder can place a `StateScope.group`, so the group's state lives and ends with the group (FR-043).
  - **Guard**: a top-level `redirect`, with `refreshListenable` bound to the session's changes.
    - It remembers the requested location, in memory and not in the URL, only when it sends a signed-out user from a guarded route to sign-in (FR-044). After sign-in, it goes there, unless `returnToRequestedLocation` is false.
    - When the session ends on a guarded route, it remembers nothing, so sign-in lands on the initial location (FR-045). A sign-out or a switch to another user drops any location it remembered (FR-056).
    - It sends signed-out users to the configuration's `signInPath` ([R28](#r28-session-input-and-core_kit)).
    - Leaving sign-in pops the redirected push, which completes with `RouteCancelled`.
  - **Not-found screen**: `errorBuilder` shows the host's required not-found screen; Core has none of its own (FR-047, R22).
  - **Navigator** (FR-046): reads the stack from `routerDelegate.currentConfiguration`, and completes with `RouteCancelled` the opener of every screen that `go`, `replace`, or `popUntil` closes.
  - **Diagnostics**: route changes update the crash context (R18) and print navigation lines (FR-027).
- **Rationale**: Foundations' route contract and reference adapter already assume `go_router` (spec assumption "Router and state adapter").
- **Alternatives considered**:
  - A hand-written Navigator 2.0 router. Rejected: much more code.
  - `auto_route`. Rejected: it needs code generation, which micro apps can't run on Core's behalf.

## R14. Inter-module communication and stubs

- **Decision**:
  - **Registries**: one per endpoint type, keyed by address, behind per-micro-app facades (R6).
  - **Owners**: after `bootstrap`, Core maps each address to its owner, from `container.endpointsByMicroApp` and `container.hostEndpoints`.
  - **Dispatch** (FR-032): 404, then 400, then the provider. A provider that throws gives the caller 500, and the original error goes to the owner's crash reporter, with the address and no values (FR-033).
  - **Closing** (FR-037): when `bootstrap` returns, the registries close. A later `register` or `registerWidget` throws `CoreEndpointRegistrationClosedException(url, type)`, which `core` exports.
  - **Traces** (FR-036): a call with a `traceName` records the name, the duration, and the status. The trace prints within the call's line, and becomes a breadcrumb (R21).
  - **Payload check** (FR-039): in debug builds, a provider's data that fails `InterModuleValidator.isValidPayload` is reported as `CoreInvalidEndpointPayloadException(url)` through the owner's crash reporter. The data passes on unchanged.
  - **Conformance**: Core's tests run cases C01–C17, each on a fresh instance (FR-035, SC-007).
  - **Stubs** (FR-030):
    - `CoreInterModuleStubDataEndpoint` and `CoreInterModuleStubWidgetEndpoint`, both of the sealed `CoreInterModuleStubEndpoint`, implement Foundations' provider interfaces, with a fixed answer or one computed from the parameters;
    - the host lists them in `CoreConfiguration.stubs`, and Core registers them as host endpoints, so the dispatch rules and `DuplicateEndpointException` apply unchanged;
    - their lines are marked `(stub)`, and production refuses them (FR-081).
- **Rationale**: FR-030–FR-039, SC-007, SC-011.

## R15. Storage and the reinstall wipe

- **Decision**:
  - **General store**: `shared_preferences` **2.5.6**, through `SharedPreferencesAsync`, which keeps no cache to go stale.
  - **Secure store**: `flutter_secure_storage` **11.2.0**:
    - iOS uses `KeychainAccessibility.first_unlock_this_device`, so items never move to another device;
    - Android sets `resetOnError: true`, so a store restored from a backup that can't be decrypted is cleared instead of failing.
  - **Per-micro-app stores**: Core wraps both stores for each micro app. An undeclared key fails with `undeclaredKey` and changes nothing (FR-059). Platform exceptions map onto Foundations' types:
    - a missing plugin or an unsupported platform is `unavailable`;
    - other exceptions are `unreadable`, `unwritable`, or `undeletable`.
  - **Core's own keys**, declared as host stored keys so no micro app can claim them (FR-010):
    - `core.install_id` (general and secure).

    Core declares **no key for cached flag values**: keeping flag values between runs is the feature flags implementation's job (FR-071). Remote Config, in the App Shell, keeps its activated values on the device (R27).
  - **Reinstall** (FR-059, SC-026): on each startup, before any micro app initializes, and so before the auth micro app restores the session, Core compares `core.install_id` in both stores. When the general store has no id, or the two ids differ, Core deletes every secure value and writes a new id to both stores. This covers:
    - iOS reinstalls, where the keychain outlives the app but the user defaults don't;
    - Android reinstalls with Auto Backup, where the restored secure data can't be decrypted, or is excluded from backup by the App Shell's settings (R27);
    - restores onto another device, where `…ThisDeviceOnly` keychain items don't arrive.
  - **Accepted case**: restoring an encrypted iOS backup onto the **same** device brings back both the id and the keychain items, so the session survives. Telling that case apart would need a marker excluded from backups, which needs platform code, and Core has none (R1). The user accepted this case on 2026-12-04, and FR-059 states it.
- **Rationale**: Both plugins are maintained by the Flutter community, and both have in-memory test doubles (R24).
- **Alternatives considered**:
  - A first-run flag in the keychain. Rejected: it outlives the app on iOS, which is the opposite of what is needed.
  - The `Caches` folder for the marker. Rejected: iOS may purge it when space runs low, which would sign users out at random.

## R16. Device permissions

- **Decision**:
  - `permission_handler` **13.0.2**, plus `geolocator` **14.1.2** for location accuracy and service status, as Foundations' documentation promises.
  - Core maps the sealed `DevicePermission` with an **exhaustive `switch` with no default branch**, so a variant that a later Foundations release adds breaks Core's build, not the app (FR-060).
  - An explicit table of what each platform supports returns `unsupported` everywhere else. The table is in [contracts/device-and-storage.md](contracts/device-and-storage.md).
  - Behaviors:
    - `status` never prompts;
    - location asks for while-in-use access before `always`;
    - precise and approximate location come from geolocator's `getLocationAccuracy` and `requestTemporaryFullAccuracy(purposeKey:)`;
    - service status covers location, Bluetooth, and phone;
    - `openAppSettings` is the plugin's.
  - `DevicePermissionsStandIn` answers from host-given functions, prints marked `(stand-in)`, and production refuses it (FR-061, FR-081).
  - The `main` branch of `permission_handler` has `accessLocalNetwork`. If 13.0.2 lacks it, `LocalNetworkDevicePermission` reports `unsupported` until a release adds it. Implementation checks which.
- **Rationale**: FR-060 and FR-061. Foundations' documentation already names these plugins.

## R17. App information

- **Decision**: `package_info_plus` **10.2.2** gives the app's name, version, and build number, read once in startup step 3, before the cross-cutting implementations start, because their start context carries it. The environment comes from the configuration (FR-062). If the platform can't answer, the fields are empty strings, and Core logs a warning.
- **Rationale**: It's the standard plugin, with `PackageInfo.setMockInitialValues` for tests.

## R18. Error capture and crash report context

> Updated by [R29](#r29-cross-cutting-implementations-are-foundations-implementations): Core hands every uncaught error to the crash reporter's `recordError` with reason `uncaught` and the route in the context. `recordUncaught`, `setScreen`, the error sources, and the in-memory wait before crash reporting starts are gone, because the crash reporter exists before startup. The zone, the hooks, and their rules stay.

- **Decision**:
  - **Guarded zone**: `CoreBootstrap.run` creates one `runZonedGuarded` zone before anything else, and runs the whole startup and the runner inside it (R4). Every callback that starts there runs in that zone, the micro apps' included. The zone adds two things the hooks below don't give:
    - its error handler takes an uncaught error from any of that code, from the first line of startup, and records it through the same path as `PlatformDispatcher.onError`;
    - its `print` hook sees every `print` and `debugPrint` call, so Core decides what reaches the console (R7).
  - **Hooks**, kept alongside the zone, because it can't see everything:
    - framework errors (build, layout, paint, gestures) are caught by the framework and reach `FlutterError.onError`, not the zone;
    - a callback registered outside the zone reports through `PlatformDispatcher.instance.onError`;
    - errors of the isolate itself reach an isolate error listener.

    Each bootstrap saves the current `FlutterError.onError` and `PlatformDispatcher.instance.onError`, installs its own, and adds the isolate listener. At teardown, a runtime whose handlers are still installed puts the saved ones back. If a newer runtime replaced them, it turns its own into pass-throughs to the handlers it saved instead. Either way, runtimes can be disposed in any order, and Flutter's original handlers are back once all of them are gone. When two hosts run in one process, the newest one captures uncaught errors. Flutter's error hooks are process-wide, so this is the only global that Core touches, and only for the bootstrap's lifetime (see the plan's Complexity Tracking).
  - **Zone rules**:
    - Core initializes the binding inside its zone and calls the runner there, so Flutter's zone check passes. A host that calls `WidgetsFlutterBinding.ensureInitialized()` before `run` causes a zone mismatch, which Flutter reports in debug builds; the README says not to.
    - An error doesn't cross a guarded zone's boundary, so `run` completes its future through a completer created outside the zone.
  - **Verified** (scratch tests with Flutter 3.47.9, 2026-12-04):
    - a zone's `print` hook receives both `print` and `debugPrint`;
    - an asynchronous error inside `runZonedGuarded` reaches the zone's handler;
    - a build error inside the zone reaches `FlutterError.onError`, not the zone's handler.
  - **Sources**:
    - Flutter's "Handling errors in Flutter" uses `FlutterError.onError` and `PlatformDispatcher.instance.onError`, and doesn't mention zones.
    - FlutterFire's Crashlytics guide adds an isolate error listener, and doesn't mention `runZonedGuarded` either.
    - Sentry's Flutter SDK creates a zone only on the web, and fixes the zone mismatch there by running `ensureInitialized` and the app in the same zone.
    - `BindingBase.debugZoneErrorsAreFatal` defaults to false: Flutter reports a mismatch rather than throwing.
  - **Framework errors**:
    - Core calls `FlutterError.presentError`, except in a production release build;
    - hands it to crash reporting as an uncaught error from the `framework` source, which an implementation records as fatal;
    - prints the short crash line (FR-022).
  - **Asynchronous errors**: the zone's handler and `PlatformDispatcher.onError` record them as fatal. `PlatformDispatcher.onError` returns `true`.
  - **Isolate errors**: the isolate listener takes the errors that arrive outside the zone and `PlatformDispatcher`. Core remembers recently recorded error objects, so an error that reaches two of these paths is reported once.
  - **Before crash reporting starts** (R4, steps 1 and 2): an uncaught error prints its crash line at once and waits in memory, then is recorded when crash reporting starts.
  - **Native crashes and hangs**: the host's crash reporting implementation captures them where its vendor offers it. Crashlytics, in the App Shell, captures native crashes on both platforms and app-not-responding events on Android (R27). Core adds no detector (FR-065).
  - **Context** (FR-066): on every route change, Core resolves `fullPath` and `container.microAppIdOf(fullPath)` and hands them to the crash reporting implementation through `setScreen`, so it can attach them to the reports its vendor captures by itself, native crashes and hangs included (R27).
  - **Per-report details** (FR-067):
    - the reporting micro app's id, the reason, and the context travel with that one `recordError` call, never as state that would stick to later reports;
    - a `null` stack trace becomes `StackTrace.current`, captured where the micro app called, with Core's own frames trimmed, so reports from different places stay apart.
  - **User identifier** (FR-057): only Core sets it. A micro app's call to `setUserIdentifier` is ignored, with a warning in debug builds, because Foundations documents that micro apps never call it.
- **Rationale**: FR-064–FR-068, SC-012, and the Core handoff, section 8. The zone guards startup from its first line, as the user asked, and its `print` hook gives FR-029 and FR-085 a check on what reaches the console.
- **Alternatives considered**:
  - The hooks alone, as the Flutter and FlutterFire guides show. Rejected: they catch the same asynchronous errors, but they can't see `print`, so a library's or micro app's line would still reach the device log in production.
  - The zone alone. Rejected: framework errors never reach it.

## R19. The collection switch and consent

> *Superseded on 2026-12-09*: Core has no collection switch. The App Shell applies consent inside its own implementations, which collect nothing until the user answers and stop when the user withdraws consent (spec FR-069, removed). The decision below is kept as a record, and as input for the App Shell's feature.

> Updated by [R29](#r29-cross-cutting-implementations-are-foundations-implementations): Core no longer tells the implementations the choice (no start context, no `applyCollectionChoice`). It gates the micro apps' calls to the host's analytics and crash reporting, closed until the first choice and while collection is off, and the App Shell turns its vendor's collection on and off next to its call to `set`. Console records of Core's defaults print whatever the choice.

- **Decision**:
  - The App Shell creates a `CoreCollectionSwitch`, passes it in the configuration, and calls `set(enabled: …)` from its consent screen.
  - The choice is stored under `core.collection_choice`. Core reads it in startup step 3 and gives it to the implementations in their start context. A stored choice that can't be read counts as undecided, so analytics is dropped and crash reports wait on the device.
  - What Core did in each state:

    | State | Analytics events and screen views | Crash reports | What the implementations are told |
    |-------|-----------------------------------|---------------|-----------------------------------|
    | undecided (default) | Printed, never handed over | Printed and handed over; the implementation keeps them unsent on the device | `collectionChoice: null` at start |
    | on | Printed and handed over | Printed and handed over | `collectionChoice: true` at start; `applyCollectionChoice(enabled: true, firstChoice: …)` on a change |
    | off | Printed, never handed over | Printed, never handed over | `collectionChoice: false` at start; `applyCollectionChoice(enabled: false, firstChoice: …)` on a change |

  - `set` stores the choice, then awaits both implementations' `applyCollectionChoice` before it completes (SC-017).
  - What an implementation must do with each call is in the contract. The Firebase calls that do it in the App Shell are in R27.
  - Console lines print whatever the switch's state (FR-069).
- **Rationale**: Core holds back what it can see, the analytics calls that micro apps make in Dart. The implementation holds back what only its vendor sees: native crash reports, unsent reports, and automatic collection. Recording implementations prove Core's side in Core's tests (SC-017), and the App Shell's feature proves the vendor's side.
- **Alternatives considered**:
  - Leaving all of it to the implementations. Rejected: every host implementation would repeat the same rules, and Core's tests couldn't prove that analytics events are dropped.
  - Core holding crash reports from before the first choice in its own storage. Rejected: native crashes never reach Dart, so the vendor has to hold reports anyway, and two queues would disagree.

## R20. Feature flags

> Updated by [R29](#r29-cross-cutting-implementations-are-foundations-implementations): the implementation is a Foundations `FeatureFlags`, whose `valueOf` returns a value, never `null`. The fallback line, the change lines, and `onForeground` belong to the implementation: `CoreExampleFeatureFlags` prints them, and the App Shell's Remote Config implementation fetches on its own schedule.

- **Decision**:
  - **Reads**: a micro app's `valueOf(flag)` asks the implementation for the flag (`T? valueOf<T>(FeatureFlag<T> flag)`, which is synchronous), returns its value, and falls back to the flag's default when the implementation has none or can't give the flag's type. The fallback prints once per flag (FR-024). Reads never wait (FR-071).
  - **Changes**: Core listens to the implementation's `changes` stream and notifies micro app listeners. It calls the implementation's `onForeground` on each return to the foreground.
  - **Default**: `CoreExampleFeatureFlags({key: value})`, in `core`. `set(key, value)` and `remove(key)` notify listeners and print the old and new values.
  - **App Shell**: its Remote Config implementation (R27).
- **Rationale**: FR-024, FR-071, US7 scenario 7. Core keeps the fallback and its line, so a mistyped key prints the same way whatever implementation answers.

## R21. Logging and breadcrumbs

> Superseded by [R29](#r29-cross-cutting-implementations-are-foundations-implementations): Core routes no breadcrumbs. Entries go to the logger in use, and an App Shell that wants breadcrumbs adds them in its own logger, for example by calling Crashlytics' `log`.

- **Decision**:
  - Every entry prints from the minimum level up (FR-023), and goes to the host's logging implementation, if any, at every level.
  - Entries at info level and above, and traced inter-module calls (name, duration, and status only), go to the crash reporting implementation's `addBreadcrumb`, masked and scrubbed (R8, FR-070). Core's console crash reporting ignores them, because a crash line doesn't repeat entries that already printed (FR-085).
- **Rationale**: A crash report is most useful with the steps that led to it, and vendors such as Crashlytics attach recent messages to each report (R27). Core routes the breadcrumbs, so every host implementation gets the same ones.

## R22. Localization of Core's screens

- **Decision** (user, 2026-12-07): Core has no texts, translation files, or default screens.
  - The host gives the not-found and startup exception screens as required builders (`notFoundBuilder`, `startupExceptionBuilder`), and translates their texts in its own localization delegates. The App Shell holds them; each micro app example gives its own small ones.
  - On a failed startup, Core passes the runner an app that holds only the host's exception screen, with the host's delegates, supported locales, themes, and brand. It gives the screen the error's scrubbed details outside release builds, `null` in a release build, and a retry action.
  - Core adds Flutter's Material, Cupertino, and Widgets delegates after the container's. `supportedLocales` comes from the configuration, `[Locale('en')]` by default.
- **Rationale**: every word the user reads belongs to the host, which owns the product's tone and languages. Core gives the tools: the builders, the retry, the details rule, and the theme and brand around them (spec assumption "Texts").
- **Superseded design** (2026-12-04 to 2026-12-07): Core's own screens, with English texts in an ARB file generated into `CoreLocalizations`, which a host could translate or replace. Rejected: the texts belong in the App Shell.

## R23. State management

- **Decision**:
  - The root `StateScope(adapter: configuration.stateAdapter)` sits above `MaterialApp.router` (FR-018).
  - Foundations moves to `switchable_state` **0.2.0**, still pinned exactly, in release 0.5.0, which adds no session types ([R28](#r28-session-input-and-core_kit), FR-088). Its development adapters and its example's adapter move to `^0.2.0`, and its pin test expects 0.2.0.
  - Core's tests run the `switchable_state_test` **0.2.0** suite against `switchable_state_riverpod` and `switchable_state_bloc` **0.2.x** (FR-073, SC-014). The App Shell feature adds its chosen adapter to that list if it's another one.
  - What 0.2.0 changes, from its changelog:
    - `StateStore` gains `isClosed` and `listen`, and the type parameters lose their `extends Object` bound, so snapshots can be nullable;
    - `replace` ignores a snapshot equal to the current one, the first write included;
    - it adds `StateListener`, `asListenable()`, `StateObserver`, `StateFamily`, `StateRegistry.reset`, `StateScope.maybeOf`, and `StateScope.inherit`, plus fixes.

    Only adapter authors must change code. Micro apps keep compiling, because the changes widen types and add members.
  - The migration notes in Foundations' changelog: hosts use 0.2 adapters; a custom adapter implements `isClosed` and `listen` and passes `switchable_state_test` 0.2; a micro app that relied on a rebuild after writing an equal snapshot no longer gets one.
- **Verified** (2026-12-04, Flutter 3.47.9, in a scratch copy of Foundations with only the version constraints changed):
  - `flutter analyze` reports no issues;
  - 253 of Foundations' 254 tests pass. The last one checks that the pin is exactly 0.1.0, and the release updates it;
  - the example's 67 tests pass;
  - the 0.2.0 conformance suite passes on the Cubit and Riverpod 0.2.0 adapters (68 tests);
  - `design_system` doesn't depend on `switchable_state`, so it needs no release.
- **Rationale**:
  - The user chose 0.2.0 on 2026-12-04.
  - FR-073 requires the adapters to accept the version Foundations pins, and every 0.2 adapter requires `^0.2.0`.
  - The App Shell and the micro app examples aren't built yet, so adopting it now means no host ever migrates.
- **Alternatives considered**: Staying on 0.1.0 until a later Foundations release. Rejected by the user's choice, and it would make the first hosts migrate soon after they're built.

## R24. Test strategy

- **Decision**:
  - `flutter test`, with every test in Gherkin form (CLAUDE.md).
  - **API client**: runs against an in-process `HttpServer` on the loopback address, so the real request sender over dio, headers, timeouts, and 401 outcomes run without mocks.
  - **Session**: each test drives Core's session context with its own `StreamController<SessionState>`, which stands in for the auth micro app. It is a test input, not a mocked backend (FR-079).
  - **Plugins**: replaced through their platform interfaces:
    - `InMemorySharedPreferencesAsync`;
    - `FlutterSecureStorage.setMockInitialValues`;
    - `PackageInfo.setMockInitialValues`;
    - fakes of the `permission_handler` and `geolocator` platforms.
  - **Cross-cutting implementations**: recording implementations of the four contracts, in `test/support/`, stand in for the App Shell's (FR-077). No Firebase is involved.
  - **Time**: `fake_async` and `package:clock` drive timeouts, the 5-second wait for the first session state, and the 10-second initialization warning.
  - **Console**: Core's records are captured through the internal startup's console sink, the defaults' records through an internal zone key, and their calls through the defaults' streams (R31). Any other line printed inside Core's zone reaches the zone's `print` hook, so a line that a library prints by itself is detected (SC-004).
  - **Uncaught errors**: inside Core's zone, an uncaught error goes to Core's handler instead of failing the test, so tests assert on the recorded reports and records.
  - **Sample hosts**: `test/sample_hosts/` starts the sample micro apps from `test/support/` with Core's console implementations, and again with recording implementations (FR-077). The sample startups are functions that take the runner, so the tests pass `tester.pumpWidget`.
  - **On a device**: Core has no app of its own, so the first host that adopts Core runs these checks in its own feature: secure storage and permissions on a device, the startup-time measurement (SC-013), a production release build that prints nothing (SC-016), deep link schemes, and the manual reinstall check (SC-026). Core's tests cover the logic behind each one with platform fakes, the release flag, and deep link URIs given to the router.
- **Rationale**: FR-075 lists every behavior to test. A loopback server tests the transport, not a mock of it. Without an example app, the device checks belong where Core first runs as an app.

## R25. Quality tooling, documentation, and releases

- **Decision**:
  - Each package has an `analysis_options.yaml` like Foundations': strict casts, inference, and raw types, plus `public_member_api_docs`, `comment_references`, `always_declare_return_types`, `prefer_final_fields`, and `avoid_dynamic_calls`.
  - Every public declaration follows the house dartdoc style (CLAUDE.md). `flutter analyze` and `dart doc --dry-run` report 0 issues (FR-074, SC-015).
  - Semantic versioning, with a `CHANGELOG.md` and git tags `vX.Y.Z`, starting at `v0.1.0`. Each release names the Foundations release it implements. Moving to a breaking Foundations release makes the Core release breaking (FR-002, FR-076).
  - The README documents:
    - how a host passes its own cross-cutting implementations, and the contract each one follows (FR-072);
    - that a host never calls `WidgetsFlutterBinding.ensureInitialized()` itself (R18);
    - the library printing that Core turns off (R7).

    Firebase's platform settings and release pipeline belong to the App Shell's feature (R27).
- **Rationale**: The same gates as Foundations, so Core reads and behaves like the rest of the modular app.

## R26. Items deferred from clarification

- **The device clock against token expiries**: resolved in R11, and since 2026-12-06 the auth micro app's concern ([R28](#r28-session-input-and-core_kit)).
- **An initialization step that never finishes**: there's no time limit; a warning after 10 seconds in non-release builds (R4).
- **An analytics user id**: Core sets none, because Foundations' `Analytics` has no such field, and FR-057 limits the user identifier to crash reporting (R11).

## R27. Guidance for the App Shell's Firebase implementations

This feature doesn't build them: the user decided on 2026-12-04 that the cross-cutting implementations live in the App Shell only. Since [R29](#r29-cross-cutting-implementations-are-foundations-implementations) (2026-12-07) they implement the Foundations contracts, so the App Shell starts them before `CoreBootstrap.run`, reads the micro app from `micro_app_id`, adds its own breadcrumbs and screen keys, and applies each consent change to the SDKs itself; the vendor calls below still apply, triggered by the App Shell instead of Core. What was researched for them is kept here for the App Shell's feature, which decides and verifies it. Versions are the latest on pub.dev as of 2026-12-04.

- **Packages**, declared by the App Shell only: `firebase_core` ^5.2.0, `firebase_analytics` ^13.1.0, `firebase_crashlytics` ^6.1.0, and `firebase_remote_config` ^7.1.0.
- **Start**: `Firebase.initializeApp(options: firebaseOptions[environment])`, with one Firebase project per environment. Core starts crash reporting first, so its `start` initializes Firebase, and the other three wait on that same future. After a hot restart, `initializeApp` returns the default app that the platform already holds.
- **Analytics**: `logEvent(name, parameters)` and `logScreenView(screenName, parameters)`.
- **Crash reporting**:
  - `recordError(scrubbed, stack, reason:, information: ['micro_app: <id>', 'key: value'…], fatal: false, printDetails: false)` for handled errors, and `fatal: true` for uncaught ones. Per-report values go in `reason` and `information`, never in custom keys, which stick to later reports.
  - `printDetails: false` on every call, because its default, `kDebugMode`, prints each error again next to Core's crash line. Never `recordFlutterError` or `recordFlutterFatalError`, which present the framework's report a second time.
  - `setScreen` sets the custom keys `route` and `micro_app`, so native crashes, and app-not-responding events on Android, carry them.
  - `setUserIdentifier(id ?? '')`, and `log(message)` for each breadcrumb. Crashlytics attaches its recent `log` messages to each report.
- **Consent**, the vendor calls for each change of the user's choice, made by the App Shell's implementations (R19, superseded):

  | From | Event | Vendor calls | To |
  |------|-------|--------------|----|
  | undecided (default) | start | None. Analytics is off, and Crashlytics keeps reports unsent on the device. | undecided |
  | undecided | first choice: on | `setAnalyticsCollectionEnabled(true)`, `setCrashlyticsCollectionEnabled(true)`, `sendUnsentReports()` | on |
  | undecided | first choice: off | `deleteUnsentReports()` | off |
  | on | off | `setAnalyticsCollectionEnabled(false)`, `setCrashlyticsCollectionEnabled(false)`, `resetAnalyticsData()`, `deleteUnsentReports()` | off |
  | off | on | `deleteUnsentReports()` (drops what was recorded while off), then enable both | on |
  | off | start | `deleteUnsentReports()` | off |

  Crashlytics' opt-in reporting (`checkForUnsentReports`, `sendUnsentReports`, `deleteUnsentReports`) is exactly the "wait for the first choice" behavior, and both SDKs keep their collection setting between runs. Google Analytics consent mode alone isn't enough, because it still sends cookieless pings.
- **Platform settings**, so the native SDKs collect nothing before Dart runs and the App Shell applies the choice:
  - Android manifest metadata: `firebase_analytics_collection_enabled=false`, `firebase_crashlytics_collection_enabled=false`, and `google_analytics_automatic_screen_reporting_enabled=false`;
  - iOS `Info.plist`: `FIREBASE_ANALYTICS_COLLECTION_ENABLED=NO`, `FirebaseCrashlyticsCollectionEnabled=NO`, and `FirebaseAutomaticScreenReportingEnabled=NO`;
  - Android backup rules that exclude `flutter_secure_storage`'s data (R15).
- **Remote Config**:
  - `start` runs `ensureInitialized()`, which loads the values activated in the previous run, so reads never wait, and `setConfigSettings(fetchTimeout: …, minimumFetchInterval: 1 hour)`.
  - `fetchAndActivate()` runs in the background after the first frame, so it doesn't delay startup.
  - `onConfigUpdated` triggers `activate()`, and `onForeground` fetches, throttled by `minimumFetchInterval`.
  - `changes` emits only when the activated values differ.
  - `valueOf` returns `null` for a value from the static source (`ValueSource.valueStatic`), or one that doesn't convert to the flag's type, so Core uses the flag's default.
- **Release pipeline**, for readable crash reports: build with `--obfuscate --split-debug-info=<dir>` and upload the Dart symbols with `flutterfire upload-crashlytics-symbols`; apply the Crashlytics Gradle plugin for Android mapping files; add the dSYM upload build phase on iOS; keep one `firebase_options` file and one set of platform configuration files per environment.
- **Console**: Core logs its diagnostics through `dart:developer` in every App Shell build except a production release build. The console has no options, so the App Shell can't silence topics; its developers filter the log by tag (R31).
- **Tests**: thin seams over the three SDKs, one method per call used, let the App Shell's tests record what would be sent, as Core's tests do with recording implementations.

## R28. Session input and `core_kit`

- **Decision** (user, 2026-12-06; it supersedes R3, R10, and R11, and every earlier session design). The user chose `core_kit`, a package in its own repository, with a configuration extension, `.withAuth()`.
  - **Core and Foundations know nothing about authentication.** Foundations 0.5.0 adds no session types. It moves to `switchable_state` 0.2.0, and rewrites the documentation of `SessionContext` (Core implements it from the stream the host connects; the auth micro app owns sign-in, sign-out, and the tokens), the README's "The session" section, and the CHANGELOG. `SessionContext`, `SessionState`, and `UserIdentity` are unchanged: read-only, identity only, never holding a token.
  - **The auth micro app** (a later feature) signs the user in and out, keeps the tokens, and publishes the session as a single-subscription `Stream<SessionState>` whose first event is the session it restored.
  - **`CoreConfiguration`** gains `sessionChanges` (`Stream<SessionState>?`; `null` keeps the user signed out), `signInPath` (`String?`), and `copyWith`. It loses `sessionOwner`, `DemoSession`, the demo sign-in route and its texts, and the rule that moved the session owner's micro app to the front. `microApps` stays the initialization order, and the host, or `core_kit`, lists the auth micro app first.
  - **Core's session context**, `CoreSessionContext` (internal, in `core/lib/src/implementations/session/core_session_context.dart`), implements `SessionContext` from the stream:
    - it is created in startup step 6 (R4), before any micro app initializes, and subscribes to `sessionChanges` then. `current` starts as `Unauthenticated()`;
    - startup waits for the first state before passing the first screen to the runner, for up to 5 seconds. After that, it continues signed out and prints a `session` warning, and the first state still applies when it arrives;
    - a state equal to `current` is skipped. Every other state updates `current` and goes out on a broadcast `changes` stream, which doesn't replay;
    - a stream error is never passed on: Core keeps the last state and prints a warning. The end of the stream does the same;
    - teardown cancels the subscription and closes `changes`;
    - every micro app's `MicroAppContext.session` is this one instance.
  - **What follows the state**, from `current` and `changes`: the route guard (R13), the crash reporter's user identifier (FR-057), one `session` console line per change with only the user id (FR-027), and dropping the location remembered for sign-in on a sign-out or a user switch (FR-056).
  - **Startup checks** (FR-084), after the registries close (R4 step 9): `signInRouteNotDeclared`, `signInRouteRequiresSignIn`, and `signInPathMissing`, when a route needs sign-in and `signInPath` is `null`.
  - **Host hooks** (user, 2026-12-07, from their earlier bank app). `CoreConfiguration` gains two lists that know nothing about authentication, both in `copyWith`:
    - `appWrappers`: `TransitionBuilder`s that Core applies in `MaterialApp.router`'s `builder`, around the router's content, inside Core's localization, theme, and brand, the first in the list outermost. The auth micro app's widget, which watches the app lifecycle and checks the refresh token on every return to the foreground, is one: it publishes the result on the session stream, and Core re-sends it and applies the guard (R13).
    - `apiInterceptors`: `CoreApiInterceptor`s that run in list order before each call, after the API headers. Each can add or replace headers, `Authorization` included, let the call go on, or stop it with an `ApiException`. One that throws stops the call with `unknown` and a warning that names it. Core masks every header they set.
  - **Tokens** (user, 2026-12-07): the auth micro app's interceptor checks the session and attaches the access token before each call. Core stores no token, refreshes nothing, checks no expiry, has no fresh clients, and gives no token to a micro app: it only sends, and masks, the header an interceptor sets. A call with no interceptor carries no token. The `Authorization` API header stays refused (R12), because API headers are static configuration.
  - **`core_kit`** (built with the auth micro app, not in this feature): a package in its own repository (illustrative URL `https://github.com/EugenioTesio/modular-flutter-app-core-kit.git`). It depends on `core` and `auth_microapp` by git tag, re-exports Core, and adds `CoreConfiguration(...).withAuth()`, an extension that uses `copyWith` to create the auth micro app, put it first in `microApps`, and set `sessionChanges` and `signInPath`, and to add the auth micro app's widget to `appWrappers` and its interceptor to `apiInterceptors`. The host still calls `CoreBootstrap.run`. The App Shell, and every micro app example that needs sign-in, depend on `core_kit`; examples without sign-in depend on `core`.
- **Rationale**:
  - The auth micro app has to publish the session state anyway. A stream of `SessionState` is all Core needs to give every micro app one read-only session context, so Core needs no knowledge of tokens.
  - With no tokens in Core or Foundations, the auth micro app can change how it signs users in, stores tokens, and refreshes them without a Foundations or Core release.
  - The 5-second wait lets the first screen open with the restored session in the usual case (SC-021), while bounding how long the splash screen stays up when the auth micro app is slow.
  - One listener on the input, any number on the output: only Core listens to the auth micro app's single-subscription stream, and every micro app listens to Core's broadcast `changes`.
  - `core_kit` fits the dependency rules as written (FR-002, FR-003): neither Core's repository nor the auth micro app's holds the other, and each host's wiring is one call.
- **Alternatives considered** (the seven rejected designs):
  1. **`SessionSource` and `SessionKeeper`** (2026-12-04): the auth micro app handed grants to a keeper that Core attached, and Core stored the tokens. History in R3.
  2. **`AppSessionBroadcast`** (2026-12-06): the App Shell rebroadcast the auth micro app's session events to Core. History in R3.
  3. **`AppSession` with events** (2026-12-06): the auth micro app emitted started and ended events carrying the tokens, and Core kept the session. History in R3.
  4. **`SessionOwner` in Foundations** (2026-12-06): the auth micro app implemented `SessionOwner implements SessionContext`, gave Core its access token, and refreshed when Core asked. History in R3.
  5. **Any token knowledge in Foundations or Core**: attaching, storing, or refreshing tokens, fresh clients (R10), and refreshes before expiry (R11). Rejected: it ties Foundations and Core releases to how the auth micro app authenticates.
  6. **Core wiring the stream itself**, for example by finding the auth micro app in `microApps` through a marker interface. Rejected: the host should do the wiring, not Core.
  7. **A session check that Core calls** on every return to the foreground (2026-12-07), a function in the configuration with a time limit. Rejected by the user: the auth micro app's own widget checks, as in their earlier bank app, and its interceptors check before each call.

## R29. Cross-cutting implementations are Foundations implementations (amended by R31)

- **Decision** (user, 2026-12-07, superseding the adapter contracts of R5 and the parts of R18–R21 that used them):
  - `CoreConfiguration` takes `analytics: Analytics?`, `crashReporter: CrashReporter?`, `logger: AppLogger?`, and `featureFlags: FeatureFlags?`, the Foundations contracts themselves. The App Shell creates its own, such as `FirebaseAnalyticsImpl implements Analytics`, and passes them to the bootstrap.
  - **Defaults**: `null` means Core's public default, exported from `core`: `CoreConsoleAnalytics`, `CoreConsoleCrashReporter`, `CoreConsoleAppLogger`, and an empty `CoreExampleFeatureFlags`. The first three only print their record to Core's console. `CoreExampleFeatureFlags` holds values set in code, changes them through `set` and `remove`, prints each change, and notifies its `changes` stream, so an example can change flags while it runs the way a remote configuration service would (user, 2026-12-07: only the feature flags default needs a way to add events).
  - **Per micro app**: Core wraps the implementation in use once per micro app. The wrapper adds `micro_app_id` (`CoreTelemetryKeys.microAppId`) to the properties or the context, hands the call on, and catches exceptions, so a micro app's call never fails because of an implementation.
  - **Lifecycle**: Core never starts or disposes a host's implementation. The App Shell starts them in `main` before `CoreBootstrap.run`, and disposes them after Core's runtime. Core creates, binds to its console, and disposes only its own defaults. `implementationStartFailed`, `CoreAdapterContext`, and the start step are gone.
  - **Printing**: only Core's defaults print the `analytics`, `crash`, `log`, and `flags` records. A host's implementation prints only what its vendor prints, which is the host's to turn off. Core's diagnostics still print in every host.
  - **Uncaught errors and startup exceptions** go to the crash reporter in use through `recordError`, with reason `uncaught` and the route and its micro app in the context for an uncaught error. `CoreUncaughtError`, `CoreScreen`, `setScreen`, `recordUncaught`, and breadcrumbs are gone.
  - **Consent**: superseded on 2026-12-09. Core has no `CoreCollectionSwitch`: the App Shell applies the user's choice inside its implementations, and turns its vendor's own collection on and off.
  - **Startup summary**: each concern shows the host implementation's type name, or what Core's default does, such as `console (default)` or `example values (default, 2 set)`.
- **Rationale**:
  - The user expected to see classes that implement the Foundations abstractions, not adapters: one contract per concern, which micro apps and hosts already know, and an App Shell class per vendor.
  - Core keeps what only it knows (the calling micro app, the route of an uncaught error) in its wrapper, so the App Shell's implementations stay plain Foundations implementations.
  - Creating and starting implementations in the App Shell keeps vendor setup, such as `Firebase.initializeApp`, out of Core.
- **Open point**: starting a vendor SDK before `CoreBootstrap.run` needs `WidgetsFlutterBinding.ensureInitialized()`, which R18 says causes a zone mismatch report in debug builds. Whether the bootstrap should run a host callback inside its zone, before the configuration is read, is for the user to decide.
- **Alternatives considered**:
  - The four `Core…Adapter` contracts with `start`, `description`, and per-call micro app ids (R5). Rejected by the user on 2026-12-07: they duplicate the Foundations contracts.
  - Event streams on every default for tests. Rejected by the user on 2026-12-07: analytics, crash reporting, and logging need none; tests read the console printer.


## R30. One injector, `Injector.I`, locked in the App Shell (amended by R32 and R33)

- **Decision** (user, 2026-12-09, amending FR-005, R5, and R6 here, and spec 001's FR-016 and R7, which stay as released):
  - **Foundations** takes the injector abstraction of the user's earlier package as it is: `InjectorAbstraction`, `FactoryFunc`, `FactoryFuncAsync`, `DisposingFunc`, and `typedef Injector = InjectorImpl`. Only its doc references change, so the analyzer and `dart doc` pass. The earlier package's wrapper, a solution particular to its shared repository, becomes `InjectorImpl` (user, 2026-12-09) and is adapted: instead of putting a get_it implementation into get_it's global instance, it holds the implementation a host **installs** with `Injector.install`, which returns an `InjectorInstallation` that removes it. `InjectorImpl._shared` is the one global Foundations allows. Reading `Injector.I` with nothing installed throws `InjectorNotInstalledException`, and a second install throws `InjectorAlreadyInstalledException`. Foundations has no get_it dependency at runtime.
  - **Both lookups**: `MicroAppContext` keeps its 12 fields and gains `registerIn` and `copyWith`. `ModularAppContainer.bootstrap` registers each context, and each capability, under the micro app's id before `initialize()`, which takes no parameters. `Injector.I.get<MicroAppContext>(instanceName: id)!.analytics` and `Injector.I.get<Analytics>(instanceName: id)!` are the same instance.
  - **Core** implements `CoreInjector` over `GetIt.asNewInstance()`, one per startup attempt, installed before the micro apps start and closed at teardown. `get` returns `null` when nothing is registered or creation throws, as in the earlier package. Core's own services live in a second, private `GetIt.asNewInstance()` that `CoreContextFactory` reads, so its constructor drops from 13 parameters to 2.
  - **Host type**: `CoreConfiguration.hostType` is required.
    - `appShell`: `override` and `unregister` of a context or capability under a micro app's id have no effect and print a warning; `overrides` is ignored with a warning.
    - `example`: `overrides`, a `CoreInjectorOverrides` function, runs against a staging injector that is never installed, before Core reads app information or the install marker's store. Unnamed registrations apply to every micro app; named ones to that micro app. A micro app's `registerSingleton` with `override` replaces a context type, and the other lookup follows (`copyWith` for a capability, the 12 fields for a context). The other register methods can't replace a context type and warn.
    - Both: a store registered under a micro app's id is wrapped in `CoreScoped…` with its declared keys, and `reset()` keeps every context and capability.
  - `CoreOverrides` is removed.
- **Rationale**:
  - The user wants one way to reach dependencies, the one their earlier package used, and micro apps that register their own types next to Core's capabilities.
  - Keeping `MicroAppContext` keeps its typed fields and the analyzer's check that a host supplies all 12; registering its fields too lets a micro app ask for one capability by type.
  - The lock keeps the App Shell's guarantee that a micro app can't swap what Core gives it, while examples keep the freedom to fake anything.
- **Accepted costs**: `Injector.I` is a global, so only one bootstrap is live per isolate, and a test that starts Core must dispose it before the next. Isolation between micro apps becomes a convention: a micro app can name another micro app's id, though it can't replace what is there in the App Shell.
- **Alternatives considered**:
  - Passing the injector to `initialize(injector)`, with no global. Rejected by the user on 2026-12-09: micro apps reach `Injector.I` anywhere, as in their earlier package.
  - Replacing `MicroAppContext` with the injector. Rejected by the user: both lookups stay.
  - Keeping `CoreOverrides`. Rejected: one registration API for every replacement, and a host type that decides whether it applies.


## R31. Default telemetry logs through `dart:developer`, with streams, and the console has no options

- **Decision** (user, 2026-12-09, amending R7 and R29, and FR-011, FR-014, FR-021–FR-025, FR-028, and FR-085):
  - **Defaults in the configuration**: `CoreConfiguration.analytics`, `crashReporter`, `logger`, and `featureFlags` are non-nullable. A field left out gets a new `CoreAnalytics`, `CoreCrashReporter`, `CoreAppLogger`, or empty `CoreFeatureFlags` (renamed from `CoreConsoleAnalytics`, `CoreConsoleCrashReporter`, `CoreConsoleAppLogger`, and `CoreExampleFeatureFlags`). The defaults hold stream controllers, so the constructor is no longer `const`. An example passes none of the four, and the App Shell passes its own.
  - **No binding**: the defaults know nothing of Core's runtime. `CoreConsoleTelemetryBinder` is gone, and Core never disposes a default: it belongs to the configuration.
  - **Logging**: each default logs one masked record per call through `dart:developer`'s `log`, under the name `core`, in every build except a release build. Core's own records (network, inter-module, navigation, session, storage, permissions, and startup) go to the same log, under the same name, and keep their release-build rule (FR-029). DevTools and the IDE's debug console show the log; the `flutter run` terminal doesn't.
  - **Streams**: `CoreAnalytics.events`, `CoreCrashReporter.reports`, and `CoreAppLogger.entries` publish each call, in order and with the values as given, as `CoreAnalyticsEvent`, `CoreCrashReport`, and `CoreLogEntry`. `CoreFeatureFlags` keeps `changes`. Tests and an example's debug screen read them.
  - **No console options**: `CoreConsoleOptions` and `CoreConsoleTopic` are removed. Every topic logs; bodies are cut at 1,000 characters; a crash record keeps 5 stack frames; the logger logs every level; body fields are masked from a fixed list, and no path hides its body.
  - **Tests**: Core's internal startup takes a console sink, and an internal zone key lets a test collect the defaults' records.
  - **Startup summary**: each concern shows its implementation's type name, such as `CoreAnalytics` or `CoreFeatureFlags (2 set)`. The production warning names the concerns that run on Core's defaults.
- **Rationale**:
  - The user wants examples to fill nothing in, and the defaults to be plain implementations with no hidden link to Core.
  - `dart:developer`'s `log` is the platform's channel for diagnostics, and a stream lets tests and debug screens read what a micro app sent without parsing text.
  - Fixed limits and masking rules leave nothing to configure and nothing to get wrong.
- **Accepted costs**: records don't show in the `flutter run` terminal, and a developer filters them by tag in DevTools instead of silencing topics. A host can no longer add its own sensitive body fields or paths.
- **Alternatives considered**:
  - An `@internal` setter, the per-micro-app wrappers printing for the defaults, or a zone value with Core's console. Rejected by the user on 2026-12-09 in favor of defaults that only log.
  - Keeping the console options for Core's own records. Rejected by the user: one fixed log for everything.
  - `const` defaults with `dart:developer` only. Rejected: tests and debug screens need the streams, and flags need to change at runtime.


## R32. Implementations live in Core

- **Decision** (user, 2026-12-10, amending R30 and FR-091): Foundations holds contracts and never implements them; every implementation lives in Core. The rule is in the container's `CLAUDE.md` ("Where implementations live").
  - **Foundations** drops `InjectorImpl`, which implemented `InjectorAbstraction` by forwarding every call, and the `typedef Injector = InjectorImpl`. It keeps only the access point micro apps need, `abstract final class Injector`, which implements nothing: `Injector.I`, `Injector.instance`, `Injector.isInitialized`, and `Injector.init(injector)`, which returns an `InjectorInstance` whose `dispose()` empties `Injector.I`. `Injector._current` is the one global Foundations allows.
  - **Naming** (user, 2026-12-10): "install" becomes "init" in every related name. `Injector.install` → `Injector.init`, `InjectorInstallation` → `InjectorInstance`, `uninstall()` → `dispose()`, `isInstalled` → `isInitialized`, `InjectorNotInstalledException` → `InjectorNotInitializedException`, and `InjectorAlreadyInstalledException` → `InjectorAlreadyInitializedException`.
  - **Core**: `CoreInjector` becomes `InjectorImpl`, in `core/lib/src/injection/injector_impl.dart`, with the same behavior. It stays internal.
  - **Enforcement**: `foundations/test/architecture/no_implementations_test.dart` fails when a concrete class in `foundations/lib/` implements, extends, or mixes in a contract, or implements anything but `Exception`.
- **Rationale**: Foundations is the contract package micro apps depend on; implementations, even a forwarding one, belong in the package that provides them. Micro apps still depend on Foundations alone, because the access point they call stays there.
- **Alternatives considered**:
  - Moving `Injector.I` to Core too. Rejected: micro apps would need Core, or another way in, and `ModularAppContainer` registers each context through `Injector.I`.


## R33. Core's internal services in `Injector.I`

- **Decision** (user, 2026-12-10, amending R30 and FR-091): Core registers its unexported service types unnamed in `Injector.I` with `InjectorImpl.registerCoreService`: `CoreApiRequestSender` and `CoreInterModuleRegistry` in startup step 7, and `CoreRouterNavigation` once the router exists. With either host type, overriding or unregistering one has no effect and logs a warning, and `reset()` registers them again. `CoreApiClient` and `CoreInterModuleFacade` read their service once, when built, and `CoreNavigator` reads the navigation on each call, so each takes only the micro app's id. The capability-typed services (the telemetry, the session, the backing stores, device permissions, and app information) are grouped in one unexported `CoreServices` value, registered the same way, which `CoreContextFactory` reads; an unnamed capability type is never registered, because every micro app could read it. Core has no private get_it instance any more (user, 2026-12-10: "can you get rid of this and use injector instead?").
- **Rationale**: the user asked where Core's code could use `Injector.I` instead of passing parameters. Micro apps don't depend on Core, and `core.dart` doesn't export these types, so no micro app can name them: nothing unscoped leaks. A capability type, such as an unnamed `Analytics`, could be read by any micro app, so those stay private.
- **Alternatives considered**:
  - Keeping every Core service, or only the capability-typed ones, in a private get_it. Rejected by the user in favor of one injector and fewer parameters.
  - Every service, capability types included, in `Injector.I` under a reserved name. Rejected: a micro app naming it would get the raw telemetry, session, and unscoped stores.
