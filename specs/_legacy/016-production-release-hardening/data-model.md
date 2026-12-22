# Data Model: Production Security Hardening & Store Release Readiness

**Feature**: `016-production-release-hardening`  
**Date**: 2026-12-21

## 1. AuthSessionTokens & PersistedSession

Stored securely via `SecureTokenStorage` (`flutter_secure_storage`, backed by iOS Keychain / Android Keystore).

| Field | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `accessToken` | `String` | Non-empty JWT/bearer string | Short-lived bearer token attached to `Authorization: Bearer <token>` |
| `refreshToken` | `String?` | Optional (nullable for access-only backends) | Long-lived token used exclusively for `POST /auth/refresh` and `POST /auth/logout` |
| `institutionId` | `String?` | Optional UUID from backend user/session | Sent as `X-Institution-ID` only when non-null; never defaults to a hardcoded fixture UUID |
| `userProfileJson` | `String` | Valid JSON serialized `UserProfile` | Cached authenticated user metadata restored alongside tokens on cold start |
| `lastActivityEpochMs` | `int` | Unix epoch milliseconds | Last recorded user interaction timestamp for background-resume inactivity checks |

### State Transitions

```text
Unauthenticated
  --[loginWithCredentials / finalizeCaregiverSignUp succeeds]--> Authenticated (tokens persisted in SecureTokenStorage)
Authenticated
  --[API 401 + refreshToken present]--> Refreshing (single coalesced Future)
Refreshing
  --[POST /auth/refresh 200]--> Authenticated (new tokens persisted, original request retried once)
Refreshing
  --[401 / 404 / 501 / error]--> Unauthenticated (SecureTokenStorage wiped, redirect to `/`, session-expired notice)
Authenticated
  --[inactivity >= timeout - 60s in foreground]--> InactivityWarning (60s countdown dialog)
InactivityWarning
  --[user taps "Stay Signed In"]--> Authenticated (timer reset)
InactivityWarning
  --[countdown expires]--> Unauthenticated (SecureTokenStorage wiped, redirect to `/`, inactivity notice)
Authenticated
  --[app resumes after background >= timeout]--> Unauthenticated (immediate wipe + redirect to `/`)
Authenticated
  --[explicit Sign Out]--> Revoking (best-effort POST /auth/logout) --> Unauthenticated (unconditional local wipe + redirect to `/`)
Authenticated (debug only)
  --[ServerSettings base URL changed]--> Unauthenticated (immediate token wipe before any request to new host)
```

## 2. Hardened `AppConfig`

Replaces unused `geminiApiKey` with production security and telemetry configuration fields.

| Field | Type | Default (Debug) | Default (Release) | Validation Rule |
| :--- | :--- | :--- | :--- | :--- |
| `environment` | `AppEnvironment` | `local` | `production` | Parsed from `ENVIRONMENT` (`dev`/`uat`/`prod`) |
| `apiBaseUrl` | `String` | Platform localhost (`127.0.0.1`/`localhost`) | Must be `https://` | Non-debug environments MUST reject non-`https://` URLs |
| `customBaseUrl` | `String?` | Persisted Hive override if set | Always `null` (ignored in release) | Stripped/ignored when `!isDevToolsEnabled` |
| `useMockData` | `bool` | `true` (overridable via `--dart-define`) | `false` (enforced `false` in release) | Never falls back to mock when `false` |
| `allowDevTools` | `bool` | `true` (`ALLOW_DEV_TOOLS`) | `false` (`kDebugMode && allowDevTools`) | Controls `DemoLoginScreen` and `ServerSettingsModal` visibility & routing |
| `telemetryIngestionUrl` | `String` | Empty or `--dart-define` | `--dart-define=TELEMETRY_INGESTION_URL` | Release requires `https://`; if empty/invalid in release, dispatcher stays disabled |
| `telemetryAppKey` | `String` | Empty or `--dart-define` | `--dart-define=TELEMETRY_APP_KEY` | Never defaults to `dev-telemetry-app-key` in release |
| `telemetryPrivacySalt` | `String` | Dev salt or `--dart-define` | `--dart-define=TELEMETRY_PRIVACY_SALT` | Passed to `PIISanitizer` for HMAC-SHA256 pseudonymization |
| `inactivityTimeoutMinutes` | `int` | `15` (`INACTIVITY_TIMEOUT_MINUTES`) | `15` | Must be `>= 1` (clamped if invalid) |

## 3. Bounded Telemetry Staging Queue

Managed inside `TelemetryService`.

| Property | Type | Constraint | Description |
| :--- | :--- | :--- | :--- |
| `_stagedEvents` | `List<TelemetryEvent>` | `length <= maxStagedEvents` (default `500`) | In-memory staging list with FIFO ring eviction (`removeAt(0)` when full) |
| `buffer` | `BoundedRingBuffer` | Existing `5 MB` cap | Persistent/batched delivery buffer |

## 4. Build Flavor Matrix

| Flavor | Android `applicationId` | iOS `PRODUCT_BUNDLE_IDENTIFIER` | Display Name | Default `ENVIRONMENT` | Cleartext Allowed? |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `dev` | `com.kubocare.app.dev` | `com.kubocare.app.dev` | `Kubo Care Dev` | `dev` | Debug builds only (loopback) |
| `uat` | `com.kubocare.app.uat` | `com.kubocare.app.uat` | `Kubo Care UAT` | `uat` | Never (`https://` only) |
| `prod` | `com.kubocare.app` | `com.kubocare.app` | `Kubo Care` | `prod` | Never (`https://` only) |
