# Contract: Public Surface and Dependencies

This contract covers FR-001–FR-009, FR-051–FR-053, FR-062, FR-065, FR-066, and SC-006, SC-011, and SC-013. It lists what each package exports and what it may depend on. Everything not listed is internal, under `lib/src/`.

## `auth_microapp`

### Exports (`lib/auth_microapp.dart`)

| Type | Declaration | Role | Contract |
|------|---------------------|------|----------|
| `AuthMicroApp` | `final class implements MicroApp` | The micro app, and the four pieces a host passes to Core, among them `apiCallInterceptor`, typed as Foundations' `ApiCallInterceptor` and implemented internally by `AuthApiCallInterceptor` | [auth-micro-app.md](auth-micro-app.md) |
| `AuthRemoteDataSource` | `abstract interface class` | How the auth micro app signs in, renews, and revokes | [remote-data-source.md](remote-data-source.md) |
| `AuthTokenModel` | `final class`, with `fromJson` and `toJson` | A successful sign-in or renewal, as an OAuth 2.0 token response | [remote-data-source.md](remote-data-source.md#authtokenmodel) |
| `AuthUserModel` | `final class`, with `fromJson` and `toJson` | The user inside a token model | [remote-data-source.md](remote-data-source.md#authusermodel) |
| `AuthDemoRemoteDataSource` | `final class implements AuthRemoteDataSource` | The demo data source, refused in production | [remote-data-source.md](remote-data-source.md#the-demo-data-source) |
| `AuthException`, `AuthExceptionType` | `final class implements Exception`, with value equality, `enum` | Every outcome other than success | [remote-data-source.md](remote-data-source.md#authexception) |
| `AuthDemoDataSourceInProductionException` | `final class implements Exception` | Thrown by `initialize` in production with the demo | [auth-micro-app.md](auth-micro-app.md#initialize-and-dispose) |

The library doesn't re-export Foundations: a host gets Foundations from Core or `core_kit`, and the auth micro app's own files import `package:foundations/foundations.dart`.

### Dependencies (`pubspec.yaml`)

| Section | Package | Constraint | Why |
|---------|---------|------------|-----|
| runtime | `flutter` | SDK | widgets |
| runtime | `foundations` | git, tag `v0.7.0` | contracts, among them `ApiCallInterceptor`, Design System, `switchable_state`, `equatable` |
| dev | `flutter_test` | SDK | tests |
| dev | `flutter_lints` | ^6.0.0 | lints |
| dev | `fake_async` | ^1.3.3 | delays and timers in tests |
| dev | `yaml` | ^3.1.4 | the dependency check reads `pubspec.yaml` |
| dev | `core` | git, tag `v0.4.0` | the host the tests start; no file under `lib/` imports it |
| dev | `switchable_state_riverpod` | ^0.2.0 | the adapter the screen tests run on |

`test/architecture/dependency_rules_test.dart` fails when `dependencies` holds anything but `flutter` and `foundations` (Core under `dev_dependencies` is allowed), or when a file under `lib/` imports `package:core`, `package:core_kit`, or another micro app (FR-005, SC-006). `test/architecture/layer_rules_test.dart` checks the layers of [research R3](../research.md#r3-clean-architecture-layout-and-the-test-that-enforces-it).

### Layout

```text
auth-microapp/                          # repository modular-flutter-app-auth-microapp
├── pubspec.yaml                        # name: auth_microapp, version 0.1.0, publish_to: none
├── analysis_options.yaml               # Core's rules
├── README.md  CHANGELOG.md  CLAUDE.md  .gitignore
├── .github/pull_request_template.md
├── lib/
│   ├── auth_microapp.dart              # the exports above
│   └── src/
│       ├── auth_micro_app.dart         # composition root
│       ├── domain/
│       │   ├── entities/               # auth_credentials, auth_tokens, auth_session (Equatable, copyWith), auth_session_end_reason
│       │   ├── events/                 # auth_session_event
│       │   ├── mappers/                # auth_user_mapper, auth_stored_session_mapper (the only domain files that import data/models/)
│       │   ├── repositories/           # auth_session_repository (contract)
│       │   ├── auth_session_keeper.dart
│       │   └── use_cases/              # sign_in, restore_session, renew_tokens, check_expiry, sign_out
│       ├── data/
│       │   ├── data_sources/           # auth_remote_data_source (contract), auth_demo_remote_data_source
│       │   ├── models/                 # auth_token_model, auth_user_model, auth_stored_session_model
│       │   │                           #   (every data-layer model ends in `Model`, with fromJson and toJson)
│       │   ├── local/                  # auth_session_local_store
│       │   └── repositories/           # auth_session_repository_impl
│       ├── presentation/
│       │   ├── sign_in/                # auth_sign_in_screen, auth_sign_in_form_state, auth_sign_in_controller
│       │   ├── api/                    # auth_api_call_interceptor (internal; implements ApiCallInterceptor)
│       │   ├── session/                # auth_session_publisher
│       │   ├── inter_module/           # auth_sign_out_endpoint_provider
│       │   └── analytics/              # auth_analytics_events
│       ├── l10n/                       # auth_localizations, auth_localizations_en
│       └── exceptions/                 # auth_exception, auth_demo_data_source_in_production_exception
├── test/                               # mirrors lib/src/, plus architecture/, privacy/, micro_app/, support/ (the real Core as host)
└── example/                            # see example-host.md
```

## `core_kit`

### Exports (`lib/core_kit.dart`)

```dart
export 'package:core/core.dart';                        // Core, and through it Foundations
export 'package:auth_microapp/auth_microapp.dart';      // the auth micro app's public surface
export 'src/core_kit_auth.dart';                        // extension CoreKitAuth on CoreConfiguration
export 'src/exceptions/core_kit_auth_conflict_exception.dart';
```

| Type | Role | Contract |
|------|------|----------|
| `CoreKitAuth` | `extension on CoreConfiguration` with `withAuth()` | [core-kit.md](core-kit.md) |
| `CoreKitAuthConflictException`, `CoreKitAuthConflictType` | Thrown by `.withAuth()` on a conflicting configuration | [core-kit.md](core-kit.md#conflicts) |

`CoreKitAuthLifecycleWatcher` stays internal. `core_kit` has no interceptor of its own: `.withAuth()` lists the auth micro app's as it is.

### Dependencies (`pubspec.yaml`)

| Section | Package | Constraint |
|---------|---------|------------|
| runtime | `flutter` | SDK |
| runtime | `core` | path `../..`: the Core of the same commit, beside `core_kit` in Core's repository |
| runtime | `auth_microapp` | git, tag `v0.1.0` (a git-ignored `pubspec_overrides.yaml` points to `../../../auth-microapp` until the tag exists) |
| dev | `flutter_test`, `flutter_lints` ^6.0.0, `fake_async` ^1.3.3, `yaml` ^3.1.4 | |
| dev | `switchable_state_riverpod` ^0.2.0 | the adapter the tests start Core with |

`test/architecture/dependency_rules_test.dart` fails on any other runtime dependency, or when `core` isn't the path `../..` (FR-052).

A host depends on `core_kit` in place of `core`, never on both ([core-kit.md](core-kit.md#a-hosts-dependency), FR-053).

### Layout

```text
core/packages/core_kit/                 # in Core's repository, modular-flutter-app-core; tags core_kit-vX.Y.Z
├── pubspec.yaml                        # name: core_kit, version 0.1.0, publish_to: none
├── analysis_options.yaml  README.md  CHANGELOG.md  CLAUDE.md
├── lib/
│   ├── core_kit.dart
│   └── src/
│       ├── core_kit_auth.dart          # the extension
│       ├── core_kit_auth_lifecycle_watcher.dart
│       └── exceptions/core_kit_auth_conflict_exception.dart
└── test/
    ├── architecture/                   # dependency rules; the sample host's single import (SC-013)
    ├── lifecycle/                      # the lifecycle watcher
    ├── with_auth/                      # wiring order, conflicts, demo by default
    ├── integration/                    # Core started with .withAuth(): guard, session, token, resume, sign-out,
    │                                   #   production refusal, retry
    └── support/                        # sample_host_startup.dart, sample micro apps, in-memory store
                                        #   (the loopback server is Core's own test/support file, by relative import)
```

## Unchanged

Foundations and Core's package change only to deliver Equatable and the API call interceptor contract (FR-066, SC-011):
- Foundations `v0.6.0` adds `equatable: 3.0.0`, pinned exactly and re-exported unchanged;
- Core `v0.2.0` moves its Foundations pin to `v0.6.0`, and its `lib/` doesn't change;
- Foundations `v0.7.0` adds `ApiCallInterceptor`, `ApiCallRequestHandler`, `ApiCallErrorHandler`, and `ApiCall`;
- Core `v0.3.0` moves its Foundations pin to `v0.7.0`, runs those interceptors with `onError` and one retry, and removes `CoreApiInterceptor` and `CoreApiCall`;
- Core `v0.4.0` registers `CoreConfiguration.stateAdapter` in `Injector.I`, unnamed, as one of its own services, which micro apps read and can't override or unregister. Nothing in its `lib/`, `pubspec.yaml`, or `test/` changes between `v0.4.0` and `core_kit-v0.1.0`;
- Core's repository gains `packages/core_kit/`, `packages/**` in its `analysis_options.yaml` excludes, and a `README.md` section that points hosts to `core_kit`.

The container's `foundations` pointer moves to `v0.7.0`, and its `core` pointer to `core_kit-v0.1.0`.
