# Contract: `core_kit` and `.withAuth()`

This contract covers FR-051–FR-057 and SC-013, and User Story 6. `core_kit` is a package in Core's repository, at `packages/core_kit/`. It re-exports Core and the auth micro app, and adds one configuration extension that wires the auth micro app into a host's configuration. The decisions behind it are in [research R17](../research.md#r17-core_kit), and the design in spec 003's [R28](../../003-core-module/research.md#r28-session-input-and-core_kit).

## A host's startup code

```dart
import 'package:core_kit/core_kit.dart'; // the only import (SC-013)

Future<void> main() async {
  await CoreBootstrap.run(
    runApp,
    configuration: CoreConfiguration(
      hostType: CoreHostType.example,
      microApps: [AccountsMicroApp()],
      environment: AppInfoEnvironment.development,
      environmentValues: {
        AppInfoEnvironment.development: CoreEnvironmentValues(baseUrl: Uri.parse('https://api.example.com')),
      },
      stateAdapter: RiverpodStateAdapter(),
      initialLocation: '/accounts',
      notFoundBuilder: (context, location) => const NotFoundScreen(),
      startupExceptionBuilder: (context, details, retry) => StartupFailedScreen(retry: retry),
    ).withAuth(),
  );
}
```

The state adapter's own package, which the host picks, is the one other dependency. A host already has it with Core.

## A host's dependency

A host that needs sign-in replaces its `core` dependency with this one (SC-013):

```yaml
dependencies:
  core_kit:
    git:
      url: https://github.com/EugenioTesio/modular-flutter-app-core.git
      path: packages/core_kit
      ref: core_kit-v0.1.0
```

- `core_kit` depends on the Core beside it by path, so this brings the Core of the same commit. At `core_kit-v0.1.0`, that is Core's package as released in `v0.4.0`.
- The host keeps no `core` dependency of its own. Core at another tag can't be resolved next to the Core that `core_kit` brings, and `flutter pub get` fails (FR-053).
- Examples that don't need sign-in keep depending on `core` by its own tag.

## `CoreKitAuth`

```dart
/// Extension that adds the auth micro app to a host's Core configuration.
extension CoreKitAuth on CoreConfiguration {
  /// Returns this configuration with the auth micro app wired in. The auth
  /// micro app brings its own data source, for now the demo, which the
  /// production environment refuses.
  ///
  /// Throws a [CoreKitAuthConflictException] when this configuration already
  /// has a session stream, a sign-in path, or a micro app with the id `auth`.
  CoreConfiguration withAuth();
}
```

| # | Rule | Requirement |
|---|------|-------------|
| K1 | Collects every conflict first (K5), and throws if there is any. | FR-055 |
| K2 | Creates `AuthMicroApp()`, with no arguments. The auth micro app reads the configuration's state adapter from `Injector.I`, where Core registers it ([auth-micro-app.md](auth-micro-app.md#initialize-and-dispose) L1b), and registers its own data source ([auth-micro-app.md](auth-micro-app.md#initialize-and-dispose) L1a). | FR-054, US6 scenario 5 |
| K3 | Returns `copyWith` with `microApps: [auth, ...microApps]`, `sessionChanges: auth.sessionChanges`, `signInPath: auth.signInPath`, `appWrappers: [CoreKitAuthLifecycleWatcher.wrapperFor(auth), ...appWrappers]`, and `apiInterceptors: [...apiInterceptors, auth.apiCallInterceptor]`. Every other field stays as given. | FR-054, US6 scenario 1 |
| K4 | It doesn't start anything: the host still calls `CoreBootstrap.run`. | spec 003 R28 |
| K5 | Conflicts: `sessionChanges != null`, `signInPath != null`, or any micro app whose `id` is `auth`. A second `.withAuth()` hits all three. | FR-055, US6 scenario 4 |

## The lifecycle watcher

`CoreKitAuthLifecycleWatcher` is internal. It's the top-level widget the App Shell, and every host that calls `.withAuth()`, gets around every screen:

```dart
/// Widget that runs the auth micro app's expiry check on every return to
/// the foreground.
final class CoreKitAuthLifecycleWatcher extends StatefulWidget {
  const CoreKitAuthLifecycleWatcher({super.key, required this.onResume, required this.child});

  final Future<void> Function() onResume;
  final Widget child;

  /// Returns the app wrapper that puts the watcher around Core's content.
  static TransitionBuilder wrapperFor(AuthMicroApp auth) => (context, child) =>
      CoreKitAuthLifecycleWatcher(onResume: auth.checkSessionExpiry, child: child ?? const SizedBox.shrink());
}
```

| # | Rule | Requirement |
|---|------|-------------|
| LW1 | `.withAuth()` puts it first in `appWrappers`, so it's the outermost wrapper: the top-level widget around every route, inside Core's localization, theme, and brand. | FR-054 |
| LW2 | It owns an `AppLifecycleListener`, and on every `onResume` calls `onResume` without waiting. The check never throws. | FR-038, US3 scenarios 4–5 |
| LW3 | It adds nothing to the screen, and never rebuilds `child` on a lifecycle change. | FR-054 |
| LW4 | It disposes its listener when it's disposed. | — |

The auth micro app keeps the rule, `checkSessionExpiry` ([auth-micro-app.md](auth-micro-app.md#the-expiry-check)); `core_kit` only decides when to run it. The example has a copy of this widget, because it doesn't depend on `core_kit`.

## The interceptor

`core_kit` has no interceptor of its own. The auth micro app's `apiCallInterceptor` is Foundations' `ApiCallInterceptor`, so `.withAuth()` lists it as it is (K3, [research R22](../research.md#r22-the-api-call-interceptor-contract-in-foundations)):

- It runs after the host's interceptors, so its `Authorization` replaces any they set (US6 scenario 3).
- Core masks every header an interceptor set in its "sent" records, so the log shows `Authorization` with its value masked (US4 scenario 1).
- When its `onRequest` rejects the call, Core stops it with that exception before it leaves. When its `onError` asks for a retry after a `401`, Core sends the call once more with the renewed token (US4 scenario 8).

## Conflicts

```dart
/// Type of conflict that stops `.withAuth()`.
enum CoreKitAuthConflictType { sessionChanges, signInPath, authMicroApp }

/// Exception thrown when `.withAuth()` is called on a configuration that
/// already connects a session or lists the auth micro app.
final class CoreKitAuthConflictException implements Exception {
  const CoreKitAuthConflictException({required this.conflicts});
  final Set<CoreKitAuthConflictType> conflicts;
}
```

Its `toString` names each conflict, for example `CoreKitAuthConflictException: the configuration already has a session stream (sessionChanges), a sign-in path (signInPath)`.

## Tests (FR-056)

`core_kit` has no example app. Its tests start the real Core with `.withAuth()`, register a demo data source with zero delay under `auth` before the auth micro app initializes, from a test-only micro app listed first after `.withAuth()`, and a sample micro app whose screen needs sign-in and is the initial location. Stores are in memory, registered through `CoreConfiguration.overrides`, so no plugin is reached. The token test uses Core's own `test/support/loopback_server.dart`, imported by relative path from the same commit. They cover:

| Suite | Checks | Spec |
|-------|--------|------|
| `with_auth/order_test.dart` | K3 on a configuration with two micro apps, two wrappers, and two interceptors | US6 scenario 1 |
| `with_auth/conflicts_test.dart` | each conflict alone, all three, and `.withAuth()` twice | US6 scenario 4 |
| `integration/guard_test.dart` | signed out, open the sample screen, land on `/auth/sign-in`, sign in, reach the sample screen | US6 scenario 2 |
| `integration/session_test.dart` | every micro app's `SessionContext` follows the auth micro app's states | US6, FR-054 |
| `lifecycle/lifecycle_watcher_test.dart` | LW1–LW4: a resume runs the check once; pausing, hiding, and inactive run nothing; the child isn't rebuilt | FR-038 |
| `integration/token_test.dart` | a call carries `Authorization: Bearer demo-at-…` at a loopback server, and a host interceptor's `Authorization` is replaced. `CoreBootstrap.run` always logs to `dart:developer`, so the masking is proven by Core's own tests and checked by hand in quickstart V7 | US6 scenario 3 |
| `integration/resume_test.dart` | an expired refresh token on resume sends the user to sign-in | US3 scenario 4 |
| `integration/sign_out_test.dart` | the sample micro app signs out through `/auth/v1/sign-out`, and lands on sign-in | US5 scenario 1 |
| `integration/production_test.dart` | `.withAuth()`, started in production, stops with `AuthDemoDataSourceInProductionException` | US6 scenario 5 |
| `integration/retry_test.dart` | a startup that fails after the session is followed, then retried, follows the session again from its current state | US3 scenario 7 |
| `architecture/single_import_test.dart` | `test/support/sample_host_startup.dart` imports only `package:core_kit/core_kit.dart` and the state adapter | SC-013, US6 scenario 6 |
| `architecture/dependency_rules_test.dart` | runtime dependencies are `flutter`, `core` by the path `../..`, and `auth_microapp` by tag `v0.1.0` | FR-052 |

## Container documentation (FR-057)

The container's `CLAUDE.md`, under "Where implementations live", gains:

> - **`core_kit`**, a package of Core's repository in `core/packages/core_kit/`, adapts the auth micro app to Core's host hooks: `.withAuth()` adds the auth micro app, its session stream and sign-in path, a lifecycle watcher, the top-level widget that runs the auth micro app's expiry check on every return to the foreground, and its API call interceptor, last among the API interceptors. Hosts that need sign-in depend on `core_kit` instead of Core.
