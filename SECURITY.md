# Security

## Report a vulnerability

Please do not open a public issue. Use [private vulnerability reporting](https://github.com/vincenzo-afk/GHOSTHUB/security/advisories/new) if it is available, or contact the owner through the [vincenzo-afk profile](https://github.com/vincenzo-afk).

Include the affected version and platform, the steps to reproduce the problem and its impact. Remove passwords, tokens and addresses that are still in use.

## Supported versions

Only the [latest release](https://github.com/vincenzo-afk/GHOSTHUB/releases/latest) receives fixes.

## Scope

In scope are the app, the website, the in-app updater, the release workflow and how credentials are stored. The third-party mail services are not under this project's control.

## Protections

- Inbox credentials are kept in the platform's secure storage and excluded from Android backups.
- Updates are downloaded over HTTPS from this repository only, checked against a SHA-256 checksum, and accepted by Android only with the same signing key.
- Messages cannot run scripts, and load remote images only after the user allows it.
- Links show their full address before they open.

## Known limits

Inboxes on the fallback mail service have no password: anyone who knows the address can read them. The app marks these inboxes. Temporary addresses are not suitable for anything sensitive.
