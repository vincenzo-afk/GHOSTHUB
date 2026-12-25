# Privacy

Ghosthub has no accounts, advertising or analytics, and no server of its own.

| Data | Where it goes |
|---|---|
| Mail sent to your temporary address | Received and stored by an independent disposable mail service ([which ones](../README.md#mail-services)) |
| Your IP address | Visible to the mail service and to GitHub, which your device contacts directly |
| Inboxes, their passwords and labels, and settings | In the app: the device's secure storage |
| Current address on the website | The browser's local storage |

- Addresses on the fallback service have no password. Anyone who knows the address can read its mail. The app marks these inboxes, and the website uses only this kind.
- Images in messages can tell the sender that you opened them, so they load only after you allow it.
- Deleting an inbox removes it from the device and asks the mail service to remove it.

The website shows this information in [`website/privacy.html`](../website/privacy.html). Keep both up to date.
