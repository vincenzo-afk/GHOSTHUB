# Privacy

Ghosthub has no accounts, advertising or analytics, and no server of its own.

| Data | Where it goes |
|---|---|
| Mail sent to your temporary address | Received and stored by an independent disposable mail service ([which ones](../README.md#mail-services)) |
| Your IP address | Visible to the mail service and to GitHub, which your device contacts directly |
| Inboxes, their passwords and labels, and settings | In the app: the device's secure storage |
| Saved messages and blocked senders | In the app: the device's secure storage |
| Mail of temporary Gmail addresses | Received by shared Gmail accounts of the Gmailnator service, and requested through RapidAPI |
| SMS of phone numbers | Public. OnlineSIM receives them and shows them to anyone on its website |
| PIN of the app lock | In the app: the device's secure storage |
| Sign-up details | Nowhere. They are made up on the device and not stored |
| API keys you enter in an app you built yourself | In the app: the device's secure storage. Sent only to the service they belong to |
| Your own Gmail address in the generator | Nowhere. Variations are made on the device and nothing is stored |
| Backup of the inboxes | The clipboard, when you copy one. It contains the passwords, so keep it somewhere safe |
| Last 5 addresses on the website | The browser's local storage |

- Addresses on the fallback service have no password. Anyone who knows the address can read its mail. The app marks these inboxes, and the website uses only this kind.
- Images in messages can tell the sender that you opened them, so they load only after you allow it.
- Deleting an inbox removes it from the device and asks the mail service to remove it. Messages saved in the app stay until they are removed from the saved messages.
- With **Delete old inboxes** turned on, the app does this by itself when it opens, for inboxes past the age you chose. Inboxes with a label are kept.
- Temporary Gmail messages cannot be deleted from the service. Deleting one hides it on the device.
- The app hides messages that a phone number received before you took it, because they were meant for others. Other people can read yours in the same way.
- Other people get the same phone numbers. Do not use one for an account you want to keep.
- The SMS of your last 3 numbers are also kept in the app, in the device's secure storage, until you remove the number.
- Blocking happens on the device. The mail service still receives the messages, and the sender is not told.

The website shows this information in [`website/privacy.html`](../website/privacy.html). Keep both up to date.
