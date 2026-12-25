# Contributing

Bug reports, ideas and pull requests are welcome. Report security problems privately, as described in [SECURITY.md](SECURITY.md).

## Set up

Install Flutter 3.29 or newer, then:

```bash
git clone https://github.com/vincenzo-afk/GHOSTHUB.git
cd GHOSTHUB
flutter pub get
flutter run
```

[Architecture](docs/ARCHITECTURE.md) explains how the code is organized.

## Make a change

1. Create a branch from `main`.
2. Keep the change focused, and add a test for new behavior and fixed bugs.
3. Run the checks:

   ```bash
   flutter analyze
   flutter test
   node --check website/app.js
   ```

4. Open a pull request that says what changes for users and how you tested it. Add a screenshot for visible changes.

CI repeats these checks and builds the Android app.

## Conventions

- Network and storage access belongs in `lib/services`, state in `lib/providers`, and presentation in `lib/screens` and `lib/widgets`.
- The interface is black, white and grey. Take colors from the theme.
- Error messages say what happened in plain words, without internal details.
- After changing `ApiClient`, regenerate the mocks with `dart run build_runner build --delete-conflicting-outputs`.
- Commit messages are short and imperative, such as `Fix message loading`.
- Never commit credentials, keystores or build output.

Only the maintainer raises the version, because that [publishes a release](docs/RELEASING.md).
