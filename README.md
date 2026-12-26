# Ghosthub

Temporary email addresses that keep your real one private: a Flutter app and a website with its own inbox.

[Download the Android app](https://github.com/vincenzo-afk/GHOSTHUB/releases/latest/download/GhostHub.apk) · [All releases](https://github.com/vincenzo-afk/GHOSTHUB/releases) · [Report a bug](https://github.com/vincenzo-afk/GHOSTHUB/issues/new?template=bug_report.md)

<p>
  <img src="website/assets/app-inbox.png" width="240" alt="Inbox with a verification code ready to copy">
  <img src="website/assets/app-message.png" width="240" alt="Open message with images blocked">
</p>

## Features

**Addresses**

- Random addresses, or names you choose, with up to 10 labeled inboxes at once
- Temporary Gmail addresses, ready to use
- Variations of your own Gmail address that all reach your normal inbox
- Copy, label or delete any inbox from the list
- Copy, share or show an address as a QR code, or copy new ones automatically
- Made-up sign-up details: name, username, birth date and a strong password, with or without symbols
- Old inboxes deleted automatically, if you want that

**Inbox**

- Verification codes found in messages and copied with one tap, also from the address screen
- One list of all codes from the open inbox, saved messages and phone numbers
- A button for the link that confirms your email address
- Search, sorting, and filters for unread messages, codes and files
- New codes copied by themselves, if you want that
- Swipe to delete, delete everything from one sender or everything you have read, or long press to select several messages
- Messages saved on the device, one by one or several at once, stay readable and searchable after the inbox has expired
- Blocked senders, or everyone at a domain, hidden from every inbox
- Automatic checking with an alert for new mail in any of your inboxes while the app is open
- Attachment downloads (primary mail service only), sharing, and adjustable text size

**Phone numbers**

- Free random numbers from 24 countries, without an account or payment
- Each number has its own inbox, with codes copied with one tap. The last 3 numbers and their SMS are kept
- A count of new SMS on the Phone tab

**Privacy**

- Remote images blocked until you allow them
- Links listed with their real destination and confirmed before they open
- Tracking parameters removed from links, and warnings about suspicious ones
- Optional PIN to open the app
- Optional empty window in recent apps, which also blocks screenshots
- No accounts, advertising or analytics

**App**

- Black and white design, light and dark
- Opens on the tab you choose
- Updates offered and installed from inside the Android app, with a list of what changed
- Backup to move inboxes to another device

**Website**

- The same kind of inbox in the browser, with the last 5 addresses to return to
- Messages saved as files that load nothing from the internet

## Install

Download the [latest APK](https://github.com/vincenzo-afk/GHOSTHUB/releases/latest/download/GhostHub.apk) on a device with Android 6.0 or newer and open it. Android asks you to allow installs from your browser the first time. Later versions are offered inside the app.

If the download is not available, no version has been released yet.

## API keys

Temporary Gmail addresses use a service that needs an account. Released versions of the app contain the key of the project, so users enter nothing. The key comes from [repository secrets](docs/RELEASING.md#api-keys) and is never in the source code. An app you build yourself has no key and asks for yours under **Settings > API keys**.

| Feature | Service | Notes |
|---|---|---|
| Temporary Gmail addresses | [Gmailnator on RapidAPI](https://rapidapi.com/johndevz/api/gmailnator) | The free plan allowed 50 requests a day in December 2026, shared by everyone who uses the key. Creating an address, refreshing its inbox and opening a message each use one, so these inboxes are only checked when you refresh them. |

Phone numbers come from the public API of [OnlineSIM](https://onlinesim.io/openapi_docs/Onlinesim-API-UN/Onlinesim-API-UN-get-api-getfreelist), which needs no key.

A key inside an APK can be extracted. Replace it if it is misused.

## Documentation

| Document | Content |
|---|---|
| [Releasing](docs/RELEASING.md) | Publish an update and set up the signing key |
| [Website](docs/WEBSITE.md) | Host the website |
| [Architecture](docs/ARCHITECTURE.md) | How the app works inside |
| [Troubleshooting](docs/TROUBLESHOOTING.md) | Common problems and their solutions |
| [Privacy](docs/PRIVACY.md) | What data is handled, and by whom |
| [Contributing](CONTRIBUTING.md) | How to propose a change |
| [Changelog](CHANGELOG.md) | What changed in each version |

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
├── providers/   Riverpod state: inboxes, messages, phone numbers, blocked senders, settings, updates
├── screens/     Address, inbox, message, phone numbers, saved messages and settings
├── services/    Mail and phone clients, storage and update lookup
├── utils/       Text helpers, including verification code detection
└── widgets/     Shared UI
website/         Static website with a browser inbox
docs/            Guides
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
