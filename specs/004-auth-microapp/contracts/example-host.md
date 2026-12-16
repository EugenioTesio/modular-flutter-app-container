# Contract: The Auth Micro App's Example

This contract covers FR-045–FR-050 and SC-001, and User Story 1. The example is the auth micro app's host: an Android and iOS app that starts Core with every capability, wires the auth micro app by hand, and shows another micro app using the session. The decisions behind it are in [research R16](../research.md#r16-the-auth-micro-apps-example).

## Layout

```text
example/
├── pubspec.yaml                 # name: auth_microapp_example, publish_to: none
│                                #   auth_microapp: path ..; core: git v0.2.0; switchable_state_riverpod ^0.2.0
├── analysis_options.yaml        # the package's rules
├── android/  ios/               # flutter create --platforms=android,ios
├── lib/
│   ├── main.dart                # environment, the auth micro app, CoreBootstrap.run
│   ├── example_auth_interceptor.dart
│   ├── example_auth_lifecycle_watcher.dart
│   ├── example_screens.dart     # not found, startup failed
│   └── sample/
│       ├── sample_micro_app.dart
│       └── sample_screen.dart
└── test/
    ├── startup_test.dart        # reaches the sign-in screen, with in-memory stores through overrides
    └── wiring_test.dart         # the hand wiring matches .withAuth()'s order
```

## `main.dart`

```dart
Future<void> main() async {
  final environment = AppInfoEnvironment.values.byName(
    const String.fromEnvironment('AUTH_EXAMPLE_ENVIRONMENT', defaultValue: 'development'),
  );
  const stateAdapter = RiverpodStateAdapter();
  final auth = AuthMicroApp(
    dataSource: AuthDemoRemoteDataSource(
      delay: const Duration(milliseconds: 800),
      accessTokenLifetime: const Duration(seconds: 60),
      refreshTokenLifetime: const Duration(minutes: 5),
    ),
    stateAdapter: stateAdapter, // the same adapter Core gets
  );
  final baseUrl = CoreEnvironmentValues(baseUrl: Uri.parse('https://api.auth-example.invalid'));

  await CoreBootstrap.run(
    runApp,
    configuration: CoreConfiguration(
      hostType: CoreHostType.example,
      microApps: [auth, SampleMicroApp()],
      environment: environment,
      environmentValues: {for (final value in AppInfoEnvironment.values) value: baseUrl},
      sessionChanges: auth.sessionChanges,
      signInPath: auth.signInPath,
      appWrappers: [ExampleAuthLifecycleWatcher.wrapperFor(auth)],
      apiInterceptors: [ExampleAuthInterceptor(auth.apiCallInterceptor)],
      stateAdapter: stateAdapter,
      initialLocation: SampleMicroApp.homePath,
      notFoundBuilder: ExampleScreens.notFound,
      startupExceptionBuilder: ExampleScreens.startupFailed,
    ),
  );
}
```

| # | Rule | Requirement |
|---|------|-------------|
| E1 | Starts through `CoreBootstrap.run` as `CoreHostType.example`, with no analytics, crash reporter, logger, or feature flags passed, so Core's defaults log what the auth micro app sends. | FR-046 |
| E2 | Wires the auth micro app like `.withAuth()`: first in `microApps`, its stream and path, a lifecycle watcher that runs its expiry check as the first app wrapper, and its API call interceptor last among the interceptors. | FR-047 |
| E3 | Development by default. `--dart-define=AUTH_EXAMPLE_ENVIRONMENT=production` starts in production, where the demo data source stops startup with `AuthDemoDataSourceInProductionException`. | FR-031, US1 scenario 5 |
| E4 | Nothing to set up: no backend, account, key, or configuration file. The base address uses the `.invalid` top-level domain, which never resolves. | FR-050, SC-001 |
| E5 | `ExampleAuthInterceptor` and `ExampleAuthLifecycleWatcher` are copies of `core_kit`'s `CoreKitAuthInterceptor` and `CoreKitAuthLifecycleWatcher`. | FR-047, spec Assumptions |

## The sample micro app

```dart
final class SampleMicroApp implements MicroApp {
  static const microAppId = 'sample';
  static const homePath = '/sample';
  // storedKeys: {}; one route; no endpoints of its own.
}
```

| Route | Requires sign-in | Shows |
|-------|------------------|-------|
| `/sample` | yes (the initial location) | `DsPageScaffold` "Signed in" with the identity, a "Send a test call" button and its outcome, and a "Sign out" button |

| # | Rule | Requirement |
|---|------|-------------|
| SM1 | Reads the identity from its context's `session.current`, and follows `session.changes`. Shows the display name and the email, or the generic label "Signed-in user" when there is neither. | FR-048, spec Edge Cases |
| SM2 | "Send a test call" sends `ApiRequest(method: ApiMethod.get, path: '/me')` through its API client, and shows the outcome: the status code, or the `ApiException`'s type (`noConnectivity` with the `.invalid` address). Core's log shows the call with `Authorization` masked, and a renewal when there was one. | FR-048, FR-050, US4 scenario 1 |
| SM3 | "Sign out" requests `/auth/v1/sign-out` through its inter-module communication. Core's guard then shows the sign-in screen. | FR-048, US5 scenario 1 |
| SM4 | It never sees a token. | FR-044 |

## The example's own screens (FR-049)

| Builder | Shows |
|---------|-------|
| `ExampleScreens.notFound` | "Page not found" and the location that was requested |
| `ExampleScreens.startupFailed` | "The app couldn't start", Core's details when there are any (non-release builds), and a "Try again" button that calls `retry` |

The texts are English, in the example itself. Core has none of its own.
