# Ghosthub

Temporary email addresses that keep your real one private: a Flutter app and a website with its own inbox.

[Download the Android app](https://github.com/vincenzo-afk/GHOSTHUB/releases/latest/download/GhostHub.apk) · [All releases](https://github.com/vincenzo-afk/GHOSTHUB/releases) · [Report a bug](https://github.com/vincenzo-afk/GHOSTHUB/issues/new?template=bug_report.md)

## Features

- Random addresses, or names you choose, with up to 10 inboxes at once
- Inbox with search, unread filter, pull to refresh, swipe to delete and automatic checking
- Verification codes found in messages and copied with one tap
- Remote images blocked until you allow them, and links shown in full before they open
- Attachment downloads (primary mail service only)
- Black and white design, light and dark
- Updates offered and installed from inside the Android app

## Publish an update

1. Raise `version` in `pubspec.yaml`, for example from `1.1.0+2` to `1.2.0+3`.
2. Add a section for that version to `CHANGELOG.md`. The app shows it with the update.
3. Push to `main`.

The [Release workflow](.github/workflows/release.yml) tests the app, builds and signs the APK, and publishes it as a GitHub release. Installed apps look for a new release at launch and when they return to the foreground (at most every 6 hours), then offer **Update now**. A push that does not change the version releases nothing. On platforms other than Android, the app opens the release page instead.

### Signing key

Android only installs an update that is signed with the same key as the installed app. The workflow reads the key from two repository secrets and fails without them:

| Secret | Content |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The keystore file, base64 encoded, with a key named `ghosthub` |
| `ANDROID_KEYSTORE_PASSWORD` | Password of the keystore and the key |

GitHub does not show secrets again, so keep a backup of the keystore and password. If they are lost, users have to uninstall the app before they can install a newer version. To sign on your own computer, put the keystore in `android/` and describe it in `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Git ignores both files.

## Host the website

`website/` is a static site without a build step. Upload its contents to any host, or connect the repository and set `website` as the root (publish) directory. Headers for Vercel (`vercel.json`) and for Netlify and Cloudflare Pages (`_headers`) are included.

To try it locally:

```bash
python -m http.server 8000 --directory website
```

The download button always points at the latest GitHub release.

## Develop the app

Requires Flutter 3.29 or newer.

```bash
flutter pub get
flutter run
flutter analyze
flutter test
```

After changing `ApiClient`, regenerate the test mocks with `dart run build_runner build --delete-conflicting-outputs`.

```text
lib/
├── config/      Defaults and storage keys
├── models/      Messages, accounts and saved inboxes
├── providers/   Riverpod state: inboxes, messages, settings, updates
├── screens/     Address, inbox, message and settings
├── services/    Mail clients, storage and update lookup
├── utils/       Text helpers, including verification code detection
└── widgets/     Shared UI
website/         Static website with a browser inbox
```

### Mail services

| | Primary: [mail.tm](https://docs.mail.tm/) | Fallback: [Guerrilla Mail](https://www.guerrillamail.com/GuerrillaMailAPI.html) |
|---|---|---|
| Used | By default in the app | When the primary has no domains or is unreachable, and always in browsers |
| Access | Password and token | Anyone who knows the address |
| Messages kept | Set by the service | 1 hour |

Browsers always use the fallback because the primary service does not allow requests from other websites.

## Security

Inbox credentials are kept in the platform's secure storage. Do not use temporary addresses for banking, account recovery or anything sensitive. See [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

No license file is present, so all rights are reserved by the owner.
