# Contract: Inter-Module Communication and Stub Endpoints

This contract covers FR-026, FR-030–FR-039, FR-081, and SC-007 and SC-011. Core implements Foundations' `InterModuleCommunication` (001 [inter-module-communication.md](../../001-foundations-package/contracts/inter-module-communication.md)) with the behaviors below. The decisions behind it are in [research R6 and R14](../research.md#r14-inter-module-communication-and-stubs).

## Shape

```text
one registry per bootstrap
├── data registry:   url → (DataEndpointProvider, owner)
└── widget registry: url → (WidgetEndpointProvider, owner)

one facade per micro app (and one for the host)
└── InterModuleCommunication bound to the caller's id
```

`owner` is a micro app id, or `null` for the host's endpoints and stubs. Core fills it in from `container.endpointsByMicroApp` and `container.hostEndpoints` once `bootstrap` returns.

## Behaviors

| # | Behavior | Requirement |
|---|----------|-------------|
| I1 | A second registration of an address in one registry throws `DuplicateEndpointException(url, type)`. That includes a stub at an address an included micro app declares. Startup stops. | FR-031, FR-030 |
| I2 | Dispatch: an address not registered for the type gives 404 `endpoint_not_registered`. Otherwise a required parameter that is missing or `null` gives 400 `missing_required_parameters`, without calling the provider. Otherwise the provider is called. Required parameters come from the provider's declaration, never the caller's. Empty strings and undeclared parameters pass through unchanged. | FR-032 |
| I3 | A provider that throws gives the caller 500 with no details. The error goes to the **owner's** crash reporter (the host's for host endpoints and stubs), with reason `endpoint failed`, context `{url, type}`, and no parameter values or data. | FR-033 |
| I4 | `isRegistered` reads the registry and never calls a provider. | FR-034 |
| I5 | Foundations' conformance cases C01–C17 pass, each against a fresh registry. | FR-035, SC-007 |
| I6 | A call whose endpoint has a `traceName` records the name, the duration (a `Stopwatch`), and the status, 404 and 500 included. The trace appears in the call's `inter-module` record. Calls without a `traceName` aren't traced. Traces never hold values. | FR-036 |
| I7 | When `bootstrap` returns, both registries close. A later `register` or `registerWidget` through any facade throws `CoreEndpointRegistrationClosedException(url, type)`, and the registry doesn't change. | FR-037, SC-011 |
| I8 | Every call is attributed to the caller's facade. The `inter-module` record names the caller, and I3 names the owner. | FR-038 |
| I9 | In debug builds, data that fails `InterModuleValidator.isValidPayload` is reported as `CoreInvalidEndpointPayloadException(url)` through the owner's crash reporter. The caller still gets the data, unchanged. | FR-039 |
| I10 | Calls made during initialization aren't held back. They may get 404 `endpoint_not_registered`, as Foundations documents. | Spec edge case |

```dart
/// Exception thrown when code registers an endpoint after startup.
///
/// Built-in: Core closes the registries once the host's single registration
/// ends, so a 404 `endpoint_not_registered` always means the micro app isn't
/// in this build. A late registration is a wiring mistake, so it throws.
final class CoreEndpointRegistrationClosedException implements Exception {
  const CoreEndpointRegistrationClosedException({required String url, required EndpointType type});
}

/// Exception reported, in debug builds, when a provider returns data outside
/// the payload rule.
final class CoreInvalidEndpointPayloadException implements Exception {
  const CoreInvalidEndpointPayloadException({required String url});
}
```

## Stub endpoints (FR-030, FR-081)

```dart
/// Stand-in for an endpoint of a micro app that the example doesn't include.
///
/// Use this in a micro app's example. Production refuses it.
///
/// Built-in: Core registers stubs as host endpoints, so they follow the same
/// dispatch rules as real providers, and marks their records `(stub)`.
sealed class CoreInterModuleStubEndpoint {}

/// Stub for a data endpoint.
final class CoreInterModuleStubDataEndpoint extends CoreInterModuleStubEndpoint implements DataEndpointProvider {
  /// Creates a stub that always gives the same answer.
  const CoreInterModuleStubDataEndpoint.fixed({
    required String url,
    Set<String> requiredParameters = const {},
    required InterModuleCommunicationResponse<Map<String, Object?>> response,
  });

  /// Creates a stub whose answer is computed from the parameters.
  CoreInterModuleStubDataEndpoint.computed({
    required String url,
    Set<String> requiredParameters = const {},
    required FutureOr<InterModuleCommunicationResponse<Map<String, Object?>>> Function(Map<String, Object?> parameters) answer,
  });
}

/// Stub for a widget endpoint.
final class CoreInterModuleStubWidgetEndpoint extends CoreInterModuleStubEndpoint implements WidgetEndpointProvider {
  const CoreInterModuleStubWidgetEndpoint.fixed({
    required String url,
    Set<String> requiredParameters = const {},
    required InterModuleCommunicationResponse<Widget> response,
  });

  CoreInterModuleStubWidgetEndpoint.computed({
    required String url,
    Set<String> requiredParameters = const {},
    required InterModuleCommunicationResponse<Widget> Function(Map<String, Object?> parameters) answer,
  });
}
```

A stub's record shows the parameters it received and the answer it returned, once, marked `(stub)` (FR-030). Example from the spec (US3 scenario 5):

```dart
stubs: [
  CoreInterModuleStubDataEndpoint.fixed(
    url: '/accounts/v1/balances',
    requiredParameters: {'accountId'},
    response: InterModuleCommunicationResponse.success({'balance': 120.5}),
  ),
],
```
