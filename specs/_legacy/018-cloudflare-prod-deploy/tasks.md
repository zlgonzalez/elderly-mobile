# Tasks: Production Domain Wiring & Deep-Link Alignment (`kubonorth.com`)

**Input**: `specs/018-cloudflare-prod-deploy/spec.md`, `specs/018-cloudflare-prod-deploy/plan.md`

## Phase 1: Production API Endpoint Wiring (US1)

- [X] T001 [US1] Update Production and UAT API URL defaults in `lib/core/config/app_config.dart` to `https://api.kubonorth.com/api/v1` and `https://uat-api.kubonorth.com/api/v1` (FR-001)
- [X] T002 [P] [US1] Update default `PROD_API_BASE_URL` / `UAT_API_BASE_URL` in `Makefile` and `.github/workflows/release.yml` to `https://api.kubonorth.com/api/v1` and `https://uat-api.kubonorth.com/api/v1` (FR-001)

## Phase 2: Mobile Universal Links & Android App Links (US2)

- [X] T003 [P] [US2] Add verified HTTPS App Links `intent-filter` (`android:autoVerify="true"`, host `app.kubonorth.com`, `/signup/finalize` and `/caregiver-requests`) in `android/app/src/main/AndroidManifest.xml` (FR-002)
- [X] T004 [P] [US2] Add iOS Associated Domains (`applinks:app.kubonorth.com`) in `ios/Runner/Runner.entitlements` (FR-003)

## Phase 3: Tests & Verification

- [X] T005 Update `test/unit/config_test.dart` to assert Production preset resolves to `https://api.kubonorth.com/api/v1` and verify `flutter analyze` (0 issues) + `flutter test` (100% pass) (FR-004, SC-001–SC-003)

## Traceability Matrix

| Requirement | Tasks |
|---|---|
| FR-001 | T001, T002, T005 |
| FR-002 | T003, T005 |
| FR-003 | T004, T005 |
| FR-004 | T005 |
