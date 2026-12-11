# Contract: Dependency Injection, Host Type, and Overrides

This contract covers FR-005, FR-012, FR-091–FR-095, and SC-010 and SC-011. The decisions behind it are in [research R30](../research.md#r30-one-injector-injectori-locked-in-the-app-shell) and [R32](../research.md#r32-implementations-live-in-core). Signatures are abridged. The full dartdoc follows the house style in CLAUDE.md.

## Foundations: `Injector.I`

Foundations 0.5.0 takes the injector abstraction of the user's earlier package as it is. Foundations implements no contract (R32), so it adds only `Injector`, an access point that holds the implementation a host initializes and implements nothing. The implementation, `InjectorImpl`, lives in Core:

```dart
/// Contract that registers and returns dependencies by type and optional name.
abstract class InjectorAbstraction {
  T? get<T extends Object>({dynamic param1, dynamic param2, String? instanceName, Type? type});
  Future<T?> getAsync<T extends Object>({dynamic param1, dynamic param2, String? instanceName, Type? type});
  void registerFactory<T extends Object>(FactoryFunc<T> factoryFunc, {String? instanceName, bool override = false});
  void registerFactoryAsync<T extends Object>(FactoryFuncAsync<T> factoryFunc, {String? instanceName, bool override = false});
  T registerSingleton<T extends Object>(T instance, {String? instanceName, bool? signalsReady, DisposingFunc<T>? dispose, bool override = false});
  void registerSingletonAsync<T extends Object>(FactoryFuncAsync<T> factoryFunc, {String? instanceName, /* … */ bool override = false});
  void registerLazySingleton<T extends Object>(FactoryFunc<T> factoryFunc, {String? instanceName, DisposingFunc<T>? dispose, bool override = false});
  bool isRegistered<T extends Object>({Object? instance, String? instanceName});
  Future<void> reset({bool dispose = true});
  Future<void> unregister<T extends Object>({Object? instance, String? instanceName, FutureOr<void> Function(T)? disposingFunction});
  Future<void> allReady({Duration? timeout, bool ignorePendingAsyncCreation = false});
}

/// Access point that holds the injector a host initialized; implements nothing.
abstract final class Injector {
  static InjectorAbstraction get I;          // throws InjectorNotInitializedException before init
  static InjectorAbstraction get instance;   // the same as I
  static bool get isInitialized;
  static InjectorInstance init(InjectorAbstraction injector);  // throws InjectorAlreadyInitializedException
}

/// Handle on the injector that init put behind Injector.I.
final class InjectorInstance {
  void dispose();  // empties Injector.I; never touches the registrations
}
```

Rules:

- `Injector._current` is the one process-wide slot in Foundations and Core (FR-005). Its holder, the `InjectorInstance`, is the only way to empty it, and a stale instance does nothing.
- `InjectorNotInitializedException` and `InjectorAlreadyInitializedException` are wiring mistakes, so they are thrown, not returned.
- `get` returns `null` when nothing is registered, as in the earlier package. A registration of a type that is already registered does nothing unless `override` is `true`.

## Each micro app's context and capabilities

`MicroAppContext` keeps its 12 typed fields and gains two members:

```dart
/// Registers this context and each of its 12 capabilities in [injector] under [instanceName].
void registerIn(InjectorAbstraction injector, {required String instanceName, bool override = false});

/// Returns a copy with the given capabilities replaced.
MicroAppContext copyWith({InterModuleCommunication? communication, ApiClient? apiClient, /* … the 12 */});
```

`ModularAppContainer.bootstrap` builds each micro app's context, registers it with `registerIn` under the micro app's id, and only then calls `initialize()`, which takes no parameters (FR-092, FR-094). A micro app reads what it needs anywhere in its code, and registers its own types next to them:

```dart
final class AccountsMicroApp implements MicroApp {
  static const microAppId = 'accounts';

  @override
  String get id => microAppId;

  @override
  Future<void> initialize() async {
    Injector.I.registerLazySingleton<AccountsRepository>(
      () => AccountsRepository(apiClient: Injector.I.get<ApiClient>(instanceName: microAppId)!),
    );
  }
}

// Both lookups return the same instance:
final analytics = Injector.I.get<MicroAppContext>(instanceName: AccountsMicroApp.microAppId)!.analytics;
final sameAnalytics = Injector.I.get<Analytics>(instanceName: AccountsMicroApp.microAppId)!;
```

Rules:

- A *context type* is `MicroAppContext` or one of its 12 capability types, registered under a micro app's id. Nothing is registered without a name: `Injector.I.get<Analytics>()` returns `null`.
- The capabilities are Core's per-micro-app facades: the telemetry wrappers that add `micro_app_id`, and the stores limited to the micro app's declared keys ([device-and-storage.md](device-and-storage.md#stores-fr-059)).
- Isolation between micro apps is a convention: a micro app can name another micro app's id, though in the App Shell it can't replace what is there.

## `InjectorImpl`

Core implements the abstraction over its own get_it instance (FR-091):

```dart
/// Implementation of InjectorAbstraction over its own get_it instance, which Core initializes as `Injector.I`.
final class InjectorImpl implements InjectorAbstraction {
  InjectorImpl({
    required CoreHostType hostType,
    required Map<String, Set<String>> storedKeysByMicroApp,  // its keys are the guarded ids
    required void Function(String message) onWarning,
  });

  /// The capability types of a MicroAppContext, one per field.
  static const Set<Type> capabilityTypes;

  /// Registers one of Core's unexported service types unnamed; no reset,
  /// override, or unregister removes or replaces it.
  void registerCoreService<T extends Object>(T instance);

  /// Removes every registration and resets its get_it instance.
  Future<void> close();
}
```

`InjectorImpl` is internal: micro apps see only `Injector.I`.

Rules:

- It runs over `GetIt.asNewInstance()`, one per startup attempt, and never touches `GetIt.I` or `GetIt.instance`. An architecture test fails on either in `lib/`.
- Core's unexported service types, `CoreApiRequestSender`, `CoreInterModuleRegistry`, `CoreServices`, and `CoreRouterNavigation` (once the router exists), are registered unnamed in `Injector.I` with `registerCoreService` ([R33](../research.md#r33-cores-internal-services-in-injectori)). `CoreApiClient`, `CoreInterModuleFacade`, and `CoreNavigator` read them there, so each takes only the micro app's id. A micro app can't name these types. With either host type, overriding or unregistering one has no effect and logs a warning, and `reset()` keeps them.
- Core's capabilities (the telemetry, the session, the backing stores, device permissions, and app information) are grouped in `CoreServices`, never registered by capability type. `CoreContextFactory` reads it from `Injector.I`, and the staged overrides, to build each context, so a micro app never reaches an unscoped capability. Core has no other get_it instance.
- A `KeyValueStore` or `SecureKeyValueStore` registered under a micro app's id, alone or in a context, is wrapped in `CoreScopedKeyValueStore` or `CoreScopedSecureKeyValueStore` with that micro app's declared keys (SC-011). A capability and its context's field share one wrapper.
- `reset()`, from any caller, removes the micro apps' own registrations and registers every core service, context, and capability again, so both lookups keep working. `close()` removes everything; only Core calls it, at teardown.

## Host type

```dart
/// Classification of the host that starts Core.
enum CoreHostType {
  appShell,  // the App Shell: every micro app's context and capabilities are locked
  example,   // a micro app's example: overrides take effect
}
```

`CoreConfiguration.hostType` is required (FR-093).

| Call under a micro app's id | `appShell` | `example` |
|-----------------------------|------------|-----------|
| `registerSingleton<T>(…, override: true)` on a context type | No effect, one warning line | Replaces it, and the other lookup follows |
| `registerFactory`, `registerLazySingleton`, or an async registration with `override: true` on a context type | No effect, one warning line | No effect, one warning line: use `registerSingleton` |
| `unregister<T>` of a context type, by name or by instance | No effect, one warning line | Removes it |
| Any call on a micro app's own types | Takes effect | Takes effect |
| `CoreConfiguration.overrides` | Ignored, one warning line | Applied ([below](#overrides)) |

When a capability is replaced in an example, the context is registered again as `context.copyWith(<that capability>)`. When the context is replaced, its 12 capabilities are registered again from the new context. So `Injector.I.get<MicroAppContext>(instanceName: id)!.apiClient` and `Injector.I.get<ApiClient>(instanceName: id)` stay the same instance.

Warning lines use the `startup` tag and the host as owner ([console-lines.md](console-lines.md)):

```text
[startup] host WARNING overrides have no effect in the App Shell
[startup] host WARNING override of ApiClient under transfers has no effect in the App Shell
[startup] host WARNING unregistering Analytics under transfers has no effect in the App Shell
[startup] host WARNING override of ApiClient under transfers has no effect: replace it with registerSingleton
```

## Overrides

```dart
/// Function that registers replacements of micro apps' capabilities.
typedef CoreInjectorOverrides = void Function(InjectorAbstraction injector);
```

It replaces `CoreOverrides`, which is removed. A micro app's example passes it in its configuration:

```dart
CoreConfiguration(
  hostType: CoreHostType.example,
  microApps: [TransfersMicroApp()],
  overrides: (injector) => injector
    ..registerSingleton<AppInfo>(FakeAppInfo())                                            // Core and every micro app
    ..registerSingleton<ApiClient>(FakeTransfersApiClient(), instanceName: 'transfers'),   // transfers only
  // …
);
```

Rules:

- The function runs first in startup step 2, against a staging `InjectorImpl` that is never initialized as `Injector.I`, before Core reads app information or the install marker's store ([bootstrap.md](bootstrap.md#startup-summary-fr-015)).
- A capability registered without a name replaces it for Core and every micro app. One registered under a micro app's id replaces it for that micro app only, and wins over an unnamed one. Either is one configuration entry, with no change in any micro app (SC-010).
- A backing `KeyValueStore` or `SecureKeyValueStore` replaces the platform store. Core still limits each micro app to its declared keys, and writes the install marker through it.
- The cross-cutting concerns are not overridden here: each has its own `CoreConfiguration` parameter (FR-011). A registration of a type that isn't a capability, or under a name that isn't a micro app's id, has no effect and prints a warning.
- Each override prints one line, and the startup summary names the replaced capability:

  ```text
  [startup] host overrode AppInfo
  [startup] transfers overrode ApiClient
  [startup] host WARNING override of ApiClient under payments has no effect: no micro app has that id
  ```

- A replaced `ApiClient` is for examples and automated tests only (FR-079). Core's own tests keep the real client, and point the environment's `baseUrl` at a local test server ([R24](../research.md#r24-test-strategy)).

## Lifecycle

```dart
// Startup step 2, each attempt:
final injector = InjectorImpl(hostType: configuration.hostType, storedKeysByMicroApp: {...}, onWarning: startup.warn);
final instance = Injector.init(injector);  // InjectorAlreadyInitializedException while another bootstrap is live
// … stage the overrides, build the services and the context factory, then
// container.bootstrap registers each context under its micro app's id and initializes the micro apps.

// Teardown, after container.dispose():
instance.dispose();
await injector.close();
```

- Only one bootstrap is live at a time (FR-095). A second `CoreBootstrap.run` while the first runs stops on the startup exception screen with `InjectorAlreadyInitializedException`, and the first keeps its injector.
- Retry tears the attempt down, including its injector, and initializes a new one.
- After teardown, `Injector.isInitialized` is `false`, and a new bootstrap starts from an empty injector. A test that starts Core disposes the runtime before the next test starts one.
