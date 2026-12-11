# Data Model: Core Module

Core keeps little data of its own: an install id. The session belongs to the auth micro app, which publishes it as a stream of session states. Core's "data model" is the configuration a host gives it, the session state it follows, the records it prints, and the states it moves through. Exact signatures are in [contracts/](contracts/). Each entry names the spec requirements it satisfies, and follows the spec's Key Entities.

## Shared rules

- **Immutability**: configuration and value types are `@immutable` `final class`es with value equality where tests compare them. `CoreRuntime` and Core's default telemetry (`CoreAnalytics`, `CoreCrashReporter`, `CoreAppLogger`, and `CoreFeatureFlags`) hold state on purpose: the runtime is a controller the host keeps, and the defaults hold streams, so `CoreConfiguration`'s constructor isn't `const`.
- **Exceptions**: every error type is named `…Exception`, `implements Exception`, and lives in `lib/src/exceptions/`, one file each (CLAUDE.md). Contracts return exceptions in an `Err`. Only wiring mistakes throw: `CoreStartupException`, `CoreEndpointRegistrationClosedException`, and Foundations' `DuplicateEndpointException`, `InjectorNotInitializedException`, and `InjectorAlreadyInitializedException`.
- **No tokens in Core**: Core stores no token and gives none to a micro app. The auth micro app keeps its tokens in its own secure store, and its API interceptor attaches the access token to each call; Core only sends that header, masked in its records. The session states Core receives carry identity only (FR-058, FR-090).
- **Owner ids**: every record and report names a micro app id, or the host (`null` in code, `host` in console records).

## Configuration

### Core Configuration (FR-007, FR-013, FR-018, FR-028)

The fields and their rules are in [contracts/bootstrap.md](contracts/bootstrap.md#coreconfiguration). Relationships:

- 1 configuration → 1 to N `MicroApp`s, in initialization order.
- 1 configuration → 0 or 1 session stream (`sessionChanges`) and 0 or 1 sign-in path (`signInPath`) (FR-082). Core builds one session context from the stream, and every micro app gets it as its `SessionContext`.
- 1 configuration → 0 to N app wrappers (`appWrappers`, FR-089), applied around every route with the first outermost, and 0 to N API interceptors (`apiInterceptors`, FR-090), run in list order before each call.
- `copyWith` returns a configuration with the given fields replaced, so `core_kit` can add the auth micro app, the session stream, the sign-in path, the auth micro app's lifecycle widget, and its interceptor to a host's configuration.
- 1 configuration → 1 host type (`hostType`, FR-093): the App Shell or a micro app's example.
- 1 configuration → 0 to 4 cross-cutting implementations, one per concern. A missing one means Core's console implementation. Then 0 or 1 overrides function, which takes effect only with the example host type ([contracts/dependency-injection.md](contracts/dependency-injection.md#overrides)).
- 1 configuration → 1 `CoreEnvironmentValues` per environment it can start in. The started environment's entry is required.

### Environment Values (FR-013, FR-052)

| Field | Type | Rules |
|-------|------|-------|
| `baseUrl` | `Uri` | Absolute `http` or `https` address. Its path is a prefix for every relative call path. |
| `callTimeout` | `Duration` | Defaults to 30 seconds. Applies to each network exchange. |

Settings that a host's own implementations need, such as a Firebase project for each environment, go to those implementations ([research R27](research.md#r27-guidance-for-the-app-shells-firebase-implementations)).

### Implementation Choice (FR-011, FR-012, FR-014)

| Capability | Default | The host's own | Silent |
|------------|---------|----------------|--------|
| Analytics | A new `CoreAnalytics` | Any `Analytics`, such as the App Shell's over Firebase Analytics | The host's own that does nothing |
| Crash reporting | A new `CoreCrashReporter` | Any `CrashReporter`, such as the App Shell's over Crashlytics | The host's own that does nothing |
| Logging | A new `CoreAppLogger` | Any `AppLogger` | The host's own that does nothing |
| Feature flags | A new, empty `CoreFeatureFlags` | Any `FeatureFlags`, such as the App Shell's over Remote Config, or `CoreFeatureFlags` with values | The host's own that does nothing |
| API client, session, storage, device permissions, app info | Core's | In a micro app's example only, an instance registered in the configuration's `overrides`, unnamed for every micro app or under one micro app's id; the session through the stream the host connects | n/a (stand-in: `DevicePermissionsStandIn`) |

The four cross-cutting capabilities are the spec's **Cross-Cutting Concerns**, and the host's implementations of them are its **Cross-Cutting Implementations**: plain implementations of the Foundations contracts. Core's defaults log the `analytics`, `crash`, `log`, and `flags` records through `dart:developer` and publish each call on a stream (FR-096); a host's implementation logs only what its vendor logs. The configuration creates the defaults, and Core never disposes them.

### API Header (FR-087)

| Field | Type | Rules |
|-------|------|-------|
| `name` | `String` | A valid header name, unique (case-insensitive). Not `Authorization`. |
| `value` | `Future<String?> Function(ApiMethod, Uri)` | Called before every call. `null` leaves the header out. |
| `timeLimit` | `Duration` | Defaults to 2 seconds. When it passes, or the function fails, the header is skipped and a warning names it. |

### Stub Endpoint (FR-030)

| Field | Type | Rules |
|-------|------|-------|
| `url` | `String` | Follows the endpoint address rules. Must not collide with an included micro app's address, or startup stops with `DuplicateEndpointException`. |
| type | data or widget | `CoreInterModuleStubDataEndpoint` or `CoreInterModuleStubWidgetEndpoint`. |
| `requiredParameters` | `Set<String>` | Checked by the dispatch rules before the answer runs. |
| answer | fixed response, or a function of the parameters | Must follow the payload rule. |

### Stand-Ins (FR-061, FR-081)

| Stand-in | Replaces | Refused in production |
|----------|----------|-----------------------|
| `DevicePermissionsStandIn` | Device permissions | Yes |
| `CoreInterModuleStubDataEndpoint`, `CoreInterModuleStubWidgetEndpoint` | Another micro app's endpoint | Yes |
| `CoreFeatureFlags` | Not a stand-in: the default feature flags | No |

## Dependency injection

### Injector (FR-005, FR-091, FR-092)

Foundations' `InjectorAbstraction`, reached as `Injector.I`. Core initializes one `InjectorImpl`, over its own get_it instance, per startup attempt ([contracts/dependency-injection.md](contracts/dependency-injection.md)). Relationships:

- 1 live bootstrap → 1 initialized injector. A second bootstrap while one is live fails with `InjectorAlreadyInitializedException` (FR-095).
- 1 initialized injector → 1 Micro App Context per micro app, and its 12 capabilities, each registered under the micro app's id. Both lookups return the same instance.
- 1 initialized injector → 0 to N registrations of the micro apps' own types, named or not.
- Core's unexported services (the request sender, the inter-module registry, and the router navigation) are registered unnamed in `Injector.I` and locked. Its capabilities are grouped in one unexported `CoreServices` value, registered the same way; no capability type is registered unnamed (R33).

| State | Entered when | Leaves when |
|-------|--------------|-------------|
| not initialized | Before startup step 2, and after teardown | `Injector.init` in step 2 |
| initialized | Step 2 of a startup attempt | Teardown, a retry, or `dispose`: `dispose()`, then `close()` |

`reset()` while initialized removes the micro apps' own registrations and registers every context and capability again.

### Micro App Context registration (FR-092, FR-094)

`MicroAppContext.registerIn(injector, instanceName: id)` registers the context and its 12 capabilities, before the container calls that micro app's `initialize()`, which takes no parameters. `copyWith` returns a context with some capabilities replaced, which keeps both lookups in agreement after an override in an example.

### Host Type (FR-093)

| Value | Context types under a micro app's id | `overrides` |
|-------|--------------------------------------|-------------|
| `appShell` | Locked: overriding or unregistering one has no effect and prints a warning | Ignored, with a warning |
| `example` | `registerSingleton` with `override` replaces one, and the other lookup follows | Applied: unnamed for every micro app, or under one micro app's id |

## Session

### Session Stream (FR-054, FR-055, FR-082)

The `Stream<SessionState>` that the host connects as `CoreConfiguration.sessionChanges`: the auth micro app's, an example's own, or a test's `StreamController<SessionState>`.

| Field | Type | Rules |
|-------|------|-------|
| `sessionChanges` | `Stream<SessionState>?` | Single-subscription. Its first event is the session the auth micro app restored. `null` keeps the session signed out. Core subscribes once, before any micro app initializes, and cancels at teardown. |
| `signInPath` | `String?` | The location of the sign-in route. A route must be declared at it, and that route must not need sign-in. Required when any route needs sign-in (FR-084). |

`Authenticated(identity)` carries `identity.userId`, which must be opaque and stable: it becomes the crash reporter's pseudonymous id (FR-057). No state carries a token.

### Session Context (FR-054, FR-055)

Core's `CoreSessionContext`, one per bootstrap, given to every micro app as `MicroAppContext.session`.

| Field | Type | Rules |
|-------|------|-------|
| `current` | `SessionState` | Starts as `Unauthenticated()`. Updated by every state that differs from it. |
| `changes` | `Stream<SessionState>` | Broadcast. Emits each state that differs from `current`, once, and doesn't replay earlier states. Never emits an error, and stays open until teardown. |

### Session state, as Core sees it (FR-044, FR-045, FR-054, FR-056, FR-057)

| Event on the stream | What Core does |
|---------------------|----------------|
| first state, within 5 seconds | applies it; then the first screen opens |
| no first state after 5 seconds | opens the first screen signed out; prints a `session` warning; applies the first state when it arrives |
| a state equal to `current` | nothing |
| any other state | updates `current`; emits it on `changes`; sets or clears the crash user identifier; one `session` record; guards routes again; on a sign-out or a user switch, drops the location remembered for sign-in |
| an error | keeps `current`; prints a `session` warning; passes nothing on |
| the stream ends | keeps `current`; prints a `session` warning |

## Telemetry

### Crash Report (FR-066–FR-068)

| Field | Source | Rules |
|-------|--------|-------|
| error | The micro app, or a hook | Scrubbed of quoted input before it leaves Core. |
| stack trace | The caller | Passed on as given, `null` included. `CoreCrashReporter` logs up to 5 frames of it, without Core's own. |
| reporting micro app | The wrapper's id | Per report, under `micro_app_id` in that one call's context. |
| reason, context | The caller | Per report only. |
| route pattern, route's micro app | The router, when an uncaught error is reported | Under `route` and `micro_app_id` in the uncaught error's context. Attaching them to reports a vendor captures by itself is the App Shell's job. |
| user identifier | The session | Set and cleared only by Core. |
| uncaught | Reason `uncaught` | Core's hooks give it; an implementation may record such a report as fatal. |

### Trace (FR-036)

| Field | Type | Rules |
|-------|------|-------|
| `traceName` | `String` | From the caller's endpoint. Only calls with one are traced. |
| duration | `Duration` | Measured with a `Stopwatch` around the dispatch. |
| status | `int` | 200, 400, 404, or 500. |

No parameter values or data.

## Console

### Console Line (FR-020, FR-085)

| Part | Rules |
|------|-------|
| tag | One of the tags in [contracts/console-lines.md](contracts/console-lines.md#grammar). |
| call id | Present on `network` and `inter-module` records. Unique per bootstrap. |
| owner | A micro app id, or `host`. |
| direction | `sent` or `received`. None on the startup summary. |
| details | Masked, scrubbed, and shortened to 1,000 characters. |
| marks | `stub`, `stand-in`, `uncaught`. |

Each event logs exactly one record, in exactly one `dart:developer` `log` call.

### Startup Summary (FR-015)

The environment and the host type, the implementation of each capability (its type name, such as `CoreAnalytics` for Core's default, or an override's type with `(override)`), and the micro apps in initialization order. A warning follows for production that runs analytics or crash reporting on Core's defaults. The session line says whether a session stream is connected, and gives the sign-in path.

## Lifecycle of a `CoreRuntime`

| State | Entered when | Shows | Leaves when |
|-------|--------------|-------|-------------|
| starting | `CoreBootstrap.run` is called, or a retry | The native splash screen, because the runner isn't called yet; during a retry, the exception screen stays | Startup succeeds (running) or fails (failed) |
| running | The app is passed to the runner | The host's initial location | `dispose` (torn down) |
| failed | Any startup step fails | The startup exception screen, passed to the runner | Retry (starting) or `dispose` |
| torn down | `CoreRuntime.dispose()` | n/a | Never: a new `CoreBootstrap.run` starts a new runtime |

Each `CoreBootstrap.run` has one guarded zone, kept across retries, and its handler reports to that run's current runtime. After `dispose`, an error from code still running in the zone only prints its crash line, where the console is on.
