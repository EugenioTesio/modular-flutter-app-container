# Contract: Console Lines

This contract covers FR-015 and FR-020–FR-029, FR-085, and SC-004, SC-005, SC-006, and SC-016. It defines what Core logs and when. The decisions behind it are in [research R7, R8](../research.md#r7-console-output-one-sink-one-record-per-event-amended-by-r31), and [R31](../research.md#r31-default-telemetry-logs-through-dartdeveloper-with-streams-and-the-console-has-no-options).

## Where and when Core logs

Every record goes to `dart:developer`'s `log`, under the name `core`, which DevTools' logging view and the IDE's debug console show. Records don't go to the `flutter run` terminal.

| Output | Debug and profile builds | Release build, not production | Release build of production |
|--------|--------------------------|-------------------------------|-----------------------------|
| Analytics, crash, log, and flags records of Core's defaults | Yes | No | No |
| Diagnostics: network, inter-module, navigation, session, storage, permissions | Yes | Yes | No |
| Startup summary | Yes | No | No |

Core logs the diagnostics itself, so they are the same in every host. The analytics, crash, log, and flags records are logged by Core's default implementations of those concerns ([telemetry.md](telemetry.md#cores-defaults)); a host's own implementation logs only what it logs by itself.

## No options (FR-028)

The console has no options, and nothing is exported for it. Every topic logs; a developer filters the log by tag in their tools. The limits are fixed: bodies are cut at 1,000 characters, a crash record keeps 5 stack frames, and the default logger logs every level. Core's internal startup takes a sink that tests use to collect the records.

## Grammar

```text
record    = line *( "\n" continuation )
line      = "[" tag [ " #" callId ] "] " owner [ " " direction ] " " details [ " (" mark *( ", " mark ) ")" ]
tag       = "analytics" / "crash" / "log" / "flags" / "network" / "inter-module"
          / "navigation" / "session" / "storage" / "permissions" / "startup"
owner     = micro-app-id / "host"
direction = "sent" / "received"          ; omitted only for the startup summary
mark      = "stub" / "stand-in" / "uncaught"
continuation = 4SP text                    ; stack frames and long summaries
```

- **Call ids** are decimal numbers, unique within one bootstrap. They pair a request with its outcome (FR-020).
- **Values** print as compact JSON-like maps. Bodies over 1,000 characters end in `… (+N chars)` (FR-025).
- Each event is **one** `log` call, whose record may span continuation lines.

## Records by tag

| Tag | Direction | Details | Requirement |
|-----|-----------|---------|-------------|
| `analytics` | sent | `event <name> <properties>` or `screen <screenName> <properties>` | FR-021 |
| `crash` | sent | `<ErrorType>: <scrubbed message> \| reason: … \| context: {…} \| route: <pattern> (<micro app>)`, then up to 5 frames. A framework error leaves out the message and the frames. Marked `uncaught` when uncaught. | FR-022 |
| `log` | sent | `<level> <message> <context>`, then `error: <scrubbed error>` | FR-023 |
| `flags` | received | `<key>: <old> -> <new>`, or `<key> fell back to default <value>`, printed once per flag | FR-024 |
| `network` | sent / received | Request: `<METHOD> <path> query: {…} headers: {…} body: …`. Outcome: `<status or exception type> in <ms> ms body: …`. Warning: `interceptor <InterceptorType> failed, call stopped` ([api-client.md](api-client.md#api-interceptors)). | FR-025, FR-090 |
| `inter-module` | sent / received | Request: `data\|widget <url> params: {…}`. Answer: `<status> <errorCode?> in <ms> ms data: {…}` or `widget returned`, plus `trace: <name>` when traced | FR-026, FR-036 |
| `navigation` | sent | `<push\|go\|replace\|popUntil> <path> body: {…} -> <outcome>`, where the outcome is `ok`, `completed {…}`, `cancelled`, or `not found`. A push or a replace logs when its screen closes. `pop result: {…} -> closed` or `pop -> nothing to close`. | FR-027 |
| `session` | received | `signed in as <userId>`, `switched to <userId>`, or `signed out`. The new crash user identifier is the same id. Core can't tell an expiry from a sign-out: both arrive as a signed-out state. Warnings: `no first state after 5 s, starting signed out`, `stream error <ErrorType>, keeping <state>`, and `stream ended, keeping <state>` ([session.md](session.md#rules)). | FR-027, FR-022, FR-054 |
| `storage` | sent / received | `<general\|secure> <read\|write\|delete\|containsKey> <key> -> <outcome>`, where the outcome is `ok`, the value read, `null`, `true` or `false`, or the exception type. Writes and deletes are sent; reads and checks are received. A general value may print. A secure value never does: it prints `***`. | FR-027 |
| `permissions` | received | `<status\|request\|serviceStatus> <Permission(options)> -> <result>` | FR-027 |
| `startup` | none | The startup summary ([bootstrap.md](bootstrap.md#startup-summary-fr-015)) | FR-015 |

Examples:

```text
[analytics] transfers sent event transfer_started {amount_bucket: low}
[network #12] accounts sent GET /accounts query: {page: 2} headers: {Accept-Language: es, X-Device-Token: ***}
[network #12] accounts received 200 in 182 ms body: {items: [...]} … (+2412 chars)
[network #13] accounts sent POST /accounts/v1/cards/pin headers: {X-Device-Token: ***} body: {cardId: 7, pin: ***}
[inter-module #14] transfers sent data /accounts/v1/balances params: {accountId: 42} (stub)
[inter-module #14] transfers received 200 in 3 ms data: {balance: 120.5} trace: transfers.balance (stub)
[crash] accounts sent FlutterError | route: /accounts/details/:accountId (accounts) (uncaught)
[crash] transfers WARNING setUserIdentifier ignored: only Core sets the user identifier
[log] host WARNING FirebaseAnalyticsImpl.logEvent failed with StateError; later failures are not printed
[session] host received signed in as user-8f3a
[session] host WARNING no first state after 5 s, starting signed out
[permissions] transfers received request CameraDevicePermission() -> permanentlyDenied (stand-in)
```

## Masking (FR-025, FR-029, FR-058)

Applied to every record, in every host and environment:

- **Headers**: `Authorization`, `Proxy-Authorization`, `Cookie`, `Set-Cookie`, every API header, and every header an API interceptor sets print their name with the value `***`.
- **Body fields**: by case-insensitive name, from `password`, `passcode`, `pin`, `otp`, `secret`, `client_secret`, `token`, `access_token`, `refresh_token`, `id_token`, `code_verifier`, and `assertion`, a fixed list. Masking reaches into nested maps, lists, and form-encoded bodies.
- **JWT-shaped strings**: three base64url segments become `***` wherever they appear.
- **Quoted input**: removed from error messages first ([R8](../research.md#r8-credential-masking-and-quoted-input-removal)).

## Exactly once (FR-085, SC-004)

| Event | The only record | Printing that Core keeps off |
|-------|-----------------|------------------------------|
| Backend call | Core's `network` pair | dio's `LogInterceptor` (never added) |
| Navigation | Core's `navigation` record | go_router's `debugLogDiagnostics` (false) |
| Handled error with Core's default crash reporter | Its `crash` record | Nothing else in Core |
| Handled error with a host's crash reporting implementation | No Core record | The implementation's own printing is the host's to turn off ([R27](../research.md#r27-guidance-for-the-app-shells-firebase-implementations)) |
| Uncaught asynchronous error | Core's `crash` record | The runtime's "Unhandled Exception" (`PlatformDispatcher.onError` returns true) |
| Framework error | The framework's own report, plus Core's short `crash` record | Nothing. The framework's report is the one kept output, except in a production release build (FR-029) |
| Traced inter-module call | Part of the call's `inter-module` record | No separate trace record |
| Stub or stand-in | The same record as the real thing, marked | No separate stand-in record |

A test that reads Core's console sink and the guarded zone's `print` hook together fails when any other line appears for these events (SC-004). In a production release build, the zone's `print` hook also drops every line that any code inside the zone prints, Core's included (FR-029).
