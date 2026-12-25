# Setup

1. Install the Flutter SDK and run `flutter pub get`.
2. Start a Waha backend (default port 8081).
3. Copy `config/dev.example.json` to `config/dev.json` and set `API_BASE_URL`.
4. Run `flutter run --dart-define-from-file=config/dev.json`.

Building and configuration details: [docs/development.md](docs/development.md).
