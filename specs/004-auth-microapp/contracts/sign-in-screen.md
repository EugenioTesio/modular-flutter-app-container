# Contract: The Sign-In Screen

This contract covers FR-013–FR-022, FR-059, and SC-002 and SC-010. It fixes what the screen shows and how it behaves, so the widget tests and the accessibility checks have one reference. The decisions behind it are in [research R12](../research.md#r12-the-sign-in-screen) and [R13](../research.md#r13-texts-without-intl).

## Structure

```text
DsPageScaffold(title: signIn.title)
└── body: SingleChildScrollView
    └── AutofillGroup
        ├── DsInlineMessage(tone: error)        # only when the last attempt didn't succeed
        ├── DsTextField(username)
        ├── DsTextField(password)
        └── DsButton(tertiary, show/hide password)
└── primaryAction: DsButton(primary, signIn.action, isLoading: isSubmitting)
```

Every component comes from the Design System that Foundations re-exports, so the screen follows the nearest brand (FR-013).

| Control | Settings | Requirement |
|---------|----------|-------------|
| Username field | `label: signIn.username.label`, `autofillHints: [AutofillHints.username]`, `textInputAction: next`, `keyboardType: text`, `autocorrect: false`, `enableSuggestions: false`, `textCapitalization: none` | FR-014, FR-018 |
| Password field | `label: signIn.password.label`, `obscureText: !isPasswordVisible`, `autofillHints: [AutofillHints.password]`, `textInputAction: done`, `onSubmitted: submit`, `autocorrect: false`, `enableSuggestions: false` | FR-017, FR-018 |
| Show or hide control | tertiary `DsButton`, label `signIn.password.show` or `signIn.password.hide`, with an eye or crossed-eye icon | FR-017 |
| Sign-in action | primary `DsButton`, `isLoading: isSubmitting`, `onPressed: isSubmitting ? null : submit` | FR-015 |
| Message | `DsInlineMessage` with the error tone, and the outcome's title and message | FR-016 |

Each field shows its own message through `errorText`, `signIn.username.required` or `signIn.password.required`.

## Behavior

| # | When | Then | Requirement |
|---|------|------|-------------|
| S1 | submit with the trimmed username or the password empty | nothing is sent; each empty field shows its message | FR-014, US2 scenario 2 |
| S2 | submit with both filled | the message clears, progress shows, the action is disabled, `AuthCredentials(username: trimmed, password)` goes to the sign-in use case | FR-014, FR-015, US2 scenarios 1, 7 |
| S3 | a second tap while submitting | nothing is sent | FR-015, US2 scenario 6 |
| S4 | success | progress stops; the screen doesn't navigate; Core's guard leaves the route when `Authenticated` arrives | FR-022, US2 scenario 1 |
| S5 | `invalidCredentials` | message `signIn.error.invalidCredentials`; username kept; password cleared | FR-016, US2 scenario 3 |
| S6 | `accountLocked` | message `signIn.error.accountLocked`, which tells the user to contact support; username kept; password cleared | FR-016, US2 scenario 12 |
| S7 | `unreachable` | message `signIn.error.unreachable`; both fields kept | FR-016, US2 scenario 4 |
| S8 | `backendError`, or any other answer | message `signIn.error.general`; both fields kept | FR-016, US2 scenario 5 |
| S9 | a field changes | that field's message clears | FR-014 |
| S10 | the show or hide control is tapped | the password shows or hides, and the control's label says what it will do next | FR-017, US2 scenario 8 |
| S11 | the screen is disposed | the password controller is cleared, then disposed; the form state closes with its group | FR-059, FR-021 |
| S12 | the app goes to the background during a sign-in | the sign-in finishes; the foreground check runs on return | spec Edge Cases |

## Accessibility (FR-019, SC-010)

- Every field and button has its label as its semantics label. The progress state is announced by the button.
- A new message is announced through its live region only: `DsInlineMessage` is one, and Flutter has TalkBack and VoiceOver read it when it appears or its text changes. The screen sends no `SemanticsService` announcement, because TalkBack then read the message twice, and Android 16 deprecates announcements in favour of live regions (US2 scenario 9).
- The controller removes the message while a sign-in runs, so each failed attempt's message is a new live region, and a repeated message is read again.
- The widget tests run `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline`, and `textContrastGuideline` on the idle, error, and submitting states.
- At `TextScaler.linear(2.0)` on a 320 × 568 logical-pixel surface, nothing overflows, and every control can be reached by scrolling (US2 scenario 10).
- Password managers fill both fields through the `AutofillGroup` and the hints (US2 scenario 11). The device check is manual ([quickstart V8](../quickstart.md#v8-device-checks-manual)).

## Texts

`AuthLocalizations` loads English from `lib/src/l10n/auth_localizations_en.dart`. These are its keys and texts (FR-020).

| Key | English |
|-----|---------|
| `signIn.title` | Sign in |
| `signIn.username.label` | Username |
| `signIn.username.required` | Enter your username. |
| `signIn.password.label` | Password |
| `signIn.password.required` | Enter your password. |
| `signIn.password.show` | Show password |
| `signIn.password.hide` | Hide password |
| `signIn.action` | Sign in |
| `signIn.progress` | Signing in… |
| `signIn.error.title` | Couldn't sign in |
| `signIn.error.invalidCredentials` | The username or password is incorrect. |
| `signIn.error.accountLocked` | This account is locked. Contact support to unlock it. |
| `signIn.error.unreachable` | Can't reach the server. Check your connection and try again. |
| `signIn.error.general` | Something went wrong. Try again. |

No text includes the username, the password, or a token.
