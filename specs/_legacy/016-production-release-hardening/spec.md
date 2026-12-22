# Feature Specification: Production Security Hardening & Store Release Readiness

**Feature Branch**: `016-production-release-hardening`  
**Created**: 2026-12-21  
**Status**: Draft  
**Input**: User description: "Harden elderly-mobile and complete App Store and Google Play production release readiness."

## Clarifications

### Session 2026-12-21

- Q: Production reverse-DNS application/bundle identifier and user-facing display name? → A: Updated in `/speckit.plan` to Prod ID `com.kubocare.app` (with `.dev` / `.uat` suffixes) and display name `Kubo Care` (`Kubo Care Dev` / `Kubo Care UAT`).
- Q: How should the mobile client handle token refresh and server-side logout revocation relative to the backend auth API? → A: Support both access+refresh token pairs and access-only responses gracefully: call refresh/logout endpoints when a refresh token is present, and fall back to immediate local logout on `401` or `404`/`501`.
- Q: Which screens should enforce screenshot/screen-recording blocking (Android) and OS task-switcher preview obscuring (Android and iOS)? → A: App-wide at all times in release builds (and obscured whenever backgrounded), with optional relaxation in debug builds for developer screenshots.
- Q: How should the caregiver inactivity session timeout behave when a caregiver leaves the app idle? → A: 15-minute timeout with a 60-second warning prompt ("Stay Signed In") in the foreground; immediate logout on resume if backgrounded past 15 minutes.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Fail-Closed Authentication & Encrypted Production Networking (Priority: P1)

As a caregiver or family member signing into the Kubo Care mobile app in production, I expect my authentication and resident clinical records to communicate strictly over encrypted HTTPS connections with the real backend, never silently falling back to fake demo data or bypassing sign-in when the network is unavailable.

**Why this priority**: Authentication bypass via silent mock fallbacks and unencrypted cleartext network traffic are critical security and clinical safety blockers that prevent regulatory compliance and store release.

**Independent Test**: Can be fully tested by launching a release build configured for live backend mode while the backend is unreachable or returns invalid credentials, verifying that sign-in fails closed with a clear error message, no synthetic resident data is rendered, no demo login or server-settings UI is reachable, and any non-HTTPS non-debug URL is rejected.

**Acceptance Scenarios**:

1. **Given** the application is running in live (non-mock) mode and the backend server is unreachable or times out, **When** a user attempts to sign in with credentials, **Then** the user remains unauthenticated and sees a clear connectivity error message rather than being signed into a mock account.
2. **Given** an authenticated user in live (non-mock) mode experiences a network failure while loading resident profiles, care tasks, vitals, meals, moods, memories, activities, or AI assistant responses, **When** the request fails, **Then** the application displays an error state with retry guidance and NEVER displays synthetic/placeholder clinical fixtures.
3. **Given** the application is built as a release build, **When** the user launches the app for the first time (unauthenticated), **Then** the credential Sign-In screen is presented as the default entry screen, and neither the Demo Login screen nor the Server Settings configuration modal is visible or reachable by direct navigation.
4. **Given** the application is running in a non-debug environment (UAT or Production), **When** an environment URL is evaluated, **Then** only `https://` endpoints are permitted and any unencrypted `http://` traffic is blocked at both application and platform network-security layers.
5. **Given** a developer is using a debug build with an active authenticated session, **When** they change the configured server base URL in Server Settings, **Then** all active authentication tokens and session state are cleared immediately before any request is sent to the new server.

---

### User Story 2 - Secure Persistent Caregiver Sessions & Automatic Session Protection (Priority: P1)

As a caregiver using the app across shifts on a mobile device, I want my session credentials stored securely on the device, refreshed seamlessly while I am actively working, revoked on the server when I sign out, and automatically locked out if my authorization expires or I leave the device unattended.

**Why this priority**: Protecting session tokens in platform hardware-backed secure storage and enforcing automatic sign-out on unauthorized responses or caregiver inactivity directly prevents unauthorized access to Protected Health Information (PHI) on shared or lost devices.

**Independent Test**: Can be fully tested by signing in, restarting the app to confirm secure session persistence, simulating an expired access token to verify transparent refresh, simulating a rejected/401 session to confirm automatic sign-out, leaving the app idle past the inactivity threshold to confirm automatic timeout logout, and tapping Sign Out to confirm server-side revocation and local credential wipe.

**Acceptance Scenarios**:

1. **Given** a caregiver signs in successfully, **When** the application is terminated and relaunched before the session expires, **Then** the caregiver's credentials are restored from platform-native secure storage (Keychain on iOS, Keystore on Android) and they remain authenticated without re-entering their password.
2. **Given** an authenticated caregiver whose short-lived access token has expired while their refresh token remains valid, **When** the app issues an authenticated request, **Then** the app transparently refreshes the token pair, updates secure storage, and completes the request without interrupting the caregiver's workflow.
3. **Given** an authenticated caregiver whose session is invalidated on the server (access token expired and refresh rejected, or server returns `401 Unauthorized`), **When** any API request receives an unauthorized response that cannot be refreshed, **Then** all local tokens and session state are immediately cleared and the caregiver is redirected to the Sign-In screen with a clear session-expired notice.
4. **Given** an authenticated caregiver taps Sign Out, **When** sign-out executes, **Then** the application invokes server-side token revocation, wipes all stored local tokens and cached session identity regardless of network outcome, and redirects to the Sign-In screen.
5. **Given** an authenticated caregiver leaves the app unattended in the foreground with no user interaction for 14 minutes, **When** the 60-second pre-timeout warning prompt appears and the caregiver does not tap "Stay Signed In" before 15 minutes elapse (or if the app was backgrounded past 15 minutes and resumed), **Then** the session is automatically terminated, local tokens are cleared, and the Sign-In screen is shown with an inactivity notice.

---

### User Story 3 - PHI Platform Hardening & Production Telemetry Safety (Priority: P2)

As a healthcare compliance officer and platform operator, I need resident health information protected against OS-level data leaks (cloud/USB backups, screenshots, task-switcher previews), unused AI credential slots removed, and production telemetry/crash reporting reliably configured with bounded memory usage and environment-specific privacy salts.

**Why this priority**: Healthcare mobile apps must prevent passive PHI leakage through OS snapshots and device backups while ensuring production crash and telemetry pipelines operate safely without localhost defaults, dropped crash reports, or memory exhaustion.

**Independent Test**: Can be fully tested by inspecting platform backup and screen-protection behaviors on Android and iOS, verifying no unused client-side AI API key configuration remains, launching with build-time telemetry configuration (and without it in release mode to confirm safe no-op), triggering an uncaught asynchronous exception to verify capture, and flooding the staging queue while offline to verify strict memory bounding.

**Acceptance Scenarios**:

1. **Given** the Android application is installed on a device, **When** system cloud backup or local device transfer/backup runs, **Then** application data and cached clinical records are excluded from backups.
2. **Given** an authenticated caregiver is viewing sensitive clinical or resident screens, **When** the user attempts to take a screenshot on Android, **Then** screenshot and screen-recording capture is blocked by the operating system.
3. **Given** an authenticated caregiver backgrounds the application or opens the OS task switcher on Android or iOS, **When** the app preview snapshot is displayed in the recent-apps switcher, **Then** sensitive clinical content is obscured/hidden rather than exposing resident health data.
4. **Given** a release build is configured with production build-time telemetry endpoint, application key, and privacy pseudonymization salt, **When** telemetry events are sanitized and dispatched, **Then** events are sent exclusively to the configured production endpoint with the build-time key and pseudonymized using the build-time salt—never falling back to local loopback addresses or development placeholder keys.
5. **Given** an uncaught asynchronous error occurs anywhere in the application lifecycle, **When** the global error handler executes, **Then** the error and stack trace are reliably captured and recorded by the crash reporting pipeline without being silently dropped.
6. **Given** the device is offline or the telemetry collector is unreachable for an extended period while the user continues using the app, **When** telemetry events accumulate in the in-memory staging queue, **Then** the staging queue enforces a strict upper capacity bound by evicting oldest/lowest-priority entries so memory usage remains bounded and the app never crashes from memory exhaustion.

---

### User Story 4 - App Store & Google Play Build Flavors, Signing & Automated Release CI/CD (Priority: P2)

As a release engineer, I want production reverse-DNS application identifiers, distinct `dev`, `uat`, and `prod` build flavors, secure Android and iOS release signing, release binary obfuscation with split debug symbols, and automated CI/CD workflows so the team can reliably build, verify, and ship signed store-ready artifacts for both Google Play and the Apple App Store.

**Why this priority**: Store submission is impossible with placeholder `com.example.*` identifiers, unsigned artifacts, or manual ad-hoc builds; repeatable automated pipelines ensure every release is tested, obfuscated, and properly signed.

**Independent Test**: Can be fully tested by verifying each build flavor (`dev`, `uat`, `prod`) resolves its distinct reverse-DNS application ID, display name, and environment configuration, running automated CI verification checks (static analysis and test suite), and producing signed, obfuscated Android App Bundle and iOS release package artifacts with separate debug symbol files.

**Acceptance Scenarios**:

1. **Given** the mobile project is configured for store release, **When** inspecting Android and iOS project metadata across all flavors, **Then** zero placeholder `com.example.*` identifiers remain and production uses a valid reverse-DNS identifier and production user-facing app name.
2. **Given** a developer or CI pipeline builds `dev`, `uat`, and `prod` flavors, **When** installed on the same test device, **Then** all three flavors have distinct application/bundle identifiers and display names so they can coexist side-by-side without overwriting each other and connect to their respective environments.
3. **Given** a release build is triggered for Android or iOS with valid signing credentials provided via secure environment/CI secrets, **When** the build completes, **Then** it produces a store-ready signed Android App Bundle or signed iOS release package with code obfuscation enabled and split debug symbols exported as separate artifacts for crash symbolication.
4. **Given** a developer opens a pull request or pushes to the main branch, **When** the automated CI workflow runs, **Then** static analysis and automated tests execute automatically and block merging if any check fails.
5. **Given** a release tag or manual release workflow dispatch is triggered, **When** the automated release workflow runs, **Then** it validates tests, builds obfuscated and signed release artifacts for Android and iOS, and attaches/archives the build artifacts and split debug symbols without storing any signing keys or secrets in the repository.

---

### Edge Cases

- **Simultaneous 401 responses**: When multiple concurrent API requests fail with `401 Unauthorized` due to an expired access token, the system MUST coalesce the refresh into a single token-refresh request rather than issuing parallel refresh calls that could trigger refresh-token replay revocation.
- **Offline sign-out**: When a caregiver taps Sign Out while the device has no network connectivity, server-side revocation fails gracefully without blocking sign-out; local tokens and cached session state MUST still be wiped immediately and the user redirected to Sign-In.
- **Inactivity timeout while backgrounded**: If the caregiver backgrounds the app for longer than the inactivity timeout (e.g., 20 minutes) and then resumes the app, the session MUST expire immediately upon resume before any cached resident PHI is interactive.
- **Missing telemetry build-time configuration in release**: If a release build is compiled without a production telemetry endpoint or application key, telemetry dispatch MUST disable itself safely rather than falling back to `127.0.0.1` or a development placeholder key.
- **Debug-only local development preservation**: Developers running debug builds locally MUST still be able to connect to local loopback servers (`localhost` / `10.0.2.2`), access Demo Login and Server Settings, and switch environments—without weakening release builds.
- **Missing release signing secrets in local/PR builds**: Pull request CI builds and local developer builds MUST succeed cleanly (running analysis, tests, and unsigned verification builds) without requiring production signing secrets, while release signing workflows fail explicitly with a clear message if required signing secrets are missing.
- **App switcher overlay on authentication screens**: Obscuring the app preview in the OS task switcher MUST not leave a permanently stuck privacy curtain when the user returns to the foreground or dismisses system biometric/permission dialogs.

## Requirements *(mandatory)*

### Functional Requirements

#### Authentication Hardening & Network Security

- **FR-001 (No Silent Mock Fallbacks in Live Mode)**: When the application is configured for live backend mode (mock mode disabled), ALL authentication and data domains (auth, residents, care tasks, regimens, vitals, meals, foods, moods, memories, activities, AI assistant) MUST strictly use live backend responses and MUST NEVER fall back to mock authentication or synthetic clinical fixtures on network error, timeout, or server failure.
- **FR-002 (HTTPS-Only Release Enforcement)**: Release builds MUST enforce HTTPS-only network communication globally at the platform level (disallowing cleartext HTTP traffic on Android and iOS). Unencrypted loopback cleartext traffic MAY be permitted only in debug builds for local development.
- **FR-003 (Environment URL Scheme Validation)**: All non-debug environment URLs (UAT/Staging and Production) MUST require the `https://` scheme; any `http://` or invalid URL configured for non-debug environments MUST be rejected.
- **FR-004 (Release Surface Lockdown)**: In release builds, the Demo Login screen and Server Settings modal MUST be completely hidden from all UI entry points and blocked from direct route/deep-link navigation.
- **FR-005 (Credential Sign-In as Default Root Entry)**: The credential-based Sign-In screen MUST serve as the default root route for unauthenticated users (with Demo Login reachable only in non-release/debug builds when explicitly navigated to).
- **FR-006 (Token Wipe on Debug Base URL Change)**: In debug builds where changing the API base URL via Server Settings is permitted, saving a new base URL MUST immediately clear all stored authentication tokens and active session state before any subsequent network request is made.
- **FR-007 (Hardware-Backed Secure Token Persistence)**: Authentication tokens (access token and refresh token) MUST be persisted in platform-native encrypted secure storage (iOS Keychain and Android Keystore-backed storage) and restored securely on app relaunch.
- **FR-008 (Automatic Token Refresh)**: When an access token expires and a refresh token is stored, the application MUST automatically request a fresh token pair using the stored refresh token, coalesce concurrent refresh attempts into a single request, persist the updated tokens securely, and retry the original request transparently. If no refresh token is present (access-only backend response) or the refresh endpoint returns `401`, `404`, or `501`, the application MUST fall back immediately to local logout (FR-010).
- **FR-009 (Server-Side Logout Revocation)**: Explicit user sign-out MUST attempt to revoke the active session/refresh token on the backend server (treating `404`, `501`, or offline network errors gracefully) and MUST always clear all locally persisted tokens and active user session state regardless of whether the revocation request succeeds or fails.
- **FR-010 (Automatic Logout on Unrecoverable 401)**: Whenever a backend request returns `401 Unauthorized` and token refresh is unavailable, unsupported (`404`/`501`), or fails, the application MUST immediately clear all local authentication tokens and session state, redirect the user to the Sign-In screen, and display a clear session-expired message.
- **FR-011 (Caregiver Inactivity Session Timeout)**: The application MUST track user interaction activity and enforce a configurable inactivity timeout (default: 15 minutes). In the foreground, the application MUST display a 60-second warning prompt with a "Stay Signed In" action prior to expiration; if the caregiver does not confirm before the timeout elapses—or immediately upon returning from background after the timeout has elapsed—the application MUST terminate the authenticated session, clear stored tokens, and navigate to the Sign-In screen with an inactivity notice.

#### PHI Platform Hardening & Production Telemetry

- **FR-012 (Disable Android Cloud & Device Backups)**: The Android application configuration MUST disable automatic cloud backup and local device/USB backup extraction so PHI and local app data cannot be backed up outside the app sandbox.
- **FR-013 (App-Wide Screenshot Blocking & Task-Switcher Privacy)**: In release builds, the application MUST enforce screenshot and screen-recording blocking app-wide on Android, and MUST obscure/hide app content in the OS task switcher / recent-apps preview app-wide whenever backgrounded on both Android and iOS, restoring the view cleanly upon returning to the foreground. Debug builds MAY relax screenshot blocking to allow developer diagnostics and screenshots.
- **FR-014 (Remove Unused Client-Side AI API Key)**: Any unused client-side third-party AI API key configuration MUST be completely removed from application configuration and build definitions so no secret can be embedded in distributed binaries.
- **FR-024 (Remove Hardcoded Production Entity Defaults)**: Hardcoded fallback resident identifiers and hardcoded default institution identifiers MUST be removed from live production code paths so tenant and resident context originates strictly from authenticated backend responses.
- **FR-025 (Suppress Diagnostic Console Logging in Release)**: All diagnostic console log outputs MUST be restricted to debug builds only so release builds emit zero diagnostic or PHI-adjacent logs to device consoles.
- **FR-015 (Build-Time Production Telemetry Configuration)**: Telemetry endpoint URL and telemetry application key MUST be injected via build-time environment configuration per flavor. Release builds MUST NEVER default to local loopback addresses (`127.0.0.1` / `localhost`) or development placeholder keys; if unconfigured in a release build, telemetry dispatch MUST remain safely disabled.
- **FR-016 (Reliable Asynchronous Crash Capture)**: The application's global error and asynchronous exception handling MUST reliably capture uncaught synchronous, framework, and asynchronous platform errors and forward them to the crash reporting pipeline without dropping or masking exceptions.
- **FR-017 (Bounded In-Memory Telemetry Staging Queue)**: The in-memory telemetry staging queue MUST enforce a strict maximum item capacity (default: 500 events), evicting oldest or lowest-priority events when full, so telemetry outages cannot cause unbounded memory growth.
- **FR-018 (Build-Time Telemetry Privacy Salt)**: The cryptographic HMAC salt used to pseudonymize user and caregiver identifiers in telemetry payloads MUST be injected via build-time environment configuration (rather than relying on a hardcoded static fallback in release builds).

#### Store Release & CI/CD Readiness

- **FR-019 (Production App Identity & Naming)**: All placeholder `com.example.*` application and bundle identifiers MUST be replaced across Android and iOS with the production reverse-DNS identifier `com.kubocare.app` and the user-facing display name `Kubo Care`.
- **FR-020 (Multi-Environment Build Flavors)**: The application MUST support three distinct build flavors—`dev` (`com.kubocare.app.dev`, display name `Kubo Care Dev`), `uat` (`com.kubocare.app.uat`, display name `Kubo Care UAT`), and `prod` (`com.kubocare.app`, display name `Kubo Care`)—each with isolated application/bundle identifiers, display names, and environment-specific backend and telemetry configurations so all three can be installed side-by-side on a device.
- **FR-021 (Android & iOS Release Signing)**: Release build configurations MUST support secure signing for store-ready Android App Bundles and iOS release packages via external environment/CI-injected signing credentials, ensuring zero keystores, certificates, provisioning profiles, or signing passwords are committed to source control.
- **FR-022 (Release Code Obfuscation & Split Debug Symbols)**: Release builds for both Android and iOS MUST enable code obfuscation and export split debug symbols to a dedicated output directory for crash report symbolication.
- **FR-023 (Automated Pull-Request Verification CI)**: Automated continuous integration workflows MUST run static analysis and the full automated test suite on every pull request and main-branch push, blocking merges when any check fails.
- **FR-026 (Automated Release Build & Packaging CD)**: An automated release workflow triggered by version tags or manual dispatch MUST validate tests, build obfuscated and signed Android and iOS release packages, and archive those packages alongside their split debug symbols without storing signing secrets in source control.

### Key Entities *(include if feature involves data)*

- **Authenticated Session**: Represents a caregiver or family member's active authorization state, consisting of an access token, refresh token, user identity/role metadata, last-activity timestamp, and session expiration status. Persisted securely in platform hardware-backed storage.
- **Build Environment Profile**: Represents a flavor-specific configuration (`dev`, `uat`, `prod`) defining the application identifier, display name, live/mock mode default, HTTPS-enforced API base URL, telemetry endpoint, telemetry application key, and telemetry privacy salt.
- **Telemetry Staging Entry**: Represents a sanitized, pseudonymized observability or crash event queued in memory prior to persistent ring-buffer storage and batched network dispatch, bounded by strict capacity and priority eviction rules.
- **Release Artifact Bundle**: Represents the store-ready distribution outputs produced by CI/CD for a release version, including the signed Android App Bundle, signed iOS package, and corresponding split debug symbol archives.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001 (Zero Auth Bypass & Fixture Leakage)**: 100% of simulated network failures, timeouts, and invalid-credential attempts in live mode keep unauthenticated users signed out and display error states with 0 occurrences of mock authentication or synthetic clinical data rendering.
- **SC-002 (100% Encrypted Production Transport)**: 100% of network requests in release builds use HTTPS (`https://`), and 100% of attempted cleartext HTTP connections or non-HTTPS non-debug environment configurations are blocked/rejected.
- **SC-003 (Zero Debug Surfaces in Release)**: 0 debug-only entry points (Demo Login screen, Server Settings modal) are visible or navigable in release builds.
- **SC-004 (Session Lifecycle Compliance)**: 100% of expired-token scenarios refresh transparently when a valid refresh token exists, 100% of unrecoverable `401` responses and sign-outs clear stored credentials within 1 second and redirect to Sign-In, and 100% of idle sessions terminate upon reaching the 15-minute inactivity threshold.
- **SC-005 (PHI Platform Protection)**: 100% of release Android builds disable OS backups and enforce app-wide screenshot blocking, and 100% of release Android and iOS builds obscure app content in the OS task switcher whenever backgrounded.
- **SC-006 (Telemetry Safety & Memory Bounding)**: 0 release builds emit telemetry to localhost or development placeholder keys, 100% of uncaught async exceptions are captured by the crash pipeline, and in-memory telemetry staging queue size never exceeds its configured cap under sustained offline load (e.g., 2,000+ consecutive events).
- **SC-007 (Store-Ready Automated Releases)**: 0 `com.example.*` identifiers remain in Android or iOS configurations, all 3 build flavors (`dev`, `uat`, `prod`) build cleanly, and automated CI/CD workflows verify 100% of pull requests and produce signed, obfuscated Android and iOS release packages with split debug symbols on release triggers.

## Assumptions

- **Inactivity Timeout Duration**: The default caregiver inactivity session timeout is 15 minutes, aligned with standard healthcare mobile security practices (HIPAA automatic logoff guidance), and can be overridden via build-time configuration for testing or organizational policy.
- **Backend Authentication Endpoints**: The mobile client integrates with backend token refresh and server-side logout revocation endpoints when available, while remaining backward-compatible with environments whose backend currently issues access-only tokens or has not yet deployed revocation endpoints.
- **In-Memory Telemetry Staging Cap**: The in-memory telemetry staging queue defaults to a maximum of 500 queued events prior to eviction, complementing the existing 5 MB persistent telemetry ring buffer.
- **CI/CD Signing Secrets**: Store signing assets (Android upload keystore/credentials and Apple distribution certificate/provisioning profile/store credentials) are provisioned as encrypted CI/CD environment secrets and never committed to source control.
- **Scope Boundary**: This specification covers mobile client security hardening, session lifecycle, PHI platform protections, telemetry productionization, flavor/signing setup, and CI/CD build/package pipelines. App Store Connect / Google Play Console metadata copy, store screenshots, and backend microservice implementation changes are outside the scope of this mobile repository change.
