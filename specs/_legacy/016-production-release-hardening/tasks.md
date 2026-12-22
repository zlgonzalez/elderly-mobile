# Tasks: Production Security Hardening & Store Release Readiness

**Input**: Design documents from `/specs/016-production-release-hardening/`
**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/auth-session-contract.md`, `contracts/build-release-contract.md`, `quickstart.md`

**Tests**: Automated `flutter_test` unit and widget tests are included per Constitution Principle III ("All core configuration, data repositories, and interactive UI flows must be covered by automated `flutter_test` unit and widget tests that run cleanly without external network dependencies").

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (`US1`, `US2`, `US3`, `US4`)
- Every task includes exact file paths

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Add required security dependency and prepare security module directory

- [X] T001 Add `flutter_secure_storage` dependency in `pubspec.yaml` and run `flutter pub get` (FR-007)
- [X] T002 [P] Create `lib/core/security/` module directory structure for token storage and inactivity timeout controllers (FR-007, FR-011)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Hardened configuration and core network primitives that all user stories build upon

**⚠️ CRITICAL**: Complete this phase before starting User Story phases

- [X] T003 Harden `AppConfig` and `AppConfigNotifier` in `lib/core/config/app_config.dart`: remove `geminiApiKey` (`GEMINI_API_KEY`/`VITE_GEMINI_API_KEY`), add `allowDevTools`, `isDevToolsEnabled` (`kDebugMode && allowDevTools`), `telemetryIngestionUrl`, `telemetryAppKey`, `telemetryPrivacySalt`, `inactivityTimeoutMinutes`, enforce `https://` in `setEnvironment` and `validateBaseUrl` for non-debug environments (`uat`/`production`), and ignore persisted custom base URL overrides when `!isDevToolsEnabled` (FR-003, FR-004, FR-011, FR-014, FR-015, FR-018)
- [X] T004 [P] Remove `geminiApiKey` references from `lib/data/repositories/mock_ai_assistant_repository.dart` (FR-014)
- [X] T005 [P] Create `SecureTokenStorage` interface, `FlutterSecureTokenStorage` implementation (iOS Keychain `first_unlock_this_device`, Android Keystore-backed encrypted storage), `InMemorySecureTokenStorage` test fake, and `secureTokenStorageProvider` in `lib/core/security/secure_token_storage.dart` (FR-007)
- [X] T006 Harden `ApiClient` base state in `lib/core/network/api_client.dart`: remove hardcoded `_sharedInstitutionId = '00000000-0000-0000-0000-000000000001'` default (initialize to `null`), add typed network/timeout flags on `ApiException`, and clear `_sharedAuthToken` / `_authToken` / `_sharedInstitutionId` whenever base URL changes (FR-001, FR-006, FR-024)

**Checkpoint**: Foundation ready — `AppConfig`, `SecureTokenStorage`, and hardened `ApiClient` base state are in place.

---

## Phase 3: User Story 1 - Fail-Closed Authentication & Encrypted Production Networking (Priority: P1) 🎯 MVP

**Goal**: Eliminate all auth bypasses and silent mock fallbacks when `useMockData == false`, enforce HTTPS-only release transport, lock down `DemoLoginScreen` and `ServerSettingsModal` in release builds, make `LoginScreen` the default root route, and wipe tokens on debug base URL changes.

**Independent Test**: Run unit and widget tests verifying zero mock fallback across all 9 HTTP repositories on network failure, HTTPS rejection on non-debug environments, `/` routing to `LoginScreen`, hidden/blocked `DemoLoginScreen` and `ServerSettingsModal` when dev tools are disabled, and immediate token wipe on base URL change.

### Implementation for User Story 1

- [X] T007 [P] [US1] Remove `_mockFallback` and hardcoded fallback resident UUID (`3b471508-d528-4cfb-a9e0-4ac4b06eeec9`) from `lib/data/repositories/http_auth_repository.dart`; propagate typed `ApiException` on network/server failure in `loginWithCredentials`, `getDemoAccounts`, `selectDemoProfile`, and `finalizeCaregiverSignUp` (FR-001, FR-024)
- [X] T008 [P] [US1] Remove `_fallback` (`MockResidentRepository`) catch fallbacks in `lib/data/repositories/http_resident_repository.dart` and propagate typed `ApiException` (FR-001)
- [X] T009 [P] [US1] Remove `_fallback` (`MockCareTasksRepository`) catch fallbacks in `lib/data/repositories/http_care_tasks_repository.dart` and propagate typed `ApiException` (FR-001)
- [X] T010 [P] [US1] Remove `_fallback` (`MockHealthVitalsRepository`) catch fallbacks in `lib/data/repositories/http_health_vitals_repository.dart`, verify/parameterize any non-schema fallback UUID (`template_id`), and propagate typed `ApiException` (FR-001, FR-024)
- [X] T011 [P] [US1] Remove `_fallback` (`MockMealRepository`) catch fallbacks in `lib/data/repositories/http_meal_repository.dart` and propagate typed `ApiException` (FR-001)
- [X] T012 [P] [US1] Remove `_fallback` (`MockMemoryRepository`) catch fallbacks in `lib/data/repositories/http_memory_repository.dart` and propagate typed `ApiException` (FR-001)
- [X] T013 [P] [US1] Remove `_fallback` (`MockMoodRepository`) catch fallbacks in `lib/data/repositories/http_mood_repository.dart` and propagate typed `ApiException` (FR-001)
- [X] T014 [P] [US1] Remove `_fallback` (`MockMontessoriRepository`) catch fallbacks in `lib/data/repositories/http_montessori_repository.dart` and propagate typed `ApiException` (FR-001)
- [X] T015 [P] [US1] Remove `_fallback` (`MockAiAssistantRepository`) catch fallbacks in `lib/data/repositories/http_ai_assistant_repository.dart` and propagate typed `ApiException` (FR-001)
- [X] T016 [US1] Update `lib/core/router/app_router.dart` so `/` renders `LoginScreen` by default, `/demo-login` is gated strictly behind `kDebugMode && appConfig.allowDevTools` (redirecting to `/` otherwise), and unauthenticated redirects go to `/` (FR-004, FR-005)
- [X] T017 [P] [US1] Gate `ServerSettingsModal` triggers and Demo Login navigation links behind `appConfig.isDevToolsEnabled` (`kDebugMode && allowDevTools`) in `lib/presentation/auth/login_screen.dart` and `lib/presentation/shared/resident_header.dart` (FR-004)
- [X] T018 [US1] Clear auth tokens and persisted session immediately when `setCustomBaseUrl` changes the base URL in debug builds in `lib/core/config/app_config.dart` and `lib/presentation/shared/server_settings_modal.dart` (FR-006)
- [X] T019 [P] [US1] Set `android:usesCleartextTraffic="false"` in `android/app/src/main/AndroidManifest.xml` and create debug-only `android/app/src/debug/AndroidManifest.xml` and `android/app/src/debug/res/xml/network_security_config.xml` permitting cleartext strictly for `10.0.2.2`, `127.0.0.1`, and `localhost` (FR-002)
- [X] T020 [P] [US1] Add unit tests for HTTPS enforcement, `allowDevTools` gating, and `GEMINI_API_KEY` removal in `test/unit/app_config_security_test.dart` (FR-002, FR-003, FR-004, FR-014)
- [X] T021 [P] [US1] Add widget tests verifying `/` routes to `LoginScreen` and `DemoLoginScreen` / `ServerSettingsModal` are hidden and unreachable when dev tools are disabled in `test/widget/release_surface_lockdown_test.dart` (FR-004, FR-005)

**Checkpoint**: User Story 1 is independently functional and verifiable — zero auth bypass or fixture fallback in live mode, HTTPS-only release networking, and locked-down release UI.

---

## Phase 4: User Story 2 - Secure Persistent Caregiver Sessions & Automatic Session Protection (Priority: P1)

**Goal**: Persist access/refresh tokens in Keychain/Keystore, transparently refresh expired access tokens with single-flight coalescing on `401`, revoke sessions on `/auth/logout`, auto-logout on unrecoverable `401`, and enforce a 15-minute caregiver inactivity timeout with a 60-second foreground warning prompt.

**Independent Test**: Run offline unit and widget tests verifying token persistence/restoration via `SecureTokenStorage`, concurrent `401` refresh coalescing, graceful `404`/`501` fallback to local logout, `/auth/logout` revocation with unconditional local wipe, and 15-minute inactivity timeout (60s foreground warning + immediate background-resume expiry).

### Implementation for User Story 2

- [X] T022 [US2] Extend `AuthRepository` interface in `lib/data/repositories/auth_repository.dart` (and no-op/mock implementations in `lib/data/repositories/mock_auth_repository.dart`) to expose token refresh (`refreshSession`), server-side logout revocation, and stored session restoration (FR-007, FR-008, FR-009)
- [X] T023 [US2] Implement access/refresh token persistence (`SecureTokenStorage`), `POST /auth/refresh`, and `POST /auth/logout` (gracefully handling `404`/`501`/offline errors while unconditionally wiping local tokens) in `lib/data/repositories/http_auth_repository.dart` (FR-007, FR-008, FR-009)
- [X] T024 [US2] Wire coalesced `401` refresh-and-retry interceptor (`_refreshInFlight` single-flight lock) and `onUnauthorized` auto-logout callback in `lib/core/network/api_client.dart` (FR-008, FR-010)
- [X] T025 [US2] Update `AuthNotifier` in `lib/presentation/auth/auth_provider.dart` to hydrate persisted sessions from `SecureTokenStorage` on startup, register `ApiClient`'s `onUnauthorized` callback (clearing state, redirecting to `/`, showing session-expired notice), and invoke server-side logout + storage wipe on explicit `logout()` (FR-007, FR-009, FR-010)
- [X] T026 [P] [US2] Create `InactivityTimeoutController` (pointer/activity reset, configurable timeout defaulting to 15 minutes, 60-second foreground warning trigger, `WidgetsBindingObserver` background-resume expiry) in `lib/core/security/inactivity_timeout_controller.dart` (FR-011)
- [X] T027 [P] [US2] Create accessible 60-second countdown warning dialog (`InactivityWarningDialog` with `>= 48dp` "Stay Signed In" and "Sign Out" buttons) in `lib/presentation/shared/inactivity_warning_dialog.dart` (FR-011)
- [X] T028 [US2] Wire `InactivityTimeoutController` and `InactivityWarningDialog` around authenticated app routes in `lib/main.dart` (FR-011)
- [X] T029 [P] [US2] Add unit tests for `SecureTokenStorage` persistence, restore, and wipe in `test/unit/secure_token_storage_test.dart` (FR-007)
- [X] T030 [P] [US2] Add unit tests for zero mock fallback on `HttpAuthRepository`, concurrent `401` refresh coalescing, unrecoverable `401` auto-logout, offline/server `/auth/logout`, and base URL token wipe in `test/unit/auth_hardening_test.dart` (FR-001, FR-006, FR-008, FR-009, FR-010)
- [X] T031 [P] [US2] Add unit/widget tests for foreground 60s inactivity warning, "Stay Signed In" reset, foreground timeout logout, and background-resume immediate logout in `test/unit/inactivity_timeout_test.dart` (FR-011)

**Checkpoint**: User Stories 1 and 2 are both independently functional and verified — complete fail-closed auth, secure Keychain/Keystore persistence, coalesced 401 refresh, server logout, and inactivity timeout.

---

## Phase 5: User Story 3 - PHI Platform Hardening & Production Telemetry Safety (Priority: P2)

**Goal**: Prevent Android cloud/ADB backups, enforce Android `FLAG_SECURE` and iOS app-switcher privacy obscuring, configure production telemetry from `--dart-define` with no localhost/dev-key defaults in release, chain `PlatformDispatcher.instance.onError` so async crashes are captured, cap `_stagedEvents` at 500 with ring eviction, and inject build-time HMAC privacy salt.

**Independent Test**: Verify Android manifest `allowBackup="false"`, `MainActivity.kt` `FLAG_SECURE`, iOS `SceneDelegate.swift`/`AppDelegate.swift` privacy overlay hooks, and run unit tests confirming build-time telemetry config (safe disable when unconfigured in release), chained async crash capture, 500-event staging ring eviction, and build-time HMAC salt injection.

### Implementation for User Story 3

- [X] T032 [P] [US3] Disable Android cloud and ADB backups (`android:allowBackup="false"`, `android:fullBackupContent="false"`) in `android/app/src/main/AndroidManifest.xml` (FR-012)
- [X] T033 [US3] Add `WindowManager.LayoutParams.FLAG_SECURE` (enabled in non-debug/release builds) in Android `MainActivity.kt` (`android/app/src/main/kotlin/com/example/elderly_mobile/MainActivity.kt`, relocated to `com/kubocare/app/MainActivity.kt` in `T039`) (FR-013)
- [X] T034 [P] [US3] Add app-switcher privacy blur/curtain overlay on `sceneWillResignActive` / `sceneDidBecomeActive` in `ios/Runner/SceneDelegate.swift` and fallback lifecycle hooks in `ios/Runner/AppDelegate.swift` (FR-013)
- [X] T035 [P] [US3] Update `PIISanitizer` in `lib/core/telemetry/privacy/pii_sanitizer.dart` to accept an injected build-time `privacySalt` for HMAC-SHA256 pseudonymization (FR-018)
- [X] T036 [US3] Harden `TelemetryService` in `lib/core/telemetry/telemetry_service.dart`: remove hardcoded `127.0.0.1` and `dev-telemetry-app-key` defaults in release builds (disable dispatcher safely if unconfigured or non-HTTPS in release), wire injected `privacySalt` into `PIISanitizer`, and cap `_stagedEvents` at `maxStagedEvents = 500` with FIFO ring eviction (FR-015, FR-017, FR-018)
- [X] T037 [US3] Update `lib/main.dart` to pass build-time `AppConfig` telemetry `ingestionUrl`, `appKey`, `privacySalt`, and `authTokenProvider` into `TelemetryService.instance.initialize()`, and chain (rather than overwrite) the previous `PlatformDispatcher.instance.onError` handler so `CrashInterceptor` captures uncaught async exceptions (FR-015, FR-016, FR-018)
- [X] T038 [P] [US3] Add unit tests for build-time telemetry config, release localhost/dev-key suppression, chained async crash capture, 500-event ring eviction cap, and injected HMAC privacy salt in `test/unit/telemetry_hardening_test.dart` (FR-015, FR-016, FR-017, FR-018)

**Checkpoint**: User Story 3 is independently functional and verified — PHI platform protections and production-safe telemetry are complete.

---

## Phase 6: User Story 4 - App Store & Google Play Build Flavors, Signing & Automated Release CI/CD (Priority: P2)

**Goal**: Replace `com.example.elderly_mobile` with `com.kubocare.app` (`Kubo Care`), add `dev`/`uat`/`prod` build flavors across Android and iOS, configure Android CI release signing, update `Makefile` release targets with obfuscation & split debug symbols, and add `.github/workflows/release.yml`.

**Independent Test**: Verify zero `com.example.*` identifiers remain in Android/iOS project files, inspect `dev`/`uat`/`prod` flavor configurations and signing env-var wiring, verify `Makefile` targets include `--obfuscate --split-debug-info=build/symbols --dart-define=USE_MOCK_DATA=false`, and validate `.github/workflows/release.yml` syntax and job structure.

### Implementation for User Story 4

- [X] T039 [P] [US4] Migrate Android `namespace` and `applicationId` to `com.kubocare.app`, move `MainActivity.kt` from `android/app/src/main/kotlin/com/example/elderly_mobile/MainActivity.kt` to `android/app/src/main/kotlin/com/kubocare/app/MainActivity.kt` (updating package declaration), and update `android:label="@string/app_name"` in `android/app/src/main/AndroidManifest.xml` (FR-019)
- [X] T040 [US4] Configure `dev` (`com.kubocare.app.dev`, `Kubo Care Dev`), `uat` (`com.kubocare.app.uat`, `Kubo Care UAT`), and `prod` (`com.kubocare.app`, `Kubo Care`) `productFlavors` and CI env-backed `signingConfigs.release` (`ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) in `android/app/build.gradle.kts` (FR-020, FR-021)
- [X] T041 [P] [US4] Create iOS flavor configuration files `ios/Flutter/Dev.xcconfig`, `ios/Flutter/Uat.xcconfig`, and `ios/Flutter/Prod.xcconfig`, update `ios/Runner/Info.plist` (`CFBundleDisplayName` to `$(APP_DISPLAY_NAME)` and confirm strict ATS with no `NSAllowsArbitraryLoads`), and update `PRODUCT_BUNDLE_IDENTIFIER` to `com.kubocare.app` (with `dev`/`uat`/`prod` build configurations/schemes) in `ios/Runner.xcodeproj/project.pbxproj` (FR-002, FR-019, FR-020)
- [X] T042 [P] [US4] Update `Makefile` release targets (`build-aab`, `build-ipa`, `build-apk`, `build-ios`) to support `FLAVOR` (`dev`/`uat`/`prod`), `--obfuscate --split-debug-info=build/symbols`, `--dart-define=USE_MOCK_DATA=false`, and telemetry build defines (FR-020, FR-022)
- [X] T043 [P] [US4] Create automated CI/CD release workflow in `.github/workflows/release.yml` with `verify` (`flutter analyze` + `flutter test`), `build-android` (signed obfuscated `.aab` + symbol upload), and `build-ios` (signed obfuscated `.ipa` + symbol upload) jobs triggered on `v*.*.*` tags and `workflow_dispatch`, and verify `.github/workflows/test.yml` PR checks remain enforced (FR-021, FR-022, FR-023, FR-026)

**Checkpoint**: User Story 4 is independently verifiable — store-ready identity, multi-flavor builds, secure signing, obfuscation, and automated CI/CD workflows are in place.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Final security hygiene, regression alignment, and full verification gate

- [X] T044 [P] Audit all `debugPrint(` calls across `lib/` and wrap any unguarded calls in `if (kDebugMode)` so release builds emit zero diagnostic console logs (FR-025)
- [X] T045 Update any existing tests in `test/` that assumed `/` renders `DemoLoginScreen` or relied on hardcoded fallback UUIDs so the entire suite aligns with hardened behavior (FR-005, FR-024)
- [X] T046 Run `flutter analyze` and `flutter test` across the full repository and verify zero warnings, zero errors, and 100% passing tests (FR-023)
- [X] T047 Verify `grep -rn "com.example" android/ ios/` returns zero matches, confirm `NSAllowsArbitraryLoads` is absent from `ios/Runner/Info.plist`, and confirm `specs/016-production-release-hardening/spec.md` matches the final implemented diff (FR-002, FR-019)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: No dependencies — start immediately.
- **Phase 2 (Foundational)**: Depends on Phase 1 (`flutter_secure_storage` added) — **BLOCKS** all user stories.
- **Phase 3 (US1 - P1 MVP)**: Depends on Phase 2.
- **Phase 4 (US2 - P1)**: Depends on Phase 2 and shares `http_auth_repository.dart` / `api_client.dart` with US1 (execute T022–T025 after T007).
- **Phase 5 (US3 - P2)**: Depends on Phase 2; independent of US1/US2 except `lib/main.dart` coordination with T028.
- **Phase 6 (US4 - P2)**: Depends on Phase 1; `MainActivity.kt` move (T039) coordinates with `FLAG_SECURE` (T033).
- **Phase 7 (Polish)**: Depends on Phases 3–6.

### Parallel Opportunities

- **Phase 2**: T004 (`mock_ai_assistant_repository.dart`) and T005 (`secure_token_storage.dart`) can run in parallel with T003 (`app_config.dart`).
- **Phase 3 (US1)**: All 9 `http_*_repository.dart` fallback removals (T007–T015), Android network security config (T019), and new unit/widget tests (T020–T021) can run in parallel.
- **Phase 4 (US2)**: `InactivityTimeoutController` (T026), `InactivityWarningDialog` (T027), and all 3 test files (T029–T031) can run in parallel once core interfaces are ready.
- **Phase 5 (US3)**: Android manifest backup flag (T032), Android `FLAG_SECURE` (T033), iOS privacy overlay (T034), and `PIISanitizer` salt injection (T035) can all run in parallel.
- **Phase 6 (US4)**: iOS flavor xcconfigs (T041), `Makefile` updates (T042), and `.github/workflows/release.yml` (T043) can run in parallel with Android Gradle flavor/signing config (T039–T040).

---

## Parallel Example: User Story 1

```bash
# Run all HTTP repository fallback removals in parallel:
Task: "T007 [P] [US1] Remove _mockFallback & hardcoded resident UUID in lib/data/repositories/http_auth_repository.dart"
Task: "T008 [P] [US1] Remove _fallback in lib/data/repositories/http_resident_repository.dart"
Task: "T009 [P] [US1] Remove _fallback in lib/data/repositories/http_care_tasks_repository.dart"
Task: "T010 [P] [US1] Remove _fallback in lib/data/repositories/http_health_vitals_repository.dart"
Task: "T011 [P] [US1] Remove _fallback in lib/data/repositories/http_meal_repository.dart"
Task: "T012 [P] [US1] Remove _fallback in lib/data/repositories/http_memory_repository.dart"
Task: "T013 [P] [US1] Remove _fallback in lib/data/repositories/http_mood_repository.dart"
Task: "T014 [P] [US1] Remove _fallback in lib/data/repositories/http_montessori_repository.dart"
Task: "T015 [P] [US1] Remove _fallback in lib/data/repositories/http_ai_assistant_repository.dart"
```

---

## Implementation Strategy

### MVP First (User Story 1)
1. Complete Phase 1 (Setup) and Phase 2 (Foundational).
2. Complete Phase 3 (User Story 1) — eliminates all auth bypasses, silent mock fallbacks, cleartext release traffic, and exposed debug screens.
3. Validate with `flutter analyze` and US1 unit/widget tests.

### Incremental Delivery
1. **Increment 1 (MVP)**: Setup + Foundational + US1 (Auth & Network Fail-Closed Hardening).
2. **Increment 2**: US2 (Keychain/Keystore Session Persistence, 401 Refresh Coalescing, Logout Revocation & 15-Minute Inactivity Timeout).
3. **Increment 3**: US3 (PHI Platform Hardening — Android `allowBackup=false`, `FLAG_SECURE`, iOS App-Switcher Curtain & Production Telemetry).
4. **Increment 4**: US4 (Store Identity `com.kubocare.app`, `dev`/`uat`/`prod` Flavors, Release Signing, Obfuscation & GitHub Actions Release CI/CD).
5. **Final Gate**: Phase 7 Polish (`debugPrint` guards, full `flutter analyze` & `flutter test`, zero `com.example.*` verification).
