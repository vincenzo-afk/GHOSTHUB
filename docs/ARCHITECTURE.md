# Architecture

The app is written in Flutter with [Riverpod](https://riverpod.dev/) for state. The website is separate and shares no code with it.

```mermaid
flowchart TD
    UI[Screens and widgets] --> P[Providers]
    P --> C[ApiClient]
    P --> N[PhoneClient]
    N --> Q[SMSPool or SMSCode]
    P --> O[FreeNumberClient]
    O --> L[OnlineSIM]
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

There are two kinds, each with its own notifier.

**Free numbers** are public. `FreeNumberNotifier.take` picks a random country and number from `FreeNumberClient`, and prefers one that received a message in the last two days. It remembers the newest message at that moment and shows only later ones. Up to 3 numbers are kept, and they are checked every 8 seconds for 30 minutes after the last one was taken. The service answers a request for an unknown number with another number, so each answer is compared with what was asked.

**Private numbers** cost money. `PhoneNotifier.generate` orders a number that can receive messages from any website. It asks each `PhoneClient` for its offers, picks random countries among those that cost at most `AppConfig.maxPhoneCents`, and moves on to the next offer or service if one is not available.

Ordering spends money, so it follows stricter rules than other requests:

- The price limit is sent with the order.
- Each order has an idempotency key. If the answer is lost, the order is repeated with the same key, which does not pay twice. If the result is still unknown, the next tap repeats that same order first.
- A number that is still waiting is given back when a new one replaces it.

The services keep the messages. The app stores only which orders were made on this device and shows nothing else, because all users of a release share one account. It asks for messages every 5 seconds, only while a number waits for one and the app is visible.

`AppConfig.builtInKeys` holds the keys of a release build; without them, the app asks the user for a key.

## App lock

`LockGate` wraps the navigator, so it also covers open dialogs. The app underneath keeps its state but receives no input. `LockNotifier` locks at startup and after the app was hidden for a minute. The lock keeps out someone who picks up an open phone. It does not encrypt anything beyond what secure storage already does.

## Message safety

`linkWarnings` checks a link before it opens: text that names another website, a user name in the address, lookalike letters, bare IP addresses and missing encryption.

`findConfirmLink` picks the link that confirms an address, first by its text and then by its path. It opens like every other link: `openLink` shows the full address and waits for the user. `withoutTracking` removes only parameters known to identify the reader and leaves the rest of the link unchanged, because links can be signed. The user can turn this off for each link.

Remote images are left out until the user allows them, and a link shows its full address before it opens. On the website, a message is displayed in a sandboxed frame without scripts and with its own content security policy.
