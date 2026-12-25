# Development

## Run and test
```bash
flutter pub get
flutter run --dart-define-from-file=config/dev.json
flutter analyze
flutter test
```

## Server address
In order of precedence: the saved custom connection, `web/config.json` (web builds), `API_BASE_URL`, then the platform default on port 8081.

A web build reads `web/config.json`, so it takes priority over `API_BASE_URL`; set it for each deployment.

Other defines: `APP_MODE` (`normal` or `shopping`), `STORE_ID`, `ENABLE_SIMULATOR`, `LOGGING`.

## Release
```bash
scripts/build_release.sh <env>
```
Raises the version and builds the Android APK. Signing needs `android/key.properties`; without it the debug key is used. There is no web deploy script; build with `flutter build web`.
