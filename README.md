# GHOSTHUB

> A cross-platform Flutter disposable-mail client for creating temporary inboxes, receiving messages, and reading full email content through the mail.tm API.

[![Flutter](https://img.shields.io/badge/Flutter-%3E%3D3.29.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev/) [![Dart](https://img.shields.io/badge/Dart-%3E%3D3.9.0-0175C2?logo=dart&logoColor=white)](https://dart.dev/) [![License](https://img.shields.io/badge/license-not%20specified-lightgrey)](#license)

[Repository](https://github.com/vincenzo-afk/GHOSTHUB) · [Report a bug](https://github.com/vincenzo-afk/GHOSTHUB/issues/new?template=bug_report.md) · [Request a feature](https://github.com/vincenzo-afk/GHOSTHUB/issues/new?template=feature_request.md)

## <a name="table-of-contents"></a>Table of Contents

- [About the Project](#about-the-project)
- [Tech Stack](#tech-stack)
- [Getting Started](#getting-started)
- [Usage](#usage)
- [API Reference](#api-reference)
- [Project Structure](#project-structure)
- [Features and Roadmap](#features-and-roadmap)
- [Testing](#testing)
- [Deployment](#deployment)
- [Contributing](#contributing)
- [Security](#security)
- [License](#license)
- [Acknowledgments](#acknowledgments)

---

## <a name="about-the-project"></a>About the Project

GHOSTHUB is a Flutter application that creates disposable email accounts through [mail.tm](https://docs.mail.tm/). It is designed for sign-up flows, development testing, and situations where a temporary inbox is preferable to a personal address. The app keeps the account credentials and access token in platform secure storage, restores the saved mailbox on startup, and loads messages through the authenticated mail.tm REST API.

The inbox is designed for reliable everyday use. It supports manual pull-to-refresh, configurable polling, cached previews, full-message retrieval when an email is opened, HTML and plain-text rendering, unread state, deletion, clipboard actions, and clear loading and error states. The client also applies bounded exponential backoff for transient API failures and rate limits.

### Architecture overview

```mermaid
flowchart TD
    UI[Flutter screens and widgets] --> Providers[Riverpod state providers]
    Providers --> Storage[Flutter secure storage]
    Providers --> Client[ApiClient]
    Client --> MailTM[mail.tm REST API]
    MailTM --> Client
    Client --> Providers
    Providers --> UI
```

### Key capabilities

| Capability | Description |
|---|---|
| Temporary account creation | Fetches an active mail.tm domain, generates credentials, creates an account, and authenticates it. |
| Inbox loading | Retrieves authenticated messages, sorts them newest first, and preserves usable cached messages during transient failures. |
| Full email display | Fetches `GET /messages/{id}` when a message is opened instead of relying only on the list cache. |
| HTML and text views | Renders HTML email content with `flutter_html` and provides a plain-text fallback. |
| Inbox refresh | Supports the app-bar action and pull-to-refresh; concurrent refresh callers share one awaited request. |
| Polling | Checks for new messages at a configurable interval from 5 to 300 seconds. |
| Secure persistence | Stores account credentials, account identifier, token, and preferences through `flutter_secure_storage`. |
| Message management | Marks messages as seen, deletes messages, shows headers, and copies email content to the clipboard. |

## <a name="tech-stack"></a>Tech Stack

The resolved versions below are taken from `pubspec.lock`; the SDK constraints are declared in the lockfile and `pubspec.yaml`.

| Area | Technology | Version or constraint |
|---|---|---|
| Application | Flutter | `>=3.29.0` in the resolved lockfile |
| Language | Dart | `>=3.9.0 <4.0.0` in the resolved lockfile |
| UI | Flutter Material 3 | Flutter SDK |
| State management | `flutter_riverpod` | `2.6.1` resolved |
| HTTP | `http` | `1.5.0` resolved |
| Secure storage | `flutter_secure_storage` | `9.2.4` resolved |
| HTML rendering | `flutter_html` | `3.0.0` resolved |
| Refresh control | `pull_to_refresh` | `2.0.0` resolved |
| Date formatting | `intl` | `0.18.1` resolved |
| Clipboard | `clipboard` | `0.1.3` resolved |
| Test mocking | `mockito` | `5.5.1` resolved |
| Code generation | `build_runner` | `2.8.0` resolved |
| External service | mail.tm REST API | `https://api.mail.tm` |

The repository contains Flutter platform projects for Android, iOS, Linux, macOS, Web, and Windows. The codebase does not include a Dockerfile, a CI workflow in the original project, or a production deployment manifest.

## <a name="getting-started"></a>Getting Started

### Prerequisites

Install the Flutter SDK and ensure the Dart SDK supplied by Flutter satisfies the repository constraint. A device or emulator is required for mobile and desktop runs; a browser can be used for the web target. Android release configuration currently uses the debug signing configuration, so a production Android release requires a separate signing setup.

### Installation

```bash
git clone https://github.com/vincenzo-afk/GHOSTHUB.git
cd GHOSTHUB
flutter pub get
```

Generated Mockito files are already committed under `test/`. If a test annotated with `@GenerateMocks` changes, regenerate them with:

```bash
dart run build_runner build --delete-conflicting-outputs
```

### Run locally

```bash
flutter run
```

To select a specific target, first list available devices and then pass its identifier:

```bash
flutter devices
flutter run -d <device-id>
```

### Configuration

GHOSTHUB does not require an API key. The mail.tm base URL and application defaults are defined in `lib/config/app_config.dart`.

| Setting | Current value | Location |
|---|---:|---|
| API base URL | `https://api.mail.tm` | `AppConfig.baseUrl` |
| Default polling interval | 15 seconds | `AppConfig.defaultPollingInterval` |
| Polling interval range | 5–300 seconds | `SettingsNotifier.setPollingInterval` |
| Request timeout | 30 seconds | `AppConfig.timeoutDuration` |
| Maximum transient retries | 3 | `AppConfig.maxRetryAttempts` |
| Initial retry delay | 2 seconds | `AppConfig.initialBackoff` |
| Backoff multiplier | `2.0` | `AppConfig.backoffMultiplier` |
| Maximum retry delay | 5 minutes | `AppConfig.maxBackoff` |

The application stores the following values locally through secure storage: the JWT access token, account identifier, email address, account password, polling-enabled preference, and polling interval. No `.env` file or runtime secret is required by the current implementation.

## <a name="usage"></a>Usage

### Create and use an inbox

Launch GHOSTHUB and choose **Generate Email**. The app obtains an active public domain, generates a random address and password, creates the mail.tm account, authenticates it, and stores the account session securely. Use the displayed address for a temporary sign-up or test flow.

Open **Mailbox** to load incoming messages. The mailbox can be refreshed with the app-bar button or a pull-down gesture. Automatic polling can be enabled or disabled in **Settings**, with an interval between 5 seconds and 5 minutes.

### Read a complete email

Tap a message in the mailbox. GHOSTHUB first keeps any cached preview available, then requests the message detail resource so the full plain-text and HTML bodies can be displayed. Use the format control to switch between HTML and plain text, and the overflow menu to copy content, show headers, or delete the message.

### Recover a saved mailbox

On startup, GHOSTHUB loads the saved account data and validates the mailbox. If the stored JWT is no longer accepted, the app re-authenticates with the securely stored address and password before clearing the account state. If the account itself is unavailable, the app asks the user to generate a new email.

## <a name="api-reference"></a>API Reference

GHOSTHUB calls the public mail.tm API documented at [docs.mail.tm](https://docs.mail.tm/). The API requires no API key; authenticated account and message operations use a bearer token.[1]

| Method | Path | Purpose | Authentication |
|---|---|---|---|
| `GET` | `/domains` | Lists available email domains. | No |
| `POST` | `/accounts` | Creates a temporary account from an address and password. | No |
| `POST` | `/token` | Authenticates an account and returns a JWT token. | No |
| `GET` | `/accounts/{id}` | Retrieves account details. | Bearer token |
| `DELETE` | `/accounts/{id}` | Deletes the temporary account. | Bearer token |
| `GET` | `/messages` | Lists messages for the authenticated account. | Bearer token |
| `GET` | `/messages/{id}` | Retrieves full message details. | Bearer token |
| `PATCH` | `/messages/{id}` | Marks a message as seen. | Bearer token |
| `DELETE` | `/messages/{id}` | Deletes a message. | Bearer token |

The client accepts the API's Hydra collection form (`hydra:member`) as well as direct list responses for domains and messages. Transient HTTP 429 and 5xx responses are retried up to the configured limit with exponential backoff. Authentication failures clear the in-memory token and surface a recovery message.

## <a name="project-structure"></a>Project Structure

<details>
<summary>Expand the source tree</summary>

```text
lib/
├── main.dart                         # Application entry point and theme
├── config/
│   └── app_config.dart                # API and behavior defaults
├── models/
│   ├── account.dart                   # Temporary account model
│   ├── domain.dart                    # Available mail.tm domain model
│   └── message.dart                   # Message, address, and attachment models
├── providers/
│   ├── account_provider.dart          # Account lifecycle and session restore
│   ├── messages_provider.dart         # Inbox state, refresh, polling, and actions
│   └── settings_provider.dart         # Polling preferences and persistence
├── screens/
│   ├── home_screen.dart               # Account creation and account overview
│   ├── mailbox_screen.dart            # Message list and refresh controls
│   ├── message_detail_screen.dart     # Full message and HTML/text display
│   └── settings_screen.dart           # Polling and application settings
├── services/
│   ├── api_client.dart                # mail.tm HTTP client and retry policy
│   └── storage_service.dart           # Secure local persistence wrapper
└── widgets/
    ├── empty_state_widget.dart        # Empty inbox state
    ├── error_widget.dart              # Error state presentation
    └── message_list_item.dart         # Message list row

test/
├── providers/                         # Riverpod provider tests
├── services/                          # API client tests
├── widgets/                           # Inbox widget tests
└── widget_test.dart                   # Application smoke test
```

</details>

The project also includes the standard Flutter platform directories and an application icon under `assets/icon/`.

## <a name="features-and-roadmap"></a>Features and Roadmap

### Implemented

- Temporary mail.tm account creation and deletion.
- Secure session persistence and startup restoration.
- Authenticated inbox loading with newest-first ordering.
- Awaitable manual refresh and periodic polling.
- Full-message retrieval when opening an email.
- HTML rendering with plain-text fallback.
- Seen state, unread count, message deletion, clipboard actions, and header inspection.
- Error, loading, and empty inbox states.
- Unit, provider, widget, and API client test coverage in the `test/` directory.

### Known limitations

Attachment rows are displayed with metadata, but the current message detail screen does not download attachments. Android release signing still uses the debug signing configuration in `android/app/build.gradle.kts`. No release automation or changelog file is present in the repository.

## <a name="testing"></a>Testing

Run the analyzer and test suite from the project root:

```bash
flutter analyze
flutter test
```

Useful focused commands are:

```bash
flutter test test/services/api_client_test.dart
flutter test test/providers/messages_provider_test.dart
flutter test test/widgets/
flutter test --coverage
```

The repository uses Flutter's test framework and Mockito-generated mocks. The checked-in tests cover API parsing and requests, provider state transitions, message actions, mailbox widgets, and the application startup smoke test. The CI workflow runs `flutter analyze` and `flutter test` on every push and pull request.

## <a name="deployment"></a>Deployment

GHOSTHUB is a client application rather than a server, so deployment is performed by building the desired Flutter target.

```bash
# Android APK
flutter build apk --release

# Android App Bundle
flutter build appbundle --release

# iOS archive/build; requires macOS and the project signing setup
flutter build ios --release

# Web build
flutter build web --release
```

Before distributing an Android release, replace the debug signing configuration in `android/app/build.gradle.kts` with a production keystore configuration. Before distributing iOS or macOS builds, configure the appropriate Apple signing identities and entitlements.

## <a name="contributing"></a>Contributing

Contributions should be focused, tested, and consistent with the existing Flutter and Dart structure. Create a feature branch, install dependencies, make the smallest coherent change, run `flutter analyze` and `flutter test`, and open a pull request that explains the behavior change and verification performed.

```bash
git checkout -b feature/short-description
flutter pub get
flutter analyze
flutter test
git diff --check
```

Use clear imperative commit messages and include screenshots or reproduction steps when a change affects the user interface. Please do not commit API tokens, generated build artifacts, local credentials, or secure-storage contents.

## <a name="security"></a>Security

GHOSTHUB communicates with mail.tm over HTTPS and does not require an API key. Temporary account credentials and JWT tokens are stored through `flutter_secure_storage`; they should still be treated as sensitive because they grant access to the temporary inbox. Do not use a disposable mailbox for sensitive personal, financial, or recovery communication.

Do not disclose a vulnerability in a public issue. Use GitHub's private vulnerability reporting for the repository when available, or contact the repository owner through the [vincenzo-afk GitHub profile](https://github.com/vincenzo-afk). Include affected platform, reproduction steps, and the smallest possible proof of impact. Do not include active credentials in a report.

## <a name="license"></a>License

No `LICENSE` file is currently present in the repository, so no open-source license is asserted by this project. Obtain the owner's intended license before redistributing or incorporating the code into another project.

## <a name="acknowledgments"></a>Acknowledgments

GHOSTHUB is built with the [Flutter](https://flutter.dev/) framework, [Riverpod](https://riverpod.dev/) for state management, and the [mail.tm](https://mail.tm/) temporary email API. The repository's initial commit is attributed to `vincenzo-afk`.

## References

[1]: https://docs.mail.tm/ "mail.tm Temp Mail API documentation"
[2]: https://api.mail.tm/docs.jsonld "mail.tm OpenAPI description"
[3]: https://docs.flutter.dev/ "Flutter documentation"
[4]: https://riverpod.dev/ "Riverpod documentation"

[Back to top](#ghosthub)
