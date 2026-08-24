# Contributing to GHOSTHUB

Thank you for helping improve GHOSTHUB. Keep changes focused, preserve the existing Flutter and Dart structure, and explain user-visible behavior clearly.

## Development workflow

1. Create a feature branch from `main`.
2. Install dependencies with `flutter pub get`.
3. Make the smallest coherent change.
4. Run `flutter analyze`, `flutter test`, and `git diff --check`.
5. Open a pull request describing the change, testing performed, and any platform-specific considerations.

```bash
git checkout -b feature/short-description
flutter pub get
flutter analyze
flutter test
git diff --check
```

## Code conventions

Follow the existing Dart formatting and the rules in `analysis_options.yaml`. Keep API access in `ApiClient`, application state in Riverpod providers, and presentation logic in screens and widgets. Do not commit credentials, secure-storage data, build outputs, or local machine configuration.

## Pull requests

A pull request should state the problem, summarize the implementation, list verification commands, and call out breaking changes or security impact. UI changes should include a screenshot or a concise reproduction path where practical. Generated Mockito files should be regenerated when annotated test interfaces change.

## Commit messages

Use short, imperative commit messages that describe the change, such as `Fix full message loading` or `Update Flutter CI`. Keep unrelated refactors separate from behavior changes.
