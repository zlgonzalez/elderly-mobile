# Research & Technical Decisions: Production Security Hardening & Store Release Readiness

**Feature**: `016-production-release-hardening`  
**Date**: 2026-12-21

## 1. Eliminating Auth Bypass & Silent Mock Fallbacks in Live Mode

- **Decision**: Remove `_mockFallback` / `_fallback` fields and all `catch` fallbacks to `Mock*Repository` across all 9 `lib/data/repositories/http_*_repository.dart` classes (`HttpAuthRepository`, `HttpResidentRepository`, `HttpCareTasksRepository`, `HttpHealthVitalsRepository`, `HttpMealRepository`, `HttpMemoryRepository`, `HttpMoodRepository`, `HttpMontessoriRepository`, `HttpAiAssistantRepository`). Keep `Mock*Repository` classes selected strictly at the Riverpod provider layer when `AppConfig.useMockData == true` (debug/test only). Propagate typed `ApiException` (including network connectivity / timeout variants) cleanly to presentation controllers/UI.
- **Rationale**: Currently, every `Http*Repository` silently catches network errors and serves `Mock*Repository` data—including authenticating users via `MockAuthRepository.loginWithCredentials` on network errors. Removing the fallback inside `Http*Repository` guarantees fail-closed behavior in live mode while preserving Constitution Principle II (pluggable `Mock*Repository` vs `Http*Repository` routed via Riverpod providers for unit/widget tests and explicit debug mock mode).
- **Alternatives Considered**:
  - Guarding `_mockFallback` with `if (useMockData)` inside `Http*Repository`: Rejected because `Http*Repository` is only instantiated when `useMockData == false`; retaining dead mock references inside HTTP repositories increases risk of accidental bypass and bundles mock fixtures unnecessarily in live paths.

## 2. Hardcoded UUIDs & Unused `GEMINI_API_KEY` Removal

- **Decision**:
  - Remove `geminiApiKey` from `AppConfig` (`lib/core/config/app_config.dart`) and `MockAiAssistantRepository` (`lib/data/repositories/mock_ai_assistant_repository.dart`).
  - Remove the hardcoded default `_sharedInstitutionId = '00000000-0000-0000-0000-000000000001'` in `lib/core/network/api_client.dart` (initialize to `null` and populate exclusively from authenticated user/session payload or explicit tenant context).
  - Remove hardcoded resident UUID fallback `'3b471508-d528-4cfb-a9e0-4ac4b06eeec9'` in `lib/data/repositories/http_auth_repository.dart` (`loginWithCredentials` and `finalizeCaregiverSignUp`); resolve `linkedResidentId` strictly from the backend auth/user response (or `''` / nullable when unassigned so the UI fetches residents via `ResidentRepository` instead of assuming a fixture UUID).
- **Rationale**: Hardcoded fixture UUIDs in production HTTP paths risk cross-tenant or broken resident lookups, and client-side `GEMINI_API_KEY` risks accidental secret embedding in mobile binaries.
- **Alternatives Considered**: Keeping fallback UUIDs behind `kDebugMode`: Rejected because mock mode already uses `MockAuthRepository`, so live HTTP code should never depend on fixture UUIDs.

## 3. Platform Network Security & Backup Disabling (Android & iOS)

- **Decision**:
  - Android `android/app/src/main/AndroidManifest.xml`: Set `android:usesCleartextTraffic="false"` and `android:allowBackup="false"` (and `android:fullBackupContent="false"` / `android:dataExtractionRules` for Android 12+ compliance).
  - Android debug overlay: Add `android/app/src/debug/AndroidManifest.xml` referencing `@xml/network_security_config` and `android/app/src/debug/res/xml/network_security_config.xml` permitting cleartext strictly for `10.0.2.2`, `127.0.0.1`, and `localhost`.
  - iOS `ios/Runner/Info.plist`: Keep default App Transport Security (ATS) strict HTTPS-only (no `NSAllowsArbitraryLoads`).
  - Dart `AppConfigNotifier.setEnvironment` & `AppConfig.validateBaseUrl`: Enforce `https://` scheme for all non-debug environments (`uat`, `production`) and reject `http://` in release builds.
- **Rationale**: Defense-in-depth at both OS network security config and Dart config validation ensures cleartext PHI transmission is impossible in release builds while keeping local emulator development frictionless.
- **Alternatives Considered**: Single `network_security_config.xml` in `main/` with `<debug-overrides>`: Android `<debug-overrides>` only controls trust anchors, not cleartext domain rules; placing `network_security_config.xml` under `src/debug/` guarantees the cleartext domain exemptions are never compiled into release APKs/AABs.

## 4. Release Surface Lockdown & Root Route

- **Decision**:
  - Add compile-time `AppConfig.allowDevTools` (`const bool.fromEnvironment('ALLOW_DEV_TOOLS', defaultValue: false)`), and gate all dev/demo surfaces behind `kDebugMode && AppConfig.allowDevTools` (with `defaultValue: true` only when `kDebugMode` is active, or explicitly `kDebugMode && config.allowDevTools` so tree-shaking strips/blocks them in release).
  - Update `lib/core/router/app_router.dart`: `/` routes to `LoginScreen` by default; `/demo-login` is registered/accessible only when `kDebugMode && config.allowDevTools` (redirecting to `/` otherwise).
  - Hide all `ServerSettingsModal` triggers (`LoginScreen`, `DemoLoginScreen`, `ResidentHeader`) whenever `!(kDebugMode && config.allowDevTools)`.
  - On base URL change in debug builds (`ApiClient` / `AppConfigNotifier.setCustomBaseUrl`), immediately invoke `clearAuthToken()` and wipe persisted tokens so bearer tokens from one backend are never transmitted to another.
- **Rationale**: Prevents end users or app reviewers from stumbling into developer demo login or pointing the app at rogue endpoints, and prevents cross-environment token leakage in debug.

## 5. Secure Token Persistence, 401 Refresh Coalescing, Logout Revocation & Inactivity Timeout

- **Decision**:
  - Add `flutter_secure_storage` (`^9.2.4` or latest compatible with Dart `^3.11.4`) wrapped in a testable `SecureTokenStorage` interface (`lib/core/security/secure_token_storage.dart`) using iOS Keychain (`KeychainAccessibility.first_unlock_this_device`) and Android Keystore-backed encrypted storage, with an in-memory fake for `flutter_test`.
  - Store `accessToken`, `refreshToken`, and serialized minimal session identity (`AuthSession`) securely; hydrate on app startup in `AuthNotifier`.
  - Wire a 401 interceptor inside `ApiClient`: on HTTP 401 (excluding `/auth/login` and `/auth/refresh`), acquire a single in-flight `Future<bool>? _refreshFuture` lock (coalescing concurrent 401s), call `POST /auth/refresh` with the stored refresh token, update secure storage, and retry the original request once. If no refresh token exists or refresh fails (`401`/`404`/`501`/error), clear tokens and invoke an `onUnauthorized` callback that logs out `AuthNotifier` and redirects to `/` with a session-expired snackbar.
  - On explicit sign-out (`AuthNotifier.logout` / `HttpAuthRepository.logout`), attempt `POST /auth/logout` with the refresh/access token (ignoring `404`/`501`/network errors) and unconditionally clear `ApiClient` + `SecureTokenStorage` + `AuthState`.
  - Add `InactivityTimeoutController` (`lib/core/security/inactivity_timeout_controller.dart`) wrapping the root app with a `Listener` (pointer/key activity) and `WidgetsBindingObserver` (lifecycle pause/resume). Configurable via `--dart-define=INACTIVITY_TIMEOUT_MINUTES=15` (default 15 minutes). Shows a 60-second foreground warning dialog ("Stay Signed In") at T-60s; logs out immediately on resume if elapsed background time >= timeout.
- **Rationale**: Satisfies HIPAA automatic logoff guidance, prevents refresh-token replay races under parallel tab requests, and stays backward-compatible with backends that issue access-only tokens.

## 6. PHI Screen Protection (Android `FLAG_SECURE` & iOS App-Switcher Curtain)

- **Decision**:
  - Android (`MainActivity.kt`): In `onCreate`, apply `window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)` when `!BuildConfig.DEBUG` (app-wide in all release builds, relaxed in debug builds for developer diagnostics/screenshots per clarified FR-013).
  - iOS (`SceneDelegate.swift` + `AppDelegate.swift` fallback): In `sceneWillResignActive` (and `applicationWillResignActive` if scene delegate is bypassed), attach a full-window branded privacy overlay (`UIVisualEffectView` blur + Kubo Care branding view, tagged with a fixed tag) above the key window; remove it cleanly in `sceneDidBecomeActive` / `applicationDidBecomeActive` (and `sceneWillEnterForeground`) so it never gets stuck after system dialogs.
- **Rationale**: `FLAG_SECURE` simultaneously blocks screenshots, screen recording, and recent-apps snapshots on Android. On iOS, attaching a window overlay during `willResignActive` and removing it on `didBecomeActive` ensures the OS task-switcher snapshot never captures PHI.

## 7. Production Telemetry, Async Crash Chaining, Queue Bounding & `debugPrint` Guards

- **Decision**:
  - Inject `--dart-define=TELEMETRY_INGESTION_URL`, `--dart-define=TELEMETRY_APP_KEY`, and `--dart-define=TELEMETRY_PRIVACY_SALT` via `AppConfig` into `TelemetryService.initialize()` in `lib/main.dart`, along with `authTokenProvider: () => ApiClient.sharedAuthToken ?? ''`.
  - In `TelemetryService.initialize()`: Remove hardcoded `http://127.0.0.1:8080/...` and `dev-telemetry-app-key` defaults for release builds. If `kReleaseMode` and either `ingestionUrl` or `appKey` is empty (or `ingestionUrl` is not `https://`), skip starting `BatchDispatcher` (safe no-op) while still allowing local crash interception if desired. Pass `privacySalt` to `PIISanitizer(salt: privacySalt)`.
  - In `lib/main.dart`: Capture `final previousOnError = PlatformDispatcher.instance.onError;` *after* `TelemetryService.instance.initialize()`, then chain `return previousOnError?.call(error, stack) ?? false;` for non-font errors so `CrashInterceptor` always receives uncaught async exceptions.
  - In `TelemetryService`: Cap `_stagedEvents` at `maxStagedEvents = 500` (removing the oldest entry at index 0 when full, i.e., ring eviction).
  - Audit all `debugPrint(...)` calls across `lib/` and wrap any unguarded call in `if (kDebugMode) { ... }`.
- **Rationale**: Eliminates localhost/dev-key leaks, fixes dropped async crashes, prevents OOM during prolonged offline telemetry outages, and stops console log leakage in release binaries.

## 8. Store Identity, Flavors, Release Signing, Obfuscation & CI/CD

- **Decision**:
  - Production reverse-DNS ID: `com.kubocare.app` (Android `namespace` + `applicationId`, iOS `PRODUCT_BUNDLE_IDENTIFIER`).
  - Flavors:
    - `dev`: ID `com.kubocare.app.dev`, display name `Kubo Care Dev`
    - `uat`: ID `com.kubocare.app.uat`, display name `Kubo Care UAT`
    - `prod`: ID `com.kubocare.app`, display name `Kubo Care`
  - Android `android/app/build.gradle.kts`:
    - Move `MainActivity.kt` to `android/app/src/main/kotlin/com/kubocare/app/MainActivity.kt` with `package com.kubocare.app`.
    - Add `flavorDimensions += "env"` with `dev`, `uat`, `prod` `productFlavors` setting `applicationIdSuffix` (`.dev`, `.uat`, none) and `resValue("string", "app_name", ...)`, referencing `@string/app_name` in `AndroidManifest.xml`.
    - Add `signingConfigs.release` reading `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` from environment variables (or `key.properties`), falling back gracefully only if not building a signed release, and failing explicitly in release builds if signing secrets are missing.
  - iOS `ios/Flutter/` & `ios/Runner.xcodeproj/`:
    - Update `PRODUCT_BUNDLE_IDENTIFIER` to `com.kubocare.app` (with flavor xcconfigs `Dev.xcconfig`, `Uat.xcconfig`, `Prod.xcconfig` overriding `PRODUCT_BUNDLE_IDENTIFIER` and `APP_DISPLAY_NAME`, and `Info.plist` using `$(APP_DISPLAY_NAME)`).
  - `Makefile`:
    - Add/update `build-aab` (Android App Bundle `.aab`) and `build-ipa` (signed iOS `.ipa` / archive) targets with `--flavor $(FLAVOR) --obfuscate --split-debug-info=build/symbols/$(FLAVOR) --dart-define=USE_MOCK_DATA=false --dart-define=ENVIRONMENT=$(FLAVOR)`.
  - `.github/workflows/release.yml`:
    - Trigger on version tags (`v*.*.*`) and `workflow_dispatch` (with flavor input `uat`/`prod`).
    - Jobs: `verify` (`flutter analyze` + `flutter test`), `build-android` (decodes base64 keystore secret, builds signed obfuscated `.aab`, uploads `.aab` + `build/symbols`), `build-ios` (macOS runner, imports p12 certificate + provisioning profile from secrets, builds signed obfuscated `.ipa`, uploads `.ipa` + `build/symbols`).
- **Rationale**: Follows Flutter's official multi-flavor and CI/CD signing best practices with zero secrets committed to Git.
