# Implementation Plan: Production Domain Wiring & Deep-Link Alignment (`kubonorth.com`)

**Branch**: `018-cloudflare-prod-deploy` | **Date**: 2026-12-30 | **Spec**: [spec.md](./spec.md)  
**Companion Master Plan**: `elderly-microservices/specs/018-cloudflare-prod-deploy/plan.md`

## Summary

Wire `elderly-mobile`'s production environment preset, `Makefile`, and `.github/workflows/release.yml` defaults to `https://api.kubonorth.com/api/v1`, configure Android App Links (`android:autoVerify="true"` for `https://app.kubonorth.com` `/signup/finalize` and `/caregiver-requests`) in `AndroidManifest.xml`, add iOS Associated Domains (`applinks:app.kubonorth.com`) in `ios/Runner/Runner.entitlements`, and verify with unit/widget tests.

## Technical Context

- **Framework**: Flutter (Dart) + Riverpod + GoRouter.
- **Target Endpoints**: `https://api.kubonorth.com/api/v1` (prod), `https://uat-api.kubonorth.com/api/v1` (uat), `https://app.kubonorth.com` (Universal Links / App Links).
- **Testing**: `flutter analyze` (0 issues) + `flutter test` (unit tests for `AppConfig` production URL and deep-link route preservation).

## Planned File Changes

- `lib/core/config/app_config.dart` — Update Production preset default from `https://api.kubocare.app/api/v1` to `https://api.kubonorth.com/api/v1` and UAT preset to `https://uat-api.kubonorth.com/api/v1`.
- `Makefile` & `.github/workflows/release.yml` — Update default `PROD_API_BASE_URL` / `UAT_API_BASE_URL` to `kubonorth.com`.
- `android/app/src/main/AndroidManifest.xml` — Add verified HTTPS App Links `intent-filter` (`android:autoVerify="true"`, `scheme="https"`, `host="app.kubonorth.com"`, `pathPrefix="/signup/finalize"` and `pathPrefix="/caregiver-requests"`).
- `ios/Runner/Runner.entitlements` — Add `com.apple.developer.associated-domains` array with `applinks:app.kubonorth.com` (and reference it cleanly in Xcode build settings if appropriate).
- `test/unit/config_test.dart` — Update/add assertions verifying production preset resolves to `https://api.kubonorth.com/api/v1`.

## Verification

- `flutter analyze` exits 0 with 0 issues.
- `flutter test` passes 100% including updated `config_test.dart` and `notifications_and_deeplink_test.dart`.
