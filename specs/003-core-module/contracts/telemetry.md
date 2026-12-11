# Contract: Cross-Cutting Implementations, Error Capture, and Consent

This contract covers FR-011, FR-012, FR-014, FR-021–FR-024, FR-063–FR-072, and SC-005, SC-012, and SC-016. The decisions behind it are in [research R29](../research.md#r29-cross-cutting-implementations-are-foundations-implementations-amended-by-r31) and [R31](../research.md#r31-default-telemetry-logs-through-dartdeveloper-with-streams-and-the-console-has-no-options), which supersede the adapter design of R5 and R18–R21. What is specific to Firebase is guidance for the App Shell's feature, in [research R27](../research.md#r27-guidance-for-the-app-shells-firebase-implementations).

## How Core uses an implementation

- A host passes up to four implementations on `CoreConfiguration`, typed by the Foundations contracts themselves: `analytics`, `crashReporter`, `logger`, and `featureFlags` ([bootstrap.md](bootstrap.md#coreconfiguration)). The App Shell builds its own, such as a `FirebaseAnalyticsImpl implements Analytics`, and passes them.
- A parameter left out gets Core's public default for that concern, created by the configuration's constructor: a new `CoreAnalytics`, `CoreCrashReporter`, `CoreAppLogger`, or empty `CoreFeatureFlags` ([below](#cores-defaults)). The configuration's fields are never `null`, so an example passes none of the four.
- Core wraps the implementation in use once per micro app ([R6](../research.md#r6-per-micro-app-facades-over-shared-services)). For every call, the wrapper:
  1. adds the micro app's id under `CoreTelemetryKeys.microAppId` (`micro_app_id`) to the properties or the context, replacing a micro app's own value under that key;
  2. hands the call to the implementation;
  3. catches what the implementation throws or returns as a failed future, so a micro app's call never fails because of it. A failing flag read gives the flag's default.
- Core never starts or disposes an implementation, its defaults included: they belong to the configuration. The App Shell creates and starts its implementations in `main` before it calls `CoreBootstrap.run`, and disposes them after Core's runtime.
- Only Core's defaults log the `analytics`, `crash`, `log`, and `flags` records. A host's implementation logs only what it logs by itself, such as a vendor SDK's own output, which is the host's to turn off. Core's diagnostics (network, inter-module, navigation, session, storage, and permissions) log in every host ([console-lines.md](console-lines.md)).
- A host may pass its own instance of one of Core's defaults, for example to keep a `CoreFeatureFlags` and change values while the app runs, or to listen to a `CoreAnalytics`'s `events` from a debug screen.

```dart
/// Keys that Core adds to the properties and context it hands to analytics,
/// crash reporting, and logging implementations.
abstract final class CoreTelemetryKeys {
  static const microAppId = 'micro_app_id';   // every call a micro app makes
  static const route = 'route';               // uncaught errors only
  static const uncaughtReason = 'uncaught';   // reason of an uncaught error
}
```

### What Core hands over, and when

| Call | When Core makes it | Requirement |
|------|--------------------|-------------|
| `logEvent`, `logScreenView` | Each analytics call of a micro app, with `micro_app_id` | FR-021 |
| `recordError` | Each handled error of a micro app, scrubbed, with `micro_app_id` in the context | FR-067, FR-068 |
| `recordError` with reason `uncaught` | Each uncaught error, once, from the hooks [below](#error-capture-fr-064fr-068), with the route and the micro app that declares it in the context | FR-065, FR-066 |
| `recordError` with reason `startup failed` or `micro app failed to dispose` | A startup exception, or a micro app whose `dispose` failed | FR-064, FR-019 |
| `setUserIdentifier` | Each session change: the identity's pseudonymous id, or `null` when signed out | FR-057 |
| `log` | Each log entry of a micro app, at every level, with `micro_app_id` | FR-011 |
| `valueOf`, `changes` | Each flag read, and each listener of a micro app | FR-071 |

## Silent concerns (FR-014)

A host makes a concern silent by passing its own implementation that does nothing. Core has no console topics to silence ([R31](../research.md#r31-default-telemetry-logs-through-dartdeveloper-with-streams-and-the-console-has-no-options)).

## Core's defaults

Each default implements the Foundations contract and is exported from `package:core/core.dart`, so an example or a test can also create one. Signatures are abridged; the full dartdoc follows the house style (FR-072).

| Concern | Default | Behavior | Requirement |
|---------|---------|----------|-------------|
| Analytics | `CoreAnalytics implements Analytics` | One `analytics` record per event and screen view, named after `micro_app_id`, and one `CoreAnalyticsEvent` on `events`. Sends nothing. | FR-021, FR-096, SC-005 |
| Crash reporting | `CoreCrashReporter implements CrashReporter` | One `crash` record per error: type, scrubbed message, reason, context, route, and up to 5 frames without Core's own, and one `CoreCrashReport` on `reports`. Marked `uncaught` for reason `uncaught`. A framework error logs its type only. `setUserIdentifier` keeps the id and logs nothing. | FR-022, FR-096 |
| Logging | `CoreAppLogger implements AppLogger` | One `log` record per entry, at every level, with the scrubbed error on its own line, and one `CoreLogEntry` on `entries`. | FR-023, FR-096 |
| Feature flags | `CoreFeatureFlags implements FeatureFlags` | Values set in code. `set` and `remove` change them while the app runs, log one `flags` record each, and notify `changes`. A missing value, or one of another type, gives the default and logs `fell back to default` once per key. | FR-024 |

Each record is masked and goes to `dart:developer`'s `log` under the name `core`, except in a release build. The defaults know nothing of Core's runtime: nothing binds them, and nothing disposes them. The streams carry the values as given, unmasked, for tests and an example's debug screens inside the app.

```dart
final class CoreAnalytics implements Analytics {
  CoreAnalytics();
  Stream<CoreAnalyticsEvent> get events; // name, isScreenView, properties
  Future<void> dispose();                // closes events
}

final class CoreCrashReporter implements CrashReporter {
  CoreCrashReporter();
  Stream<CoreCrashReport> get reports;   // error, stackTrace, reason, context
  String? get userIdentifier;            // the last id set, or null
  Future<void> dispose();                // closes reports
}

final class CoreAppLogger implements AppLogger {
  CoreAppLogger();
  Stream<CoreLogEntry> get entries;      // level, message, error, stackTrace, context
  Future<void> dispose();                // closes entries
}

final class CoreFeatureFlags implements FeatureFlags {
  CoreFeatureFlags([Map<String, Object> values = const {}]);
  int get valueCount;                    // shown in the startup summary
  void set(String key, Object value);    // logs the change, notifies changes
  void remove(String key);               // reads give the default again
  Future<void> dispose();                // closes changes
}
```

## Error capture (FR-064–FR-068)

| Hook | What Core does |
|------|----------------|
| Core's guarded zone (`runZonedGuarded` around the whole startup and the runner) | Calls `recordError(reason: uncaught)` for an uncaught error from any code that started in the zone. Its `print` hook drops every line in a production release build and passes them through otherwise ([R7](../research.md#r7-console-output-one-sink-one-record-per-event)). |
| `FlutterError.onError` | `FlutterError.presentError(details)`, except in a production release build. Then `recordError(reason: uncaught)` with the `FlutterError`. |
| `PlatformDispatcher.instance.onError` | `recordError(reason: uncaught)`, then return `true`. |
| `Isolate.current.addErrorListener` | `recordError(reason: uncaught)`, skipping errors already recorded through another hook. |

The crash reporter in use exists before the first startup step, because the host or the configuration created it before `CoreBootstrap.run` was called. Every uncaught error, a failing `initialize`, and a startup exception therefore reach it (FR-064). The context of an uncaught error holds `route`, the pattern of the route on top, and `micro_app_id`, the micro app that declares it, when the router exists. The previous handlers come back at teardown ([R18](../research.md#r18-error-capture-and-crash-report-context)). Errors thrown by `initialize` and `dispose` reach the crash reporter through the container, scrubbed like every other error (FR-068). Native crashes and hangs are the host implementation's to capture, where its vendor offers it (FR-065).

## Consent

Core has no collection switch. Consent is the App Shell's: its implementations collect nothing until the user answers, stop when the user withdraws consent, and turn their vendor's own collection on and off. Core's defaults collect nothing, so their records are logged whatever the choice. The vendor calls that the App Shell makes start from [research R27](../research.md#r27-guidance-for-the-app-shells-firebase-implementations).

## Documentation (FR-072)

Core's README and the dartdoc of `CoreConfiguration` and the defaults state what an implementation receives, when, and what the host must do itself: start and dispose its implementations, turn its vendor's collection on and off, and turn its vendor's own printing off. The Firebase platform settings and the release pipeline for readable crash reports are the App Shell's, and start from [research R27](../research.md#r27-guidance-for-the-app-shells-firebase-implementations).
