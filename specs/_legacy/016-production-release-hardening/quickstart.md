# Quickstart: Hardened Development & Production Release Builds

**Feature**: `016-production-release-hardening`

## 1. Local Development (Debug + Mock or Local Backend)

```bash
# Run dev flavor in debug mode with mock data
make run

# Run dev flavor against local backend (cleartext localhost allowed in debug only)
flutter run --flavor dev \
  --dart-define=USE_MOCK_DATA=false \
  --dart-define=ENVIRONMENT=dev \
  --dart-define=API_BASE_URL=http://127.0.0.1:8080/api/v1 \
  --dart-define=ALLOW_DEV_TOOLS=true
```

## 2. Running Automated Verification

```bash
flutter analyze
flutter test
```

## 3. Building Signed & Obfuscated Release Artifacts Locally

### Android App Bundle (`.aab`)

```bash
export ANDROID_KEYSTORE_PATH=/path/to/upload-keystore.jks
export ANDROID_KEYSTORE_PASSWORD="..."
export ANDROID_KEY_ALIAS="upload"
export ANDROID_KEY_PASSWORD="..."

make build-aab FLAVOR=prod \
  API_URL=https://api.kubocare.app/api/v1 \
  TELEMETRY_URL=https://telemetry.kubocare.app/api/v1/telemetry/events \
  TELEMETRY_KEY="..." \
  TELEMETRY_SALT="..."
```

Output:
- Bundle: `build/app/outputs/bundle/prodRelease/app-prod-release.aab`
- Split debug symbols: `build/symbols/android-prod/`

### iOS Release Package (`.ipa`)

```bash
make build-ipa FLAVOR=prod \
  API_URL=https://api.kubocare.app/api/v1 \
  TELEMETRY_URL=https://telemetry.kubocare.app/api/v1/telemetry/events \
  TELEMETRY_KEY="..." \
  TELEMETRY_SALT="..."
```

Output:
- Archive/IPA: `build/ios/ipa/`
- Split debug symbols: `build/symbols/ios-prod/`

## 4. Release Security Verification Checklist

1. Launch release build with network disabled -> Sign-In fails closed with error message; zero mock login or synthetic clinical fixtures.
2. Confirm `/` opens `LoginScreen`; Demo Login and Server Settings are absent and unreachable.
3. Background the app on Android & iOS -> Recent-apps preview is obscured; Android blocks screenshots.
4. Leave an authenticated session idle for 14 minutes -> 60-second "Stay Signed In" prompt appears; expires at 15 minutes (or immediately on resume if backgrounded >= 15 minutes).
5. Trigger CI release workflow (tag `vX.Y.Z` or `workflow_dispatch`) -> Verify `verify`, `build-android`, and `build-ios` jobs succeed and publish `.aab`, `.ipa`, and split debug symbols.
