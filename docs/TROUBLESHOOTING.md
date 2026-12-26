# Troubleshooting

## App

**An expected message does not arrive.** Most mail takes under a minute. Some websites refuse temporary addresses and send nothing. Create another address and try again.

**Messages disappear.** The mail services delete messages after a while. If the inbox says that messages are kept for 1 hour, save what you need before then with the bookmark button. An open message shows when it expires.

**An inbox disappeared.** Check **Delete old inboxes** in the settings. Give an inbox a label to keep it.

**Messages from one sender are missing.** Check **Blocked senders** in the settings.

**"The Gmail service did not accept the API key" or "The service did not accept the API key."** The key was replaced or its subscription ended. Install the latest version of the app. As the owner, see [API keys](RELEASING.md#api-keys).

**"The Gmail service allows no more requests right now."** The daily limit, which all users share, is used up. Try again the next day.

**"There is no money left for new numbers right now."** Numbers are paid from the balance of the project at SMSPool and SMSCode. The owner has to add money first.

**"No number is available right now."** Both services are out of cheap numbers. Try again later.

**"The service did not confirm the order."** Try again before you close the app. The same order is not paid twice.

**No SMS arrives on a phone number.** Many websites refuse free numbers because others used them before, and OnlineSIM hides the messages of banks and some other services. Get another number, or use a private one.

**"This number is no longer available."** OnlineSIM replaces its free numbers from time to time. Remove it and get another.

**I forgot the PIN.** It cannot be recovered. Clear the data of Ghosthub in the Android settings, or reinstall it. This also removes your inboxes from the device, so restore them from a backup if you have one.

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
