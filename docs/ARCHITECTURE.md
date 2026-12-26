# Architecture

The app is written in Flutter with [Riverpod](https://riverpod.dev/) for state. The website is separate and shares no code with it.

```mermaid
flowchart TD
    UI[Screens and widgets] --> P[Providers]
    P --> C[ApiClient]
    P --> N[PhoneClient]
    N --> Q[SMSPool or SMSCode]
    P --> S[StorageService]
    P --> U[UpdateService]
    C --> M[Primary mail service]
    C --> F[FallbackMailClient]
    F --> G[Fallback mail service]
    S --> K[Platform secure storage]
    U --> R[GitHub releases]
```

## Layers

| Folder | Responsibility |
|---|---|
| `lib/screens`, `lib/widgets` | Presentation. No network or storage access. |
| `lib/providers` | State, and the rules for changing it. |
| `lib/services` | Network and storage. |
| `lib/models` | Data, parsed defensively because the services are not ours. |
| `lib/utils` | Pure text functions, such as finding verification codes. |

## Inboxes

`AccountNotifier` owns the saved inboxes. Each is a `MailSession`: the address, its credentials, the service it lives on and an optional label. They are restored from storage without a network request, so the app opens immediately and works offline. A failed request never removes a saved inbox.

`ApiClient.createInbox` tries the primary service for up to 12 seconds, then uses the fallback. A name that is taken on the primary service is reported to the user instead. All other methods hide which service an inbox uses.

- **Primary:** an expired token is renewed once with the stored password, and the request is repeated.
- **Fallback:** an expired session is created again from the user name.

`exportInboxes` turns the inboxes, including their credentials, into JSON text, and `importInboxes` adds the ones that are missing. A backup that is damaged or would exceed the limit is refused as a whole.

A temporary Gmail address is a third kind of inbox, created by `GmailClient`. The service limits requests per day, so `isCheckedManually` excludes these inboxes from all automatic checks, and failed requests are not repeated. The service also gives each message a new id in every response and cannot mark or delete messages. `GmailClient` therefore derives stable ids and remembers read and deleted messages in storage.

`deleteOldInboxes` runs when the app opens or returns. It skips inboxes with a label and those without a creation date, and keeps an inbox that the service could not delete.

## Messages

`MessagesNotifier` loads the list, checks for new mail on a timer and keeps opened messages in memory.

- Callers that load at the same time share one request.
- A response is dropped if the user switched inboxes while it was on its way.
- Local read and delete changes are applied on top of each response, because the server may not reflect them yet.
- If nothing changed, the list object is reused so that the screen does not rebuild its rows.
- The timer stops while the app is in the background.

`OtherInboxesNotifier` counts unread messages in the inboxes that are not open. It checks them one after the other, at most once a minute, and only while the app is visible and automatic checking is on.

List responses contain an excerpt only. The body is requested when a message is opened.

`SavedMessagesNotifier` keeps up to 50 full messages in secure storage, independent of their inbox. `BlockedSendersNotifier` keeps the blocked addresses, and `MessagesNotifier` leaves their messages out of the list.

## Phone numbers

`PhoneClient` has one implementation per service, and `PhoneNotifier` holds the state of each. The services keep the orders and their messages, so the app stores only a title for each number.

Ordering spends money, so it follows stricter rules than other requests:

- The user confirms a highest price, which is sent with the order.
- Each order has an idempotency key. If the answer is lost, the order is repeated with the same key, which does not pay twice.
- If the result is still unknown, the app says so instead of reporting a failure.

After a price is loaded, `findSameQuote` looks for the same country and website at the other service by name. The screen offers that service only if it is cheaper, or if the chosen one has no number. Nothing is ordered by comparing.

Orders are checked every 5 seconds, only while a number waits for an SMS and the app is visible.

The key usually belongs to an account that all users share, so `PhoneNotifier` leaves out orders that were not made on this device. `AppConfig.builtInKeys` holds the keys of a release build; without them, the app asks the user for a key.

## Message safety

`findConfirmLink` picks the link that confirms an address, first by its text and then by its path. It opens like every other link: `openLink` shows the full address and waits for the user. `withoutTracking` removes only parameters known to identify the reader and leaves the rest of the link unchanged, because links can be signed. The user can turn this off for each link.

Remote images are left out until the user allows them, and a link shows its full address before it opens. On the website, a message is displayed in a sandboxed frame without scripts and with its own content security policy.
