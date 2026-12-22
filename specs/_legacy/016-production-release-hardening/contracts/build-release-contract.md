# Contract: Build Flavors, Compile-Time Defines & Release CI/CD

**Feature**: `016-production-release-hardening`  
**Scope**: `Makefile`, `android/app/build.gradle.kts`, `ios/Flutter/*.xcconfig`, `.github/workflows/release.yml`

## 1. Compile-Time `--dart-define` Interface

| Key | Type | Default (Debug) | Production Release Requirement |
| :--- | :--- | :--- | :--- |
| `ENVIRONMENT` | `String` (`dev` \| `uat` \| `prod`) | `dev` | `prod` (or `uat` for UAT builds) |
| `USE_MOCK_DATA` | `bool` | `true` | `false` (mandatory) |
| `API_BASE_URL` | `String` | Local loopback | Must be `https://...` |
| `ALLOW_DEV_TOOLS` | `bool` | `true` | `false` (ignored in release; `kDebugMode` also required) |
| `TELEMETRY_INGESTION_URL` | `String` | `""` | `https://...` (if empty in release, telemetry dispatcher is disabled) |
| `TELEMETRY_APP_KEY` | `String` | `""` | Production collector key (never `dev-telemetry-app-key`) |
| `TELEMETRY_PRIVACY_SALT` | `String` | Dev-only fallback | Production HMAC salt |
| `INACTIVITY_TIMEOUT_MINUTES` | `int` | `15` | `15` (configurable) |

*(Removed: `GEMINI_API_KEY` / `VITE_GEMINI_API_KEY`)*

## 2. Makefile Release Targets

- `make build-aab FLAVOR=prod API_URL=https://...`:
  - Runs `flutter build appbundle --release --flavor $(FLAVOR) --obfuscate --split-debug-info=build/symbols/android-$(FLAVOR) --dart-define=USE_MOCK_DATA=false --dart-define=ENVIRONMENT=$(FLAVOR) --dart-define=API_BASE_URL=$(API_URL) ...`
- `make build-ipa FLAVOR=prod API_URL=https://...`:
  - Runs `flutter build ipa --release --flavor $(FLAVOR) --obfuscate --split-debug-info=build/symbols/ios-$(FLAVOR) --dart-define=USE_MOCK_DATA=false --dart-define=ENVIRONMENT=$(FLAVOR) --dart-define=API_BASE_URL=$(API_URL) ...`

## 3. GitHub Actions Secrets (`.github/workflows/release.yml`)

### Android Release Signing
- `ANDROID_KEYSTORE_BASE64`: Base64-encoded upload keystore (`.jks` / `.keystore`)
- `ANDROID_KEYSTORE_PASSWORD`: Keystore password
- `ANDROID_KEY_ALIAS`: Upload key alias
- `ANDROID_KEY_PASSWORD`: Key password

### iOS Release Signing
- `IOS_BUILD_CERTIFICATE_BASE64`: Base64-encoded Apple Distribution `.p12` certificate
- `IOS_P12_PASSWORD`: Password for `.p12` certificate
- `IOS_PROVISIONING_PROFILE_BASE64`: Base64-encoded App Store provisioning profile (`.mobileprovision`)
- `IOS_KEYCHAIN_PASSWORD`: Temporary CI keychain password
- `IOS_EXPORT_OPTIONS_PLIST_BASE64`: Base64-encoded `ExportOptions.plist` (or generated with `IOS_TEAM_ID`)

### Environment Build Defines
- `PROD_API_BASE_URL` / `UAT_API_BASE_URL`
- `PROD_TELEMETRY_INGESTION_URL` / `UAT_TELEMETRY_INGESTION_URL`
- `PROD_TELEMETRY_APP_KEY` / `UAT_TELEMETRY_APP_KEY`
- `PROD_TELEMETRY_PRIVACY_SALT` / `UAT_TELEMETRY_PRIVACY_SALT`

### Artifacts Produced
- `android-<flavor>-aab`: `build/app/outputs/bundle/<flavor>Release/app-<flavor>-release.aab`
- `android-<flavor>-symbols`: `build/symbols/android-<flavor>/`
- `ios-<flavor>-ipa`: `build/ios/ipa/*.ipa`
- `ios-<flavor>-symbols`: `build/symbols/ios-<flavor>/`
