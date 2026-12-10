# Contract: Bootstrap, Configuration, and Startup

This contract covers FR-007–FR-019, FR-054, FR-081, FR-082, FR-084, FR-093, FR-095, and SC-001, SC-002, SC-010, SC-013, and SC-019. The decisions behind it are in [research R4–R6](../research.md#r4-startup-sequence-and-corebootstrap) and [R30](../research.md#r30-one-injector-injectori-locked-in-the-app-shell). The injector, the host type, and the overrides are in [dependency-injection.md](dependency-injection.md). Signatures are abridged. The full dartdoc follows the house style in CLAUDE.md.

## `CoreBootstrap` and `CoreRuntime`

```dart
/// Class that starts Core for one host, then hands the app to Flutter.
///
/// Use this as the first statement of `main` in the App Shell and in every
/// micro app example. Both run the same code; only the configuration differs.
///
/// This is **not** a widget: the host never builds Core's app itself, and
/// never calls `WidgetsFlutterBinding.ensureInitialized` before it.
///
/// Built-in: it guards the whole startup in one error zone, starts the
/// cross-cutting concerns before anything else touches the device, the
/// network, or a micro app, and keeps the native splash screen up until the
/// first screen is ready.
///
/// Usage from a micro app example:
/// ```dart
/// Future<void> main() async {
///   await CoreBootstrap.run(runApp, configuration: configuration);
/// }
/// ```
abstract final class CoreBootstrap {
  /// Starts Core, then passes the first screen to [runner].
  ///
  /// Parameters:
  /// * [runner] - Function that shows a root widget, normally Flutter's
  ///   `runApp`. A widget test passes `tester.pumpWidget`, and a host can
  ///   wrap the app before running it. Called again after a retry.
  /// * [configuration] - Everything the host gives Core.
  /// * [onStartupException] - Optional callback that receives every startup
  ///   exception, before the exception screen shows.
  ///
  /// Returns the [CoreRuntime] once [runner] has the app or the startup
  /// exception screen. Never throws: a failed startup shows that screen.
  static Future<CoreRuntime> run(
    FutureOr<void> Function(Widget app) runner, {
    required CoreConfiguration configuration,
    void Function(Object error, StackTrace stackTrace)? onStartupException,
  });
}

/// Handle on the Core that [CoreBootstrap.run] started for one host.
///
/// Use this in tests, and in examples that start Core again, to tear the
/// previous one down first.
final class CoreRuntime {
  /// Tears down the micro apps in reverse order, then Core's own resources,
  /// and puts Flutter's error hooks back. Calling it again does nothing.
  Future<void> dispose();
}
```

States: `starting` (the runner not called yet, so the native splash shows) → `running`, or `starting` → `failed` (the exception screen) → `starting` again on retry. `dispose` from any state runs the teardown. The startup steps and their order are in [research R4](../research.md#r4-startup-sequence-and-corebootstrap).

### Startup code (SC-001, SC-002)

A micro app example (`example/lib/main.dart`; 24 lines with no stubs). `NotFoundScreen` and `StartupExceptionScreen` are the example's own screens, with its own texts. It passes no implementation of the cross-cutting concerns, so Core uses its console implementations, and connects no session, so the user stays signed out:

```dart
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';
import 'package:transfers/transfers.dart';

Future<void> main() async {
  await CoreBootstrap.run(
    runApp,
    configuration: CoreConfiguration(
      hostType: CoreHostType.example,
      microApps: [TransfersMicroApp()],
      environment: AppInfoEnvironment.development,
      environmentValues: {
        AppInfoEnvironment.development: CoreEnvironmentValues(
          baseUrl: Uri.parse('https://dev.api.example.com'),
        ),
      },
      stateAdapter: RiverpodStateAdapter(),
      initialLocation: '/transfers',
      notFoundBuilder: (context, location) => NotFoundScreen(location),
      startupExceptionBuilder: (context, details, retry) =>
          StartupExceptionScreen(details: details, onRetry: retry),
    ),
  );
}
```

Core has no example app. Its tests keep this startup in `test/support/sample_startup.dart`, as a function that takes the runner (quickstart V3).

The App Shell runs the same code with its own micro app list. Once the auth micro app exists, it depends on `core_kit`, which re-exports Core, and calls `.withAuth()` on its configuration: `core_kit` adds the auth micro app first, connects its session stream and sign-in path, adds its lifecycle widget to `appWrappers`, and adds its interceptor, which checks the session and attaches the access token, to `apiInterceptors` ([session.md](session.md#through-core_kit-a-later-feature)). A micro app example that needs sign-in does the same. The App Shell also passes its own implementations of the Foundations contracts, which live in its repository: it creates and starts them, then adds their import and four configuration entries ([R29](../research.md#r29-cross-cutting-implementations-are-foundations-implementations), [R27](../research.md#r27-guidance-for-the-app-shells-firebase-implementations)). The names below are illustrative; they are the App Shell's to choose:

```dart
import 'package:core_kit/core_kit.dart';
import 'telemetry/firebase_implementations.dart';
// …
    configuration: CoreConfiguration(
      hostType: CoreHostType.appShell,
      microApps: [AccountsMicroApp(), TransfersMicroApp()],
      // environment, environmentValues, stateAdapter, initialLocation, …
      analytics: FirebaseAnalyticsImpl(),           // implements Analytics
      crashReporter: FirebaseCrashReporterImpl(),   // implements CrashReporter
      logger: CrashlyticsAppLoggerImpl(),           // implements AppLogger
      featureFlags: RemoteConfigFeatureFlagsImpl(), // implements FeatureFlags
    ).withAuth(),
```

Where the App Shell starts its vendor SDKs, such as `Firebase.initializeApp`, before `CoreBootstrap.run` is an open point ([R29](../research.md#r29-cross-cutting-implementations-are-foundations-implementations)), because the binding they need must start in Core's zone.

## `CoreConfiguration`

```dart
/// Value that holds everything a host gives Core at startup.
@immutable
final class CoreConfiguration {
  const CoreConfiguration({
    required CoreHostType hostType,
    required List<MicroApp> microApps,
    ModularAppHost host = const ModularAppHost(),
    List<CoreInterModuleStubEndpoint> stubs = const [],
    required AppInfoEnvironment environment,
    required Map<AppInfoEnvironment, CoreEnvironmentValues> environmentValues,
    Analytics? analytics,
    CrashReporter? crashReporter,
    AppLogger? logger,
    FeatureFlags? featureFlags,
    CoreInjectorOverrides? overrides,
    Stream<SessionState>? sessionChanges,
    String? signInPath,
    List<CoreApiHeader> apiHeaders = const [],
    List<TransitionBuilder> appWrappers = const [],
    List<CoreApiInterceptor> apiInterceptors = const [],
    required StateAdapter stateAdapter,
    ValueListenable<DsBrand>? brand,
    required String initialLocation,
    List<Locale> supportedLocales = const [Locale('en')],
    bool returnToRequestedLocation = true,
    required CoreNotFoundBuilder notFoundBuilder,
    required CoreStartupExceptionBuilder startupExceptionBuilder,
  });

  /// Returns a copy with the given fields replaced; every other field is kept.
  ///
  /// Parameters: one optional parameter per field above, of the same type.
  ///
  /// A parameter left out, or `null`, keeps the current value, so `copyWith`
  /// can't clear a field.
  CoreConfiguration copyWith({
    List<MicroApp>? microApps,
    Stream<SessionState>? sessionChanges,
    String? signInPath,
    List<TransitionBuilder>? appWrappers,
    List<CoreApiInterceptor>? apiInterceptors,
    // … one optional parameter for every other field
  });
}
```

| Field | Rules | Requirement |
|-------|-------|-------------|
| `hostType` | `CoreHostType.appShell` or `CoreHostType.example`. The App Shell locks every micro app's context and capabilities in `Injector.I`, and ignores `overrides` with a warning; an example applies them ([dependency-injection.md](dependency-injection.md#host-type)). | FR-093 |
| `microApps` | Initialization order, which Core keeps. A host that connects the auth micro app lists it first, so its first state is usually ready before the first screen; `core_kit` does that for the host. | FR-007, FR-082 |
| `host` | The host's routes, localization delegates (its own texts, including those of its not-found and startup exception screens), stored keys, and endpoints. Core adds its stored keys, and no localization delegate of its own. Core declares no route of its own. | FR-007, FR-010 |
| `stubs` | Example stand-ins for other micro apps' endpoints. Refused in production. | FR-030, FR-081 |
| `environment`, `environmentValues` | The entry for `environment` must exist. | FR-013 |
| `analytics`, `crashReporter`, `logger`, `featureFlags` | Optional implementations of the Foundations contracts `Analytics`, `CrashReporter`, `AppLogger`, and `FeatureFlags` ([telemetry.md](telemetry.md)). A parameter left out gets Core's default, so the fields are never `null`: a new `CoreAnalytics`, `CoreCrashReporter`, `CoreAppLogger`, or empty `CoreFeatureFlags`; pass `CoreFeatureFlags({…})` to set values in code. The defaults hold streams, so the constructor isn't `const`. Core never starts or disposes an implementation, its defaults included. | FR-011, FR-063, FR-064, FR-096 |
| `overrides` | Optional function that registers replacements of micro apps' capabilities, with the example host type only: unnamed for every micro app, or under one micro app's id. Each prints one startup line ([dependency-injection.md](dependency-injection.md#overrides)). | FR-012, FR-093 |
| `sessionChanges` | Optional stream of session states: the auth micro app's, through `core_kit`, an example's own, or a test's. Single-subscription is enough: Core subscribes once, in startup step 6, before any micro app initializes, and cancels at teardown. `null` keeps the user signed out. Core builds from it the one `SessionContext` every micro app gets ([session.md](session.md#rules)). | FR-054, FR-082 |
| `signInPath` | Optional location of the sign-in route, where the guard sends signed-out users. A route must be declared there, and must not need sign-in. Required when any route needs sign-in. | FR-044, FR-084 |
| `apiHeaders` | Unique names. `Authorization` is refused: it is reserved for API interceptors. | FR-087 |
| `appWrappers` | Widgets Core puts around every route, in `MaterialApp.router`'s `builder`, inside its localization, theme, and brand. The first in the list is outermost. Core doesn't know what they do; the auth micro app's lifecycle widget, added by `core_kit`, is one. | FR-089 |
| `apiInterceptors` | Run in list order before each call, after the API headers ([api-client.md](api-client.md#api-interceptors)). Core doesn't know what they do; the auth micro app's, added by `core_kit`, checks the session and attaches the access token. | FR-090 |
| `stateAdapter` | The root `StateScope`'s adapter. | FR-018 |
| `brand` | Optional live brand. `null` means `DsBrand.whiteLabel`. A new value applies on the next frame, without a restart. | FR-018 |
| `initialLocation` | Where the app opens, and where sign-in lands after a session ends. | FR-007, FR-045 |
| `supportedLocales` | Passed to `MaterialApp.router`. | FR-018 |
| `returnToRequestedLocation` | Whether a guarded deep link resumes after sign-in. | FR-044 |
| `notFoundBuilder`, `startupExceptionBuilder` | Required. The host's own screens, with its own texts: Core has no screens or texts ([below](#startup-exception-screen)). | FR-017, FR-047 |

```dart
/// Value that holds one environment's settings.
@immutable
final class CoreEnvironmentValues {
  const CoreEnvironmentValues({
    required Uri baseUrl,                                    // absolute http or https address
    Duration callTimeout = const Duration(seconds: 30),      // FR-052
  });
}
```

Settings that a host's own implementations need, such as a Firebase project for each environment, go to those implementations, because `core` has no vendor types (FR-013). An implementation that can't start without one stops startup in step 3.

## Host type and overrides

`CoreHostType` and `CoreInjectorOverrides` (it replaces `CoreOverrides`, which is removed) are in [dependency-injection.md](dependency-injection.md). In short:

- The App Shell passes `CoreHostType.appShell`. Core ignores its `overrides` with one warning line, and no micro app can replace or remove its context or capabilities in `Injector.I`.
- A micro app's example passes `CoreHostType.example`. Its `overrides` function registers replacements before Core reads anything: unnamed for Core and every micro app, or under one micro app's id for that micro app.
- The cross-cutting concerns aren't overridden there: each has its own parameter on `CoreConfiguration` (FR-011).
- A custom implementation prints only what it prints by itself. The startup summary names it ([spec edge case](../spec.md#edge-cases)).

## Startup checks and `CoreStartupException`

```dart
/// Exception thrown when Core's configuration can't start, naming every problem.
final class CoreStartupException implements Exception {
  const CoreStartupException(List<CoreStartupProblem> problems);
}

/// Value that describes one problem found at startup.
@immutable
final class CoreStartupProblem {
  const CoreStartupProblem({required CoreStartupProblemType type, required String message});
}

/// Classification of a [CoreStartupProblem].
enum CoreStartupProblemType {
  missingEnvironmentValues,  // no entry for the environment
  standInInProduction,       // DevicePermissionsStandIn in production
  stubInProduction,          // any CoreInterModuleStubEndpoint in production
  authorizationApiHeader,   // a CoreApiHeader named Authorization
  duplicateApiHeader,       // two ApiHeaders with one name (case-insensitive)
  invalidBaseUrl,            // an environment's baseUrl isn't an absolute http or https address
  invalidApiHeaderName,     // a CoreApiHeader name that isn't a valid header name
  signInRouteNotDeclared,    // no route is declared at signInPath
  signInRouteRequiresSignIn, // the route at signInPath itself needs sign-in
  signInPathMissing,         // a route needs sign-in, and signInPath is null
}
```

- Core collects every problem it finds in one pass, and throws one exception, so a developer sees every culprit (FR-016).
- Problems found after the container's bootstrap (the three sign-in types) are thrown after `container.dispose()`.
- The container's own `ModularAppStartupException`, a `DuplicateEndpointException`, and a micro app's initialization exception pass through unchanged (FR-008).
- An `InjectorAlreadyInitializedException`, when another bootstrap is still live, passes through unchanged from step 2, and the live bootstrap keeps its injector (FR-095).

## Startup exception screen

```dart
/// Function that builds the screen shown when startup fails.
typedef CoreStartupExceptionBuilder =
    Widget Function(BuildContext context, String? details, VoidCallback retry);

/// Function that builds the screen shown for a location no route matches.
typedef CoreNotFoundBuilder = Widget Function(BuildContext context, Uri location);
```

Core has no screens or texts of its own: the host gives both builders, and translates their texts in its own localization delegates (FR-017, FR-047).

- On a failed startup, Core passes the runner an app that holds only the host's exception screen, with the host's localization delegates, `supportedLocales`, light and dark `DsTheme`s, and brand.
- `details` is the error's type and message, with credentials and quoted input removed ([R8](../research.md#r8-credential-masking-and-quoted-input-removal)), outside release builds, and `null` in a release build.
- `retry` tears down what started and runs the whole startup again, in the same zone.
- The not-found builder runs inside the running app, for a deep link that matches no route ([routing.md](routing.md#not-found-screen-fr-047)).

## The widget tree once running

```text
StateScope(adapter: configuration.stateAdapter)              FR-018
└── ValueListenableBuilder(configuration.brand)
    └── DsBrandScope(brand)
        └── MaterialApp.router(
              routerConfig: Core's GoRouter,                FR-040
              theme: DsTheme.fromBrand(brand, Brightness.light),
              darkTheme: DsTheme.fromBrand(brand, Brightness.dark),
              themeAnimationStyle: AnimationStyle.noAnimation,
              localizationsDelegates: [...container.localizationsDelegates, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
              supportedLocales: configuration.supportedLocales)
```

The container's delegates already start with the host's, Core's included (FR-018).

## Startup summary (FR-015)

Printed once in every non-release build, after the router is built, under the `startup` tag. It describes Core itself, so its lines have no sent or received marker ([console-lines.md](console-lines.md#grammar)):

```text
[startup] host environment: staging | host type: appShell
    analytics: FirebaseAnalyticsImpl | crash reporting: FirebaseCrashReporterImpl | logging: CrashlyticsAppLoggerImpl | feature flags: RemoteConfigFeatureFlagsImpl
    api client: Core (https://staging.api.example.com, timeout 30 s) | session: stream (sign-in /auth/sign-in) | storage: platform | device permissions: platform | app info: platform
    micro apps: auth, accounts, transfers
```

A micro app example that passes no implementation:

```text
[startup] host environment: development | host type: example
    analytics: CoreAnalytics | crash reporting: CoreCrashReporter | logging: CoreAppLogger | feature flags: CoreFeatureFlags (0 set)
    api client: Core (https://dev.api.example.com, timeout 30 s) | session: none (signed out) | storage: platform | device permissions: platform | app info: platform
    micro apps: transfers
```

Each concern shows its implementation's type name, Core's defaults included, so a forgotten implementation is visible. A capability that an example's `overrides` replaces for every micro app shows its type name and `(override)`, and replaced stores show `custom (override)`; each override also prints its own `overrode` line ([dependency-injection.md](dependency-injection.md#overrides)). A warning line appears when the production environment runs analytics or crash reporting on Core's defaults, because nothing would be collected:

```text
[startup] host WARNING the production environment runs without the host's analytics and crash reporting: nothing is collected
```

## Teardown (FR-019)

1. `container.dispose()`: the micro apps in reverse order. Each exception is reported through crash reporting, and the rest still run.
2. Core's resources: the lifecycle listener, Core's subscription to the session stream, the session context's `changes` and the flag streams, the router, the shared `Dio`, Core's own default cross-cutting implementations (never the host's), the attempt's injector (uninstalled from `Injector.I`, then closed) with the private services instance, and the error hooks, put back as they were before this bootstrap.
3. After teardown nothing is left: `Injector.isInitialized` is `false`, and a new `CoreBootstrap.run` starts from an empty runtime and an empty injector. That includes the second host in a test (FR-005, FR-095).
