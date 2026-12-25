# Troubleshooting

## App

**An expected message does not arrive.** Most mail takes under a minute. Some websites refuse temporary addresses and send nothing. Create another address and try again.

**Messages disappear.** The mail services delete messages after a while. If the inbox says that messages are kept for 1 hour, save what you need before then with the bookmark button. An open message shows when it expires.

**Messages from one sender are missing.** Check **Blocked senders** in the settings.

**"Your Gmail API key was not accepted."** Open the Gmailnator page on RapidAPI, subscribe to a plan, and paste the key again in the settings.

**"Your Gmail plan allows no more requests right now."** The daily limit is used up. Wait until it resets, or choose a larger plan on RapidAPI.

**"Your balance is too low."** Phone numbers are paid from your balance at SMSPool or SMSCode. Top it up on the website of the service.

**"No number is available for this choice right now."** Choose another country, or switch to the other service.

**"The service did not confirm the order."** The number may have been paid for. Refresh and look under **My numbers** before you try again.

**No SMS arrives on a rented number.** Some websites refuse these numbers. Cancel the number and try another. The service decides on refunds.

**A backup is not accepted.** Paste all of the copied text. If you would exceed 10 inboxes, delete some first. A restored inbox only works while it still exists on the mail service.

**"This inbox no longer exists."** The mail service removed the address. Delete the inbox and create a new one.

**"That name is not available."** Someone else uses the name, or the service does not allow it. Choose another.

**Images are missing.** They are blocked until you tap **Show images**. To always load them, turn on **Always load images** in the settings.

**A link opens the wrong page or an error.** Open it again and turn off **Remove tracking** first. A few websites need these parameters.

**The update does not install.**

- Allow Ghosthub to install apps when Android asks, then tap **Update now** again.
- "App not installed" means that the installed app was signed with another key. This affects apps from before 1.1.0 and apps you built yourself. Uninstall the app, which deletes its inboxes, and install the [latest version](https://github.com/vincenzo-afk/GHOSTHUB/releases/latest).
- Android 6.0 or newer is required.

## Development

**The Release workflow stops at "Prepare signing key".** The signing secrets are missing. See [Releasing](RELEASING.md#signing-key).

**"Building with plugins requires symlink support" on Windows.** Turn on Developer Mode in the Windows settings. It is only needed to build the Windows app.

**Tests fail with a missing stub after changing `ApiClient`.** Regenerate the mocks:

```bash
dart run build_runner build --delete-conflicting-outputs
```
