# Implementation Plan: Caregiver Add Resident & Family-Approved Resident Access (Mobile)

**Branch**: `017-caregiver-add-resident` | **Date**: 2026-12-30 | **Spec**: [spec.md](./spec.md)
**Input**: Feature specification from `/specs/017-caregiver-add-resident/spec.md`
**Companion**: `elderly-microservices/specs/017-caregiver-add-resident/` (backend APIs implemented and verified)

## Summary

Fix the resident switcher and active-resident state so caregivers in live mode only ever see and select residents they have access to (showing a welcoming empty state with an "Add a resident" CTA when none exist), and deliver an intuitive, accessible multi-path onboarding & consent flow: (1) **Add someone new** (2-step progressive form with inline validation, idempotent retries, and direct "Generate their first 7-day regimen" handoff), (2) **Find an existing resident** (exact name + DOB lookup returning only limited details, requesting family approval, and showing pending requests in a non-selectable "Waiting for approval" switcher group), (3) **Try a demo resident** (single-tap instant add when demo residents are available), and (4) **Family Notifications & Caregivers Management** (in-app notifications, email deep links, approve/decline with single-winner conflict handling, and immediate caregiver removal).

Technical approach (details in [research.md](./research.md)):

1. **Scoped Roster & Nullable Active Resident**: Add `ResidentRosterNotifier` (`residentRosterProvider`) backed by `ResidentRepository.getResidents()` + `CaregiverAccessRepository.listMyRequests()`. Eliminate hardcoded `ResidentFixtures.allResidents` in `ResidentSwitchModal` and fixture fallback in live mode. Show `NoResidentsEmptyState` across resident-dependent screens when `activeResidentProvider == null`.
2. **Pluggable Repositories**: Add `CaregiverAccessRepository` and `NotificationRepository` (each with `Http*` and `Mock*` implementations) and extend `ResidentRepository` with `createResident(..., idempotencyKey: ...)` and `accessSource`/`isDemo` fields.
3. **Guided, Accessible Flows**: Dedicated GoRouter routes (`/residents/add`, `/residents/add/new`, `/residents/add/find`, `/notifications`, `/caregiver-requests/:requestId`, `/residents/:patientId/caregivers`) with `PopScope` draft protection, ≥48dp touch targets, `#F2FAF5` WCAG 2.1 AA styling, pull-to-refresh, and app-resume refresh.
4. **Revocation Recovery**: Detecting `403` or roster removal clears active regimen polling for that resident and switches smoothly to another accessible resident or the empty state.

## Technical Context

**Language/Version**: Dart 3.11+ / Flutter SDK (`sdk: ^3.11.4` in `pubspec.yaml`)
**Primary Dependencies**: `flutter_riverpod`, `go_router`, `http`, `hive`/`hive_flutter`, `flutter_secure_storage`, `google_fonts`, `crypto` (zero new external packages required)
**Storage**: Backend REST via `ApiClient` (`lib/core/network/api_client.dart`); in-memory Riverpod draft state + existing secure token storage
**Testing**: `flutter_test` (unit tests for repositories, providers, validators; widget tests for all new screens, switcher, empty state, and deep links; `flutter analyze`)
**Target Platform**: iOS, Android, macOS/Web dev builds (responsive layout: mobile bottom nav + tablet/desktop sidebar)
**Project Type**: mobile-app (Flutter cross-platform)
**Performance Goals**: 60fps smooth scrolling (`ListView.builder` / `const` widgets); new caregiver completes add-resident → regimen in < 2 min (SC-001); demo resident added in ≤ 3 taps / < 15s (SC-005); family reviews & decides in < 30s (SC-003)
**Constraints**: Minimum 48x48dp touch targets, WCAG 2.1 AA contrast (`#F2FAF5` palette), dynamic text scaling (60+ accessibility), zero PHI in lookup/notification logs, no fixture leakage in live mode, bounded HTTP timeouts
**Scale/Scope**: 6 new routes/screens, 2 new repository domains (`CaregiverAccessRepository`, `NotificationRepository`), 1 extended repository (`ResidentRepository`), switcher + header + empty-state updates across all 6 resident tabs

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Gate | Status | Notes |
|-----------|------|--------|-------|
| I. Self-Contained Feature Architecture | Presentation (`lib/presentation/`), Domain (`lib/domain/entities/`), Data (`lib/data/repositories/`), Core (`lib/core/`); no direct HTTP in widgets | PASS | All network calls live in `Http*Repository` classes routed through Riverpod providers |
| II. Microservice Pluggability | Abstract interface + `Http*Repository` + `Mock*Repository` routed via `ApiClient` & `AppConfig` | PASS | Both `CaregiverAccessRepository` and `NotificationRepository` ship with `Http*` and `Mock*` implementations |
| III. Test-First & Platform Coverage | `flutter_test` unit + widget tests runnable without network | PASS (planned) | Unit tests for repositories/providers/validators + widget tests for switcher, empty state, add/find/demo/family flows |
| IV. Environment-Aware Configuration | Backend URLs via `AppConfig` | PASS | All new endpoints use existing `ApiClient` base URL (`appConfigProvider`) |
| Quality & UX Constraints | ≥48x48dp touch targets, WCAG 2.1 AA `#F2FAF5` palette, bounded timeouts, minimal deps | PASS | Zero new pub packages; accessibility and retry/offline preservation built into all forms |

**Post-design re-check (after Phase 1)**: PASS. Zero constitution violations.

## Project Structure

### Documentation (this feature)

```text
specs/017-caregiver-add-resident/
├── plan.md              # This file
├── research.md          # Phase 0 decisions (R1–R6)
├── data-model.md        # Phase 1 entities, Riverpod state models, validation rules
├── quickstart.md        # Phase 1 end-to-end validation scenarios (M1–M7)
├── contracts/
│   ├── backend-api-consumption.md  # Repository interfaces ↔ backend REST mapping + error copy
│   └── navigation-and-ui-flows.md  # GoRouter routes, deep links, switcher & empty-state contracts
└── tasks.md             # Phase 2 (/speckit-tasks - NOT created here)
```

### Source Code (repository root)

```text
lib/
├── core/
│   └── router/
│       └── app_router.dart                          # add /residents/add*, /notifications, /caregiver-requests/:id, /residents/:id/caregivers + post-login redirect
├── domain/
│   └── entities/
│       ├── resident.dart                            # add accessSource, isDemo
│       ├── caregiver_access.dart                    # NEW: CreateResidentInput, LookupResidentSummary, ResidentLookupResult, DemoResidentSummary, CaregiverAccessRequest, FamilyCaregiverAccessView
│       └── app_notification.dart                    # NEW: AppNotification, NotificationListResult
├── data/
│   └── repositories/
│       ├── resident_repository.dart                 # add createResident(input, idempotencyKey)
│       ├── http_resident_repository.dart            # parse access_source & is_demo; POST /patients/ with Idempotency-Key; remove live fixture fallback
│       ├── mock_resident_repository.dart            # support createResident & scoped mock roster
│       ├── caregiver_access_repository.dart         # NEW: abstract interface + provider
│       ├── http_caregiver_access_repository.dart    # NEW: HTTP impl against /patients/lookup, /patients/demo*, /caregiver-access/*, /patients/{id}/caregiver*
│       ├── mock_caregiver_access_repository.dart    # NEW: in-memory mock impl for offline/widget tests
│       ├── notification_repository.dart             # NEW: abstract interface + provider
│       ├── http_notification_repository.dart        # NEW: HTTP impl against /notifications*
│       └── mock_notification_repository.dart        # NEW: in-memory mock impl
└── presentation/
    ├── family_portal/
    │   ├── resident_provider.dart                   # ResidentRosterNotifier, nullable activeResidentProvider, revocation recovery, lifecycle refresh
    │   └── family_portal_screen.dart                # show NoResidentsEmptyState when null; family pending-request banner; pull-to-refresh
    ├── shared/
    │   ├── resident_switch_modal.dart               # scoped accessible list + "Waiting for approval" group + always-visible "Add a resident" CTA
    │   ├── resident_header.dart                     # notification bell badge + empty-state-safe header
    │   ├── sidebar_nav.dart                         # notification badge & Add Resident shortcut on tablet/desktop
    │   └── no_residents_empty_state.dart            # NEW: welcoming caregiver/family empty state widget
    ├── residents/                                   # NEW feature presentation folder
    │   ├── add_resident_provider.dart               # draft state, validation, idempotency key, lookup/request/demo controllers
    │   ├── add_resident_hub_screen.dart             # /residents/add (Add new, Find existing, Try a demo resident)
    │   ├── create_resident_screen.dart              # /residents/add/new (2-step form, PopScope, success → Generate 7-day regimen)
    │   ├── find_resident_screen.dart                # /residents/add/find (exact lookup, neutral no-match, limited match card, request)
    │   └── family_caregivers_screen.dart            # /residents/:id/caregivers (pending + active caregivers + remove)
    └── notifications/                               # NEW feature presentation folder
        ├── notifications_provider.dart              # unread count, list, mark read/all read, lifecycle refresh
        ├── notifications_screen.dart                # /notifications
        └── caregiver_request_review_screen.dart     # /caregiver-requests/:requestId (deep-link target + Approve/Decline)

test/
├── unit/
│   ├── caregiver_access_repository_test.dart        # NEW: HTTP contract parsing, error codes, idempotency header
│   ├── notification_repository_test.dart            # NEW: list/read/read-all
│   └── resident_roster_provider_test.dart           # NEW: live-mode no-fixture scoping, empty state, revocation fallback
└── widget/
    ├── resident_switch_modal_test.dart              # NEW: scoped list, Waiting for approval group, Add CTA
    ├── add_resident_flow_test.dart                  # NEW: hub, 2-step create + validation + PopScope + regimen CTA, demo instant add
    ├── find_resident_and_approval_test.dart         # NEW: neutral no-match, limited card, no-family state, family approve/decline/remove
    ├── notifications_and_deeplink_test.dart         # NEW: unread badge, mark read, /caregiver-requests/:id post-login redirect
    ├── add_resident_accessibility_test.dart         # NEW: 200% TextScaler, Semantics, >=48dp touch targets
    └── caregiver_access_edge_cases_test.dart        # NEW: 7 Given/When/Then edge-case scenarios from spec.md
```

**Structure Decision**: Follow `elderly-mobile`'s existing Clean Architecture + Riverpod layout (`core/`, `domain/entities/`, `data/repositories/`, `presentation/<feature>/`), adding `presentation/residents/` and `presentation/notifications/` feature folders and pairing every new HTTP repository with a `Mock*` counterpart.

## Complexity Tracking

No Constitution violations — no deviations to justify.
