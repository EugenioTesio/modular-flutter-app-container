# Modular Flutter App Container

This repository holds the modular Flutter app: Foundations, Core, the App Shell, and the micro apps, each in its own repository as a git submodule. Specs live in `specs/` and follow the spec-kit workflow (`.specify/`, `.claude/skills/speckit-*`).

## Conventions (required in every module)

### Public API documentation

Every public declaration a micro app can use has a proper dartdoc comment, written in the same change as the code. That covers everything exported from `package:foundations/foundations.dart`, and later the public surfaces of Core and each micro app. The style follows the user's reference classes (`WebviewNavigationHandler` and `PageReadyHandler` in their `flutter-safe-webview` package) on top of Effective Dart.

**Classes, contracts, enums, typedefs, and extensions** use this shape, in this order. Skip a paragraph only when it has nothing to say.

The role noun is, for example, "Contract that…", "Value that…", "Exception returned when…", or "Function that…".

```dart
/// <Role noun> that <does what>.
///
/// Use this when/to <situation in which a micro app reaches for it>.
///
/// This is **not** <the thing it is easily confused with>.
///
/// Built-in: <who implements or wires it, for example Core or the host, and what happens automatically>.
///
/// <Rules, behaviors, and edge cases, as prose or a bullet list.>
///
/// Usage from a micro app:
/// ```dart
/// <a short, realistic example>
/// ```
```

- The label line ("Usage from a micro app:", "Usage from a provider:", "Examples:") sits directly above the code block, with no blank line between them. Always tag the fence with a language (`dart`, `json`, `text`).

**Constructors** start "Creates a/an <thing>." and list every parameter:

```dart
/// Creates a route-not-found exception.
///
/// Parameters:
/// * [path] - The location that was requested.
/// * [body] - Optional extra values; defaults to empty.
```

**Methods** start with a third-person verb, list their parameters the same way under `Parameters:`, then say what they return and how they fail (`Err`, throw, or `null`).

**Fields and getters** use a noun phrase ("Address that was registered twice…"). Nullable ones start with "Optional…", and booleans start with "Whether…". Enum values use a short noun phrase.

**Always:**
- Use `///`, never `@param`/`@return`/`@throws` tags.
- Link identifiers with `[Name]`, using `/// @docImport '…';` above `library;` for symbols the file doesn't import. Use backticks only for literals, keywords, code, and names that don't exist yet.
- State defaults, nullability, exceptions, and privacy rules (no credentials or personal data in logs, analytics, or crash reports).
- Never put spec IDs (`FR-…`, `SC-…`) in public docs.
- `public_member_api_docs` and `comment_references` enforce presence and links; `flutter analyze` and `dart doc --dry-run` must report 0 issues.

### Where implementations live

Foundations holds contracts and never implements them. Every implementation lives in Core.

- **Core** implements every contract it gives micro apps: the 12 capabilities, `InterModuleCommunication`, `InjectorAbstraction` (as `InjectorImpl`), and the handlers `ApiCallRequestHandler` and `ApiCallErrorHandler` it passes to API call interceptors.
- **Micro apps** implement only the contracts they offer: `MicroApp`, `DataEndpointProvider`, `WidgetEndpointProvider`, and `ApiCallInterceptor`, for an interceptor a micro app gives hosts to list in `CoreConfiguration.apiInterceptors`, as the auth micro app does with `apiCallInterceptor`. The implementation stays internal; hosts list the instance as it is, with no adapter.
- **`core_kit`**, a package of Core's repository in `core/packages/core_kit/`, adapts the auth micro app to Core's host hooks. `.withAuth()` adds the auth micro app, its session stream and sign-in path, a lifecycle watcher (the top-level widget that runs the auth micro app's expiry check on every return to the foreground), and its API call interceptor, last among the API interceptors. Hosts that need sign-in depend on `core_kit` instead of Core.
- **The App Shell** passes its own vendor-backed implementations, such as `Analytics` over Firebase, through `CoreConfiguration`.
- **Tests and examples** may hold fakes in `test/` and `example/`.

`foundations/lib/` may hold only:
- contracts, and their typedefs;
- value types, and the sealed variants of a contract's vocabulary (`Ok`/`Err`, `BoolFeatureFlag`, `MicroAppRoute`);
- `…Exception` types;
- `ModularAppContainer`, which runs the contracts;
- the `Injector` access point, which holds the injector a host initializes and implements nothing.

`foundations/test/architecture/no_implementations_test.dart` fails when a concrete class in `foundations/lib/` implements, extends, or mixes in a contract.

```dart
// foundations/lib: the contract.
abstract class InjectorAbstraction {
  T? get<T extends Object>({String? instanceName /* … */});
  // …
}

// foundations/lib: the access point. It holds what the host initialized and implements nothing.
abstract final class Injector {
  static InjectorAbstraction get I => …;
  static InjectorInstance init(InjectorAbstraction injector) => …;
}

// core/lib: the implementation.
final class InjectorImpl implements InjectorAbstraction { … }

// core/lib, at startup: Core puts its implementation behind Injector.I.
final instance = Injector.init(InjectorImpl(/* … */));
// … at teardown:
instance.dispose();

// A micro app, which depends on Foundations only:
final logger = Injector.I.get<AppLogger>(instanceName: AccountsMicroApp.microAppId)!;
```

```dart
// Not allowed in foundations/lib: a concrete class that implements a contract.
final class InMemoryKeyValueStore implements KeyValueStore { … } // belongs in core/lib/
```

### Naming

- Error types are named `…Exception`, `implements Exception`, and live in `lib/src/exceptions/`, one file each. A sealed base keeps its variants in its own file. Contracts return them in an `Err` rather than throwing, except wiring mistakes such as `DuplicateEndpointException`.
- Use "type", not "kind", for classifications: `EndpointType`, `ApiExceptionType`.
- Scope names to their feature: `AppInfoEnvironment`, `BoolFeatureFlag`, `DevicePermissionStatus`. Avoid generic names.
- Don't write loose top-level helpers. Group them as static methods of a class, and don't invent a helper the SDK already provides (use `mapEquals`/`setEquals`).
- Use explicit field names, such as `queryParams`, not `query`.
- In a clean-architecture data layer, a data source that talks to a backend is a `…RemoteDataSource` (`AuthRemoteDataSource`), and every model ends in `Model` and lives in `lib/src/data/models/` (`AuthTokenModel`). Domain entities keep plain names (`AuthSession`).

### Clean architecture in micro apps

Entities are the bridge between the models that data sources return and the presentation layer:

- **Models** come from data sources. Each one ends in `Model`, lives in `lib/src/data/models/`, and has `factory X.fromJson(Map<String, Object?>)` and `Map<String, Object?> toJson()`. `fromJson` throws a `FormatException` that names the field, never its value. Models are plain classes with final fields: no `Equatable`, and no conversion to or from entities.
- **Mappers** live in `lib/src/domain/mappers/`: one `abstract final class …Mapper` per model, with static `toEntity(model)` and `fromEntity(entity)`. They are the only domain files allowed to import `lib/src/data/models/`, so neither a model nor an entity knows the other.
- **The repository** calls the mappers. No model reaches the presentation layer.
- **Entities** extend `Equatable`, list every field in `props`, and have `copyWith`, so they're immutable and compare by value. Only entities extend `Equatable`: events and exceptions that need value equality write `==` and `hashCode`. `Equatable` comes from Foundations, which re-exports it: never add `equatable` to a micro app's `pubspec.yaml`.
- `Equatable.toString` prints every prop in debug builds, so an entity that holds a token, a password, or personal data overrides `toString` to show only what's present. Models that hold them do the same.

```dart
// lib/src/data/models/accounts_balance_model.dart
final class AccountsBalanceModel {
  const AccountsBalanceModel({required this.accountId, required this.amountCents});

  factory AccountsBalanceModel.fromJson(Map<String, Object?> json) => AccountsBalanceModel(
    accountId: switch (json['account_id']) {
      final String value when value.isNotEmpty => value,
      _ => throw const FormatException('AccountsBalanceModel: account_id is missing or empty'),
    },
    amountCents: switch (json['amount_cents']) {
      final int value => value,
      _ => throw const FormatException('AccountsBalanceModel: amount_cents is not an integer'),
    },
  );

  final String accountId;
  final int amountCents;

  Map<String, Object?> toJson() => {'account_id': accountId, 'amount_cents': amountCents};
}

// lib/src/domain/entities/accounts_balance.dart
final class AccountsBalance extends Equatable {
  const AccountsBalance({required this.accountId, required this.amountCents});

  final String accountId;
  final int amountCents;

  AccountsBalance copyWith({String? accountId, int? amountCents}) => AccountsBalance(
    accountId: accountId ?? this.accountId,
    amountCents: amountCents ?? this.amountCents,
  );

  @override
  List<Object?> get props => [accountId, amountCents];
}

// lib/src/domain/mappers/accounts_balance_mapper.dart
abstract final class AccountsBalanceMapper {
  static AccountsBalance toEntity(AccountsBalanceModel model) =>
      AccountsBalance(accountId: model.accountId, amountCents: model.amountCents);

  static AccountsBalanceModel fromEntity(AccountsBalance entity) =>
      AccountsBalanceModel(accountId: entity.accountId, amountCents: entity.amountCents);
}
```

### Tests

- Describe every test in Gherkin notation: a `// Feature:` header, `group('Given …')`, `test('When …, Then …')`, and `// Given` / `// When` / `// Then` sections in the body.

## Claude Code hooks and agents from submodules

Claude Code loads hooks and agents only from the `.claude/` folder of the folder a session starts in. Two hooks in `.claude/settings.json` make a session started here use the submodules' own hooks and agents:

- **Hooks** (`.claude/hooks/submodule-hooks.sh`, `PostToolUse` on Edit, Write, and MultiEdit): when a file in a submodule changes, it runs that submodule's `PostToolUse` command hooks from `<submodule>/.claude/settings.json`, with the same input, from the submodule's folder. It passes their reminders on with a note that their paths are relative to `<submodule>/`. A hook that exits 2 still blocks. Hooks with an `if` condition, and prompt, agent, http, and mcp_tool hooks, are skipped. Only `settings.json` is read, not `settings.local.json`.
- **Agents** (`.claude/hooks/link-submodule-agents.sh`, `SessionStart`): it links each `<submodule>/.claude/agents/*.md` into `.claude/agents/` with a relative symlink, and removes the link when the agent is removed. The links are committed. Agents load before this hook runs, so an agent a submodule just added becomes available from the next session. The script never replaces a container agent, and when two submodules use the same agent name, the first one listed in `.gitmodules` wins.
- When a forwarded reminder names an agent, tell the agent in its prompt to work in `<submodule>/`.
- Edits made through Bash don't trigger hooks, so edit submodule files with Edit or Write.
- Both scripts need `jq` and `perl`, which macOS includes.
- Submodule hooks run without Claude Code's own review of a new project's settings, so read a submodule's `.claude/settings.json` changes when you bump it.
