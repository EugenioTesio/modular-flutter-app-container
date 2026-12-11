# Contract: Router, Navigator, and Sign-In Guard

This contract covers FR-040–FR-049, FR-056, FR-084, and SC-008. Core turns Foundations' router-neutral route trees (001 [routing.md](../../001-foundations-package/contracts/routing.md)) into a `go_router` router, and implements `AppNavigator`. The decisions behind it are in [research R13](../research.md#r13-router-and-navigator). Starting code: Foundations' `example/lib/host/` (`example_go_routes.dart`, `example_navigator.dart`, `example_sign_in_guard.dart`).

## Building the router

| Route node | `go_router` | Requirement |
|------------|-------------|-------------|
| `MicroAppRoute(path, builder, presentation, routes)` | `GoRoute` whose `pageBuilder` returns a `MaterialPage(fullscreenDialog: presentation == fullscreenDialog)`. The builder gets `{...state.pathParameters, ...state.uri.queryParameters}` and `state.extra` as the body (`null` for a deep link). | FR-041, FR-042 |
| `MicroAppRouteGroup(builder, routes)` | `ShellRoute` whose builder calls the group's builder with the child. A `StateScope.group` placed there lives exactly as long as the group. | FR-043 |
| Order | `container.routes`: the host's (Core's included) first, then each micro app's, as declared. | FR-040 |

`GoRouter` options: `initialLocation: configuration.initialLocation`, `debugLogDiagnostics: false` (FR-085), `errorBuilder` for the not-found screen (FR-047), `redirect` and `refreshListenable` for the guard (below). Locations the platform hands the app (deep links) go through the same parser (FR-048). Registering link domains and schemes belongs to the host.

## Sign-in guard (FR-044, FR-045, FR-084)

A route needs sign-in when `container.requiresAuthentication(fullPath)` is true: its own flag, or an ancestor's. The guard runs on every navigation, as go_router's `redirect`, and on every change of Core's session context ([session.md](session.md)). It follows the session itself rather than through `refreshListenable`, because a redirect sees only the screen that `go` opened, not the screens pushed on top of it.

| # | Situation | Guard result |
|---|-----------|--------------|
| G1 | Signed out, opening a guarded route, by navigation or deep link | Redirect to `configuration.signInPath`. Remember the requested location, in memory, unless `returnToRequestedLocation` is false. A sign-out or a switch to another user drops it ([S8](session.md#rules)). |
| G2 | Signed in, on the sign-in route, with a remembered location | Redirect to it, and forget it. |
| G3 | Signed in, on the sign-in route, with nothing remembered | Redirect to `initialLocation`. |
| G4 | The session ends (sign-out or expiry) while on a guarded route | Redirect to `signInPath`, remembering nothing, so G3 applies after sign-in (S12 in [session.md](session.md#rules)). |
| G5 | The user leaves sign-in without signing in | The push that G1 redirected completes with `RouteCancelled`. |

Startup checks that a route is declared at `signInPath` and doesn't need sign-in, and that `signInPath` is given when any route needs sign-in. Otherwise startup stops with `signInRouteNotDeclared`, `signInRouteRequiresSignIn`, or `signInPathMissing` ([bootstrap.md](bootstrap.md#startup-checks-and-corestartupexception)). Core declares no sign-in route of its own.

## Navigator (FR-046, FR-049)

Core's `AppNavigator`, one facade per micro app for diagnostics, over one router:

| Operation | Outcome |
|-----------|---------|
| `push(path, body:)` | `Err(RouteNotFoundException(path))` if no route matches. Otherwise it waits for the screen to close: `Ok(RouteCompleted(result))` when it pops with a result, or `Ok(RouteCancelled())` when it closes without one, or is closed by `go`, `replace`, `popUntil`, or a guard redirect. |
| `go(path, body:)` | `Err(RouteNotFoundException)`, or `Ok`. Every pushed screen it removes completes its opener with `RouteCancelled`. |
| `replace(path, body:)` | Like `push` for the new screen. The replaced screen's opener gets `RouteCancelled`. |
| `pop(result:)` | Pops the top screen, completing its opener with `RouteCompleted(result)`, or `RouteCancelled` when `result` is `null`. |
| `popUntil(path)` | `Err(RouteNotFoundException)` if `path` isn't in the stack. Otherwise each closed screen's opener gets `RouteCancelled`. |

- The stack is read from `routerDelegate.currentConfiguration`, never copied (FR-046).
- Pushed screens are completed through their `ImperativeRouteMatch` completers, as in `ExampleNavigator._cancelClosedScreens`.
- The behaviors in `foundations/test/routing/reference_router_test.dart` are ported to Core's tests and must all pass (SC-008).

## Not-found screen (FR-047)

An unmatched deep link shows the host's required `configuration.notFoundBuilder`, inside the running app, so the host's screen has its texts, theme, and brand. Core has no not-found screen of its own. A `push` of the same location returns `RouteNotFoundException`, and no screen opens.

## Diagnostics and crash context

When an uncaught error is reported, Core resolves the top route's `fullPath` and `container.microAppIdOf(fullPath)`, and puts them in the report's context under `route` and `micro_app_id` (FR-066, [telemetry.md](telemetry.md#error-capture-fr-064fr-068)).

On every navigator operation, Core:

- logs one `navigation` record per navigator operation, with its path, body, and outcome (FR-027).

Core doesn't log screen views by itself (spec assumption "Screen views").
