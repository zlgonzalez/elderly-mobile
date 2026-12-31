# Feature Specification: Production Domain Wiring & Deep-Link Alignment (`kubonorth.com`)

**Feature Branch**: `018-cloudflare-prod-deploy`  
**Created**: 2026-12-30  
**Status**: Draft  
**Input**: Companion specification to `elderly-microservices/specs/018-cloudflare-prod-deploy/spec.md` for `elderly-mobile` (wiring the `prod` flavor and Production environment preset to `https://api.kubonorth.com/api/v1` and aligning iOS Universal Links / Android App Links to `app.kubonorth.com`).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Production mobile builds connect to `https://api.kubonorth.com/api/v1` by default (Priority: P1)

When the `prod` flavor of Kubo Care is built or launched in production mode, it targets `https://api.kubonorth.com/api/v1` over HTTPS with mock mode disabled and developer tools unreachable, so caregivers and family members connect directly to the Cloudflare-fronted production backend without any manual configuration.

**Why this priority**: Production store builds must point to the real `kubonorth.com` API endpoint rather than placeholder `kubocare.com` URLs.

**Independent Test**: Run unit tests verifying `AppConfig` production preset and `prod` build defaults resolve to `https://api.kubonorth.com/api/v1`, enforce `https://`, and keep `useMockData = false` and `allowDevTools = false`.

**Acceptance Scenarios**:

1. **Given** the Production environment preset or `prod` flavor defaults, **When** `AppConfig` resolves its API base URL, **Then** it returns `https://api.kubonorth.com/api/v1` with `useMockData = false`.
2. **Given** a release build with non-HTTPS `API_BASE_URL`, **When** configuration is validated, **Then** it fails closed and refuses cleartext HTTP.

---

### User Story 2 - Email verification and caregiver-access links on `app.kubonorth.com` open directly inside the mobile app (Priority: P1)

When a caregiver taps their sign-up verification link (`https://app.kubonorth.com/signup/finalize?email=...`) or a family member taps a caregiver-access request email link (`https://app.kubonorth.com/caregiver-requests/<id>`), iOS Universal Links and Android App Links open the Kubo Care app directly to the matching GoRouter screen (preserving post-login redirect when unauthenticated).

**Why this priority**: Both caregiver onboarding and family approval flows rely on email deep links hosted on `app.kubonorth.com` via Cloudflare Pages (`/.well-known/apple-app-site-association` and `/.well-known/assetlinks.json`).

**Independent Test**: Inspect iOS Associated Domains entitlements and Android `AndroidManifest.xml` intent filters (`android:autoVerify="true"`), and run router unit/widget tests verifying `https://app.kubonorth.com/signup/finalize?email=...` and `https://app.kubonorth.com/caregiver-requests/<id>` route to the expected screens.

**Acceptance Scenarios**:

1. **Given** the iOS app entitlements for production, **When** inspected, **Then** `com.apple.developer.associated-domains` includes `applinks:app.kubonorth.com`.
2. **Given** the Android manifest for production, **When** inspected, **Then** an `ACTION_VIEW` intent filter with `android:autoVerify="true"` matches `https://app.kubonorth.com` for `/signup/finalize` and `/caregiver-requests/`.
3. **Given** an incoming deep link to `https://app.kubonorth.com/caregiver-requests/req-123` while signed out, **When** the user signs in, **Then** GoRouter redirects them directly to `/caregiver-requests/req-123`.

---

### Edge Cases

- Custom `API_BASE_URL` provided via `--dart-define` in UAT or local dev builds continues to override the default preset cleanly.
- Deep links with query parameters (`?email=user%40example.com`) preserve URL-encoded values without truncation.
- Existing `dev` and `uat` flavors continue to build and pass all unit/widget tests unchanged.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `elderly-mobile` Production preset and `prod` build defaults (`AppConfig`, `Makefile`, release workflow defaults) MUST use `https://api.kubonorth.com/api/v1` over HTTPS with `useMockData = false`.
- **FR-002**: Android `AndroidManifest.xml` MUST declare verified HTTPS App Links (`android:autoVerify="true"`) for host `app.kubonorth.com` covering `/signup/finalize` and `/caregiver-requests` paths.
- **FR-003**: iOS entitlements MUST declare Associated Domains `applinks:app.kubonorth.com` matching the Cloudflare Pages `/.well-known/apple-app-site-association` configuration.
- **FR-004**: Existing `flutter analyze` and `flutter test` suites MUST pass with zero regressions, plus new tests verifying `api.kubonorth.com` production config and `app.kubonorth.com` deep-link handling.

### Key Entities

- **Production Environment Preset**: Immutable `AppConfig` target (`https://api.kubonorth.com/api/v1`, HTTPS-only, `allowDevTools = false`).
- **App Link / Universal Link Contract**: Platform manifest/entitlement binding between `https://app.kubonorth.com` and GoRouter routes `/signup/finalize` and `/caregiver-requests/:id`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of production configuration checks resolve to `https://api.kubonorth.com/api/v1` with zero references to placeholder production domains in runtime defaults.
- **SC-002**: iOS Associated Domains and Android App Links configurations match the Cloudflare Pages `.well-known` host (`app.kubonorth.com`) and pass automated config/router tests.
- **SC-003**: `flutter analyze` reports 0 issues and 100% of `flutter test` suites pass.

## Assumptions

- `app.kubonorth.com` `.well-known/apple-app-site-association` and `.well-known/assetlinks.json` are deployed by `elderly-microservices/scripts/deploy/setup_cloudflare.sh` onto Cloudflare Pages.
- Apple Team ID and Android release SHA-256 signing fingerprint are injected via environment variables when deploying `.well-known` files.
