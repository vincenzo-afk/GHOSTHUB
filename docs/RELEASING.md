# Releasing

A release is published whenever `main` contains a version in `pubspec.yaml` that has no release yet.

## Every release

1. Raise `version` in `pubspec.yaml`, for example from `1.1.0+2` to `1.2.0+3`. Only the part before the `+` matters here: the workflow derives the Android version code from it.
2. Add a `## 1.2.0` section to `CHANGELOG.md`. It becomes the release notes, which the app shows under **What's new**.
3. Push to `main`.

The [Release workflow](../.github/workflows/release.yml) then runs the checks, builds and signs `GhostHub.apk`, verifies the signature and creates the release `v1.2.0`. The website's download button follows on its own.

Minor and patch numbers must stay below 100. To retry after a failure, run the workflow again from the Actions tab.

## How the app finds an update

The app reads the latest release from the GitHub API at launch, and when it returns to the foreground if the last successful check was at least 6 hours ago. It offers an update if the release has a higher version than the app. On Android it downloads `GhostHub.apk`, compares it with the SHA-256 checksum that GitHub publishes, and opens the system installer. Android asks the user to confirm, and the first time also to allow installs from Ghosthub. Other platforms open the release page.

Pre-releases and drafts are not offered.

## Signing key

Android refuses an update that is signed with another key than the installed app, so every release must use the same one. The workflow needs two repository secrets (**Settings > Secrets and variables > Actions**) and stops without them:

| Secret | Content |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The keystore file, base64 encoded |
| `ANDROID_KEYSTORE_PASSWORD` | Password of the keystore and of the key |

To create the key once, with a password of your choice:

```bash
keytool -genkeypair -keystore android/release.jks -storetype PKCS12 \
  -alias ghosthub -keyalg RSA -keysize 4096 -validity 20000 -dname "CN=Ghosthub"
base64 -w0 android/release.jks | gh secret set ANDROID_KEYSTORE_BASE64
gh secret set ANDROID_KEYSTORE_PASSWORD
```

Git ignores the keystore. **Back it up together with its password**, because GitHub does not show secrets again. If the key is lost, users have to uninstall the app, which deletes their inboxes, before they can install a newer version.

To sign on your own computer, create `android/key.properties`, which Git also ignores:

```properties
storeFile=release.jks
keyAlias=ghosthub
storePassword=your password
keyPassword=your password
```

## API keys

Releases contain the keys for Gmail addresses and phone numbers, so that users do not need any. The workflow reads them from three more repository secrets and stops without them:

| Secret | Content |
|---|---|
| `GMAILNATOR_KEY` | RapidAPI key that is subscribed to Gmailnator |
| `SMSPOOL_KEY` | SMSPool API key |
| `SMSCODE_KEY` | SMSCode API token |

Anyone can extract these keys from the APK, and everyone who uses the app orders numbers from your balance. Keep the balances small. To replace a key, create a new one at the service, run `gh secret set` with the name of the secret, and release a new version. Older versions stop working with that service.
