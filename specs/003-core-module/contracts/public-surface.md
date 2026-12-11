# Contract: Public Surface and Package Boundaries

This contract covers FR-001–FR-006, FR-074, FR-083, FR-088, and SC-009, SC-015, and SC-020. It lists what each library exports, what each package may depend on, and what stays internal. The decisions behind it are in [research R1, R2](../research.md#r1-repository-packages-and-sdk), and [R28](../research.md#r28-session-input-and-core_kit).

## Libraries

| Library | Used by | Exports |
|---------|---------|---------|
| `package:core/core.dart` | Micro app examples and the App Shell | `package:foundations/foundations.dart`, unchanged, plus Core's public types (below), including the contracts of the cross-cutting concerns that a host implements. |
| `package:foundations/foundations.dart` 0.5.0 | Every package | Everything in 0.4.0, with these changes: the error-related names that said "failure" say "exception"; the injector is added (`InjectorAbstraction`, `FactoryFunc`, `FactoryFuncAsync`, `DisposingFunc`, the `Injector` access point, `InjectorInstance`, `InjectorNotInitializedException`, and `InjectorAlreadyInitializedException`; Foundations implements none of its contracts, so the injector's implementation is in Core), with `MicroAppContext.registerIn` and `copyWith`; `MicroApp.initialize` takes no parameters ([dependency-injection.md](dependency-injection.md)); and the documentation of `SessionContext` changes (no session types are added; [session.md](session.md#foundations-050-no-session-types)). `switchable_state` 0.2.0 is re-exported unchanged. |
| `package:core_kit/core_kit.dart` (a later feature) | The App Shell, and micro app examples that need sign-in | `package:core/core.dart`, plus the `CoreConfiguration(...).withAuth()` extension. Built with the auth micro app, in its own repository ([R28](../research.md#r28-session-input-and-core_kit)). |

Every host declares and imports `core`, the Core repository's only package, or, once it exists, `core_kit`, which re-exports it. The App Shell also declares the Firebase SDKs, for its own implementations of the cross-cutting concerns, which it passes in its configuration ([research R2](../research.md#r2-how-hosts-depend-on-core)).

## `core`: public types

| Area | Types | Contract |
|------|-------|----------|
| Bootstrap | `CoreBootstrap`, `CoreRuntime`, `CoreRuntimeState`, `CoreConfiguration`, `CoreEnvironmentValues`, `CoreStartupExceptionBuilder`, `CoreNotFoundBuilder` | [bootstrap.md](bootstrap.md) |
| Dependency injection | `CoreHostType`, `CoreInjectorOverrides` | [dependency-injection.md](dependency-injection.md) |
| Startup errors | `CoreStartupException`, `CoreStartupProblem`, `CoreStartupProblemType` | [bootstrap.md](bootstrap.md) |
| Cross-cutting concerns: Core's defaults, which implement the Foundations contracts, and the keys Core adds | `CoreAnalytics`, `CoreAnalyticsEvent`, `CoreCrashReporter`, `CoreCrashReport`, `CoreAppLogger`, `CoreLogEntry`, `CoreFeatureFlags`, `CoreTelemetryKeys` | [telemetry.md](telemetry.md) |
| Stand-ins and stubs | `DevicePermissionsStandIn`, `CoreInterModuleStubEndpoint` (sealed), `CoreInterModuleStubDataEndpoint`, `CoreInterModuleStubWidgetEndpoint` | [device-and-storage.md](device-and-storage.md), [inter-module.md](inter-module.md) |
| Backend calls | `CoreApiHeader`, `CoreApiInterceptor`, `CoreApiCall` | [api-client.md](api-client.md) |
| Inter-module errors | `CoreEndpointRegistrationClosedException`, `CoreInvalidEndpointPayloadException` | [inter-module.md](inter-module.md) |

Every other implementation stays under `lib/src/`, most of it in `lib/src/implementations/`, and isn't exported:

- inter-module communication, the router and navigator, and the API request sender;
- the session context, `CoreSessionContext`, which Core builds from the host's session stream ([session.md](session.md));
- the stores, device permissions, and app information;
- `InjectorImpl`, the injector Core initializes as `Injector.I` (R32: every implementation lives in Core), and the unexported services it registers in `Injector.I`, `CoreServices` included (R33) ([dependency-injection.md](dependency-injection.md#injectorimpl));
- the shared services that log and hand calls over, the console and its records, the defaults' log records, masking, scrubbing, and error capture. The console has no public options ([console-lines.md](console-lines.md#no-options-fr-028)).

Core's own tests import them from `src/`.

## Dependencies

### `core` (runtime)

| Package | Constraint | Why |
|---------|-----------|-----|
| `flutter`, `flutter_localizations` | SDK | Widgets, Material, and localization delegates |
| `foundations` | git `ref: v0.5.0` | The contracts, with `design_system` 0.4.0 and `switchable_state` 0.2.0 |
| `go_router` | `^18.1.5` | Router ([R13](../research.md#r13-router-and-navigator)) |
| `dio` | `^5.11.1` | HTTP transport ([R9](../research.md#r9-http-transport-and-the-api-request-sender)) |
| `shared_preferences` | `^2.5.6` | General store ([R15](../research.md#r15-storage-and-the-reinstall-wipe)) |
| `flutter_secure_storage` | `^11.2.0` | Secure store ([R15](../research.md#r15-storage-and-the-reinstall-wipe)) |
| `permission_handler` | `^13.0.2` | Device permissions ([R16](../research.md#r16-device-permissions)) |
| `geolocator` | `^14.1.2` | Location accuracy and service status ([R16](../research.md#r16-device-permissions)) |
| `package_info_plus` | `^10.2.2` | App information ([R17](../research.md#r17-app-information)) |
| `clock` | `^1.1.3` | Testable time for timeouts and the wait for the first session state ([R28](../research.md#r28-session-input-and-core_kit)) |
| `get_it` | `^9.3.0` | The injector behind `Injector.I`, and the private services instance, each a `GetIt.asNewInstance()` ([R30](../research.md#r30-one-injector-injectori-locked-in-the-app-shell)) |

No vendor SDK (Firebase or any other), no micro app, no App Shell, and no state-management adapter. An architecture test reads `pubspec.yaml` and fails on anything else (SC-009).

### `core` (development)

`flutter_test`, `flutter_lints ^6.0.0`, `fake_async ^1.3.3`, `yaml ^3.1.4` (architecture tests), `switchable_state_test` 0.2.x, `switchable_state_riverpod` 0.2.x, `switchable_state_bloc` 0.2.x ([R23](../research.md#r23-state-management)), and the plugins' platform interfaces for in-memory doubles ([R24](../research.md#r24-test-strategy)).

### Foundations 0.5.0

No new runtime dependencies. The runtime dependencies stay `flutter`, `design_system`, and `switchable_state` (001 FR-003), with `switchable_state` pinned at 0.2.0 instead of 0.1.0. The development adapters and the example's adapter move to `^0.2.0` ([research R23](../research.md#r23-state-management)). `get_it` `^9.3.0` is added as a development dependency, for the reference injector in Foundations' tests, and to the example, whose host installs one ([R30](../research.md#r30-one-injector-injectori-locked-in-the-app-shell)).

## Rules

- `core`'s names must not clash with Foundations' names, which `core` re-exports.
- No global instances, service locators, or mutable static fields of Core's own (FR-005). An architecture test scans `lib/` for mutable `static` fields, and for get_it's global instance (`GetIt.I`, `GetIt.instance`). The only process-wide state Core touches is Foundations' `Injector.I`, which each startup attempt fills and its teardown empties ([dependency-injection.md](dependency-injection.md#lifecycle)), and Flutter's error hooks, which each bootstrap saves and restores ([R18](../research.md#r18-error-capture-and-crash-report-context)).
- In Foundations, `Injector._current` is the one allowed global; its architecture test lists it as the only exception. A second architecture test fails when a class in `foundations/lib/` implements a contract (R32).
- Core adds no capability to `MicroAppContext` (FR-006).
- Every public declaration follows the house dartdoc style, and analysis reports 0 issues (FR-074, SC-015).
