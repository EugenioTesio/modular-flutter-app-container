# Contract: API Client and API Headers

This contract covers FR-025, FR-050–FR-052, FR-079, FR-087, and SC-006 and SC-024. It describes the client that every micro app gets as `MicroAppContext.apiClient`. The decisions behind it are in [research R9 and R12](../research.md#r9-http-transport-and-the-api-request-sender), and [R28](../research.md#r28-session-input-and-core_kit) for tokens.

## Request sender

Each `send(ApiRequest)` runs these steps in order. It never throws (FR-051).

| # | Step | Rules |
|---|------|-------|
| P1 | Validate | `path` starts with `/`. Header names and values are valid HTTP tokens. `body` is JSON-encodable, or a `Map<String, String>` under a form-encoded `Content-Type`. Otherwise the call returns `invalidRequest`, and no call is made. |
| P2 | Resolve | Address = the base address's path, then the request's `path`, then `queryParams`, encoded. `https://api.example.com/v1` plus `/accounts` gives `https://api.example.com/v1/accounts` (FR-050). |
| P3 | API headers | Each `CoreApiHeader` provider is awaited within its time limit, with the method and the resolved address. A `null` answer leaves the header out. An exception or timeout skips that header and logs a `warning` that names it. An API header replaces a same-named request header (FR-087). |
| P4 | Interceptors | The host's API interceptors run in list order ([below](#api-interceptors)). They can add or replace headers, `Authorization` included, or stop the call. Core adds no token itself: the auth micro app's interceptor attaches the access token ([S10](session.md#rules)). |
| P5 | Send | Through the transport, with a timer for the whole call set to the environment's `callTimeout` (30 seconds by default). When it fires, the call is cancelled and returns `timeout` (FR-052). |
| P6 | Classify | Per the table below, into exactly one outcome (FR-051). |
| P7 | 401 | Return `unauthorized`, with no refresh and no resend. |
| P8 | Print | One request line before P5 and one outcome line after P6 ([console-lines.md](console-lines.md)). |

Retries: none. Core doesn't retry exceptions or queue calls while offline (spec assumption "Retries").

## Exception classification (FR-051)

| What happened | Result |
|---------------|--------|
| Status 200–399 | `Ok(ApiResponse(statusCode, body, headers))` |
| Status 401 | `ApiException(type: unauthorized, statusCode: 401, body)` |
| Other 4xx | `clientError`, with the status code and body |
| 5xx | `serverError`, with the status code and body |
| The P5 timer fired, or dio reported a connect, send, or receive timeout | `timeout` |
| `SocketException` or a host lookup error (dio `connectionError`) | `noConnectivity` |
| `HandshakeException`, `TlsException`, or dio `badCertificate` | `badCertificate` |
| P1 failed | `invalidRequest` |
| The body declares JSON but doesn't decode | `invalidResponse`, with the status code |
| Any other error inside the client | `unknown` |

**Decoding**: JSON content types decode to a `Map`, a `List`, or a primitive. `text/*` stays a `String`. An empty body is `null`. Response headers are flattened: several values of one name are joined with `, `.

## API headers (FR-087)

```dart
/// Value that adds one header to every backend call.
///
/// Use this for tools that need their header on every call, such as a fraud
/// prevention SDK's device token.
///
/// Built-in: Core asks for the value before each call, and masks the value
/// in console lines.
@immutable
final class CoreApiHeader {
  /// Creates an API header.
  ///
  /// Parameters:
  /// * [name] - The header's name; not `Authorization`, which is reserved for
  ///   API interceptors, and unique among the host's headers
  ///   (case-insensitive).
  /// * [value] - Function that gives the value for one call, or `null` to
  ///   leave the header out of it.
  /// * [timeLimit] - Optional time [value] may take; defaults to 2 seconds.
  const CoreApiHeader({
    required String name,
    required Future<String?> Function(ApiMethod method, Uri address) value,
    Duration timeLimit = const Duration(seconds: 2),
  });
}
```

API header values never appear in logs, analytics, crash reports, or traces (FR-087).

## API interceptors

The host's `apiInterceptors` (FR-090).

```dart
/// Contract for code that runs before each backend call made through Core's
/// API client.
///
/// Use this to add headers that depend on state, such as an access token, or
/// to stop a call that can't succeed, such as one made after the session
/// expired.
///
/// This is **not** an API header: an API header is static configuration and
/// can't be `Authorization`; an interceptor can set it.
///
/// Built-in: Core runs the host's interceptors in list order, after the host
/// headers and before sending. Core doesn't know what they do. `core_kit`
/// adds the auth micro app's, which checks the session and attaches the
/// access token.
abstract interface class CoreApiInterceptor {
  /// Decides what happens to one call before it is sent.
  ///
  /// Parameters:
  /// * [call] - The method, the resolved address, and the headers set so far,
  ///   which the interceptor can add to or replace.
  ///
  /// Returns `Ok` to let the call go on, or `Err` with an [ApiException]
  /// to stop it.
  Future<Result<void, ApiException>> onRequest(CoreApiCall call);
}
```

`CoreApiCall` is the call as the interceptor sees it: `method` (`ApiMethod`), `uri` (the resolved `Uri`), `owner` (the calling micro app's id, or `null` for the host), and `headers`, a case-insensitive map it can change. It carries no body, so an interceptor can't read or change the payload.

| Rule | Behavior |
|------|----------|
| Order | List order. Later interceptors see the headers earlier ones set. A header an interceptor sets replaces a same-named request or API header. |
| Stop | An `Err` stops the call: no later interceptor runs, nothing is sent, and the caller gets that exception. |
| Throw | An interceptor that throws stops the call with `unknown`, and Core logs a `warning` that names the interceptor, never the error's message. |
| Time | No limit of its own: the call's `callTimeout` counts from the first interceptor. |
| Masking | Every header an interceptor sets is masked in console lines, and never reaches logs, analytics, crash reports, or traces. |

## Test doubles (FR-012, FR-079)

- An `ApiClient` that a micro app's example registers in its `overrides`, unnamed or under one micro app's id, replaces the client in that example and in automated tests ([dependency-injection.md](dependency-injection.md#overrides)). The App Shell can't replace it.
- Core's own tests run the real request sender against an in-process `HttpServer` on the loopback address ([R24](../research.md#r24-test-strategy)). No backend is mocked in any host (FR-079).
