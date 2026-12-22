# Implementation Plan: Production Security Hardening & Store Release Readiness

**Branch**: `016-production-release-hardening` | **Date**: 2026-12-21 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification from `/specs/016-production-release-hardening/spec.md`

## Summary

Harden `elderly-mobile` (Kubo Care) for HIPAA-aligned production security and App Store / Google Play release readiness across three pillars:

1. **Auth & Network Security + Secure Session Lifecycle**: Eliminate all silent `Mock*Repository` catch-fallbacks in the 9 `http_*_repository.dart` implementations when `useMockData == false`; enforce HTTPS-only transport globally in release builds (Android `usesCleartextTraffic="false"` + debug-only loopback `network_security_config.xml`, iOS ATS, and Dart `https://` validation for non-debug environments); lock `DemoLoginScreen` and `ServerSettingsModal` behind `kDebugMode && AppConfig.allowDevTools` with `/` defaulting to `LoginScreen`; clear auth tokens on debug base URL changes; remove `GEMINI_API_KEY`, hardcoded resident UUID, and hardcoded institution UUID defaults; persist tokens via `flutter_secure_storage` (Keychain/Keystore); wire coalesced `401` token refresh & auto-logout in `ApiClient`; call `/auth/logout` on sign-out; and enforce a 15-minute caregiver inactivity timeout with a 60-second foreground warning prompt.
2. **PHI Platform Hardening & Production Telemetry**: Disable Android backups (`allowBackup="false"`), enforce Android `FLAG_SECURE` in `MainActivity.kt` (release builds) and iOS task-switcher privacy overlay in `SceneDelegate.swift`/`AppDelegate.swift`; inject production `ingestionUrl`, `appKey`, `authTokenProvider`, and HMAC `privacySalt` via `--dart-define` into `TelemetryService.initialize()`; chain `PlatformDispatcher.instance.onError` in `lib/main.dart` so `CrashInterceptor` captures async crashes; cap `_stagedEvents` at 500 with ring eviction; and guard all unguarded `debugPrint` calls with `kDebugMode`.
3. **Store Release & CI/CD Readiness**: Migrate placeholder `com.example.elderly_mobile` identifiers to `com.kubocare.app` (`Kubo Care`) across Android and iOS; configure `dev`/`uat`/`prod` build flavors; configure Android `signingConfigs.release` reading CI environment secrets; update `Makefile` release targets to build obfuscated `.aab` and `.ipa` artifacts with `--obfuscate --split-debug-info=build/symbols --dart-define=USE_MOCK_DATA=false`; and add `.github/workflows/release.yml`.

## Technical Context

**Language/Version**: Dart `^3.11.4` (Flutter stable), Kotlin (JVM 17 / Android Gradle KTS), Swift (iOS UIKit / SceneDelegate)  
**Primary Dependencies**: `flutter_riverpod`, `go_router`, `http`, `hive_flutter`, `crypto`, `flutter_secure_storage` (new, hardware-backed Keychain/Keystore persistence)  
**Storage**: `flutter_secure_storage` (iOS Keychain / Android Keystore) for auth tokens & session state; `hive_flutter` for debug-only custom URL preference & non-sensitive local settings  
**Testing**: `flutter_test` (unit, widget, and platform tests) + `flutter analyze`; zero external network dependencies in automated test suite  
**Target Platform**: Android (Google Play `.aab`, API 21+) & iOS (Apple App Store `.ipa`, iOS 13+)  
**Project Type**: Cross-platform Flutter mobile application (`elderly-mobile`)  
**Performance Goals**: Token refresh coalescing adds at most 1 round-trip on expiry; automatic 401/sign-out redirect completes in `< 1s`; telemetry staging ring eviction is `O(1)` amortized and never exceeds 500 entries in memory  
**Constraints**: Zero mock fallbacks in live mode; 100% HTTPS in release; zero secrets or keystores committed to Git; zero `com.example.*` identifiers; backward-compatible with access-only and access+refresh backend responses  
**Scale/Scope**: 9 HTTP repositories, core network/config/router/security/telemetry infrastructure, Android & iOS native entrypoints/build configs, `Makefile`, and GitHub Actions CI/CD workflows

## Constitution Check

*GATE: Evaluated pre-design and post-design against `.specify/memory/constitution.md`.*

| Principle / Constraint | Status | Assessment |
| :--- | :--- | :--- |
| **I. Self-Contained Feature Architecture** | PASS | New security primitives (`SecureTokenStorage`, `InactivityTimeoutController`) live cleanly under `lib/core/security/`; repositories remain under `lib/data/repositories/`; widgets still access data exclusively via Riverpod providers. |
| **II. Microservice Pluggability** | PASS | `Mock*Repository` and `Http*Repository` remain pluggable via Riverpod providers (`appConfigProvider.useMockData`). Removing silent `catch` fallbacks *inside* `Http*Repository` strengthens separation of concerns and eliminates auth/PHI bypass. |
| **III. Test-First & Platform Coverage** | PASS | All new security, session, 401 refresh coalescing, inactivity timeout, URL validation, and telemetry queue behaviors will be covered by offline `flutter_test` unit and widget tests using injectable fakes (`InMemorySecureTokenStorage`, mock `http.Client`). |
| **IV. Environment-Aware Configuration** | PASS | All URLs, dev-tool flags, inactivity timeout, and telemetry settings are managed centrally in `AppConfig` via `--dart-define`, with runtime custom base URL overrides strictly confined to debug builds (`kDebugMode && allowDevTools`). |
| **Accessibility & Touch Targets** | PASS | Inactivity warning dialog ("Stay Signed In" / "Sign Out") and live-mode network error states will use `>= 48x48dp` touch targets and the `#F2FAF5` palette. |
| **Minimal Dependencies** | JUSTIFIED | Adds only 1 focused security package (`flutter_secure_storage`) required by FR-007 for OS Keychain/Keystore encryption; documented in Complexity Tracking below. |
| **Open Feature Spec Synchronization** | PASS | `spec.md` was synchronized in lockstep with `/speckit.plan` overrides (`com.kubocare.app`, hardcoded UUID removal, `debugPrint` guards). |

## Project Structure

### Documentation (this feature)

```text
specs/016-production-release-hardening/
├── plan.md                              # This file
├── research.md                          # Phase 0 architectural & security decisions
├── data-model.md                        # Phase 1 session, config, queue & flavor models
├── quickstart.md                        # Phase 1 dev, verification & release build guide
├── contracts/
│   ├── auth-session-contract.md         # Login, refresh, logout & live-mode error contracts
│   └── build-release-contract.md        # --dart-define, flavor matrix & CI/CD secrets contract
└── tasks.md                             # Phase 2 output (/speckit.tasks)
```

### Source Code (repository root)

```text
pubspec.yaml                                         # Add flutter_secure_storage
Makefile                                             # Add flavor/obfuscated build-aab & build-ipa targets
.github/workflows/
├── test.yml                                         # Existing PR/push analyze & test workflow
└── release.yml                                      # NEW: Automated verify + signed Android (.aab) & iOS (.ipa) release

lib/
├── main.dart                                        # Build-time TelemetryService init, chained PlatformDispatcher.onError, InactivityTimeoutGate
├── core/
│   ├── config/
│   │   └── app_config.dart                          # Remove geminiApiKey; add allowDevTools, telemetry*, inactivityTimeoutMinutes; enforce https://
│   ├── network/
│   │   └── api_client.dart                          # Clear tokens on base URL change; remove hardcoded institution UUID; 401 refresh/auto-logout interceptor
│   ├── router/
│   │   └── app_router.dart                          # `/` -> LoginScreen; gate DemoLoginScreen behind kDebugMode && allowDevTools
│   ├── security/
│   │   ├── secure_token_storage.dart                # NEW: Keychain/Keystore token & session persistence + testable interface
│   │   └── inactivity_timeout_controller.dart       # NEW: 15m inactivity timer + 60s foreground warning + background resume expiry
│   └── telemetry/
│       ├── telemetry_service.dart                   # Remove localhost/dev-key defaults in release; pass privacySalt; cap _stagedEvents at 500
│       └── privacy/pii_sanitizer.dart               # Accept injected build-time HMAC privacySalt
├── data/repositories/
│   ├── auth_repository.dart                         # Add refresh/logout/session contract methods
│   ├── http_auth_repository.dart                    # Remove _mockFallback & hardcoded resident UUID; persist tokens; call /auth/logout & /auth/refresh
│   ├── http_resident_repository.dart                # Remove _fallback; throw typed ApiException
│   ├── http_care_tasks_repository.dart              # Remove _fallback; throw typed ApiException
│   ├── http_health_vitals_repository.dart           # Remove _fallback & hardcoded template UUID if mock-only; throw typed ApiException
│   ├── http_meal_repository.dart                    # Remove _fallback; throw typed ApiException
│   ├── http_memory_repository.dart                  # Remove _fallback; throw typed ApiException
│   ├── http_mood_repository.dart                    # Remove _fallback; throw typed ApiException
│   ├── http_montessori_repository.dart              # Remove _fallback; throw typed ApiException
│   ├── http_ai_assistant_repository.dart            # Remove _fallback; throw typed ApiException
│   └── mock_ai_assistant_repository.dart            # Remove geminiApiKey reference
└── presentation/
    ├── auth/
    │   ├── auth_provider.dart                       # Hydrate SecureTokenStorage on boot; wire 401 auto-logout & inactivity logout; server logout
    │   └── login_screen.dart                        # Hide ServerSettings & DemoLogin links when !isDevToolsEnabled; surface network errors
    └── shared/
        ├── resident_header.dart                     # Hide ServerSettings trigger when !isDevToolsEnabled
        └── inactivity_warning_dialog.dart           # NEW: 60-second countdown dialog with "Stay Signed In" & "Sign Out"

android/app/
├── build.gradle.kts                                 # namespace/applicationId com.kubocare.app; dev/uat/prod flavors; signingConfigs.release from CI env
└── src/
    ├── main/
    │   ├── AndroidManifest.xml                      # usesCleartextTraffic="false", allowBackup="false", android:label="@string/app_name"
    │   └── kotlin/com/kubocare/app/MainActivity.kt  # Moved package; add FLAG_SECURE in release builds
    └── debug/
        ├── AndroidManifest.xml                      # Reference debug network_security_config
        └── res/xml/network_security_config.xml      # Permit cleartext only for 10.0.2.2, 127.0.0.1, localhost

ios/
├── Flutter/
│   ├── Dev.xcconfig                                 # NEW: com.kubocare.app.dev / Kubo Care Dev
│   ├── Uat.xcconfig                                 # NEW: com.kubocare.app.uat / Kubo Care UAT
│   └── Prod.xcconfig                                # NEW: com.kubocare.app / Kubo Care
└── Runner/
    ├── Info.plist                                   # CFBundleDisplayName = $(APP_DISPLAY_NAME); strict ATS
    ├── SceneDelegate.swift                          # App-switcher privacy blur overlay (willResignActive / didBecomeActive)
    └── AppDelegate.swift                            # Fallback privacy overlay hooks
    (+ ios/Runner.xcodeproj/project.pbxproj updated for com.kubocare.app & dev/uat/prod build configurations/schemes)

test/
├── unit/
│   ├── auth_hardening_test.dart                     # NEW: Zero mock fallback, 401 refresh coalescing, logout revocation, token wipe on URL change
│   ├── secure_token_storage_test.dart               # NEW: Token persistence, restore, and wipe tests
│   ├── inactivity_timeout_test.dart                 # NEW: Foreground 60s warning, stay-signed-in reset, background resume expiry
│   ├── app_config_security_test.dart                # NEW: HTTPS enforcement, allowDevTools gating, no GEMINI_API_KEY
│   └── telemetry_hardening_test.dart                # NEW: Build-time config, async crash chaining, 500-event ring cap, HMAC salt
└── widget/
    └── release_surface_lockdown_test.dart           # NEW: `/` routes to LoginScreen, DemoLogin & ServerSettings hidden when devTools disabled
```

**Structure Decision**: Single cross-platform Flutter project preserving the established `lib/core`, `lib/domain`, `lib/data`, `lib/presentation`, `android/`, `ios/`, and `test/` layout while introducing `lib/core/security/` for reusable session storage and inactivity protection.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
| :--- | :--- | :--- |
| Add `flutter_secure_storage` dependency (Constitution: "Keep dependencies minimal") | FR-007 requires hardware-backed iOS Keychain and Android Keystore encryption for persisted access/refresh tokens. | Existing `hive_flutter` stores boxes unencrypted on disk unless a manually managed encryption key is stored in Keychain/Keystore anyway; `flutter_secure_storage` is the standard, minimal Flutter plugin for OS-backed credential storage. |
