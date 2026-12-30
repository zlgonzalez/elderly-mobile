# Tasks: Caregiver Add Resident & Family-Approved Resident Access (Mobile)

**Input**: Design documents from `/specs/017-caregiver-add-resident/`
**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/](./contracts/), [quickstart.md](./quickstart.md)
**Tests**: INCLUDED. Constitution Principle III mandates automated `flutter_test` unit and widget tests runnable without network dependencies.
**Organization**: Tasks are grouped by user story (`US1`–`US5`, matching `spec.md`) so each story can be implemented and tested independently after the Foundational phase.

## Format: `- [ ] T### [P?] [Story?] Description with file path`

- **[P]**: parallelizable (different files, no dependency on an incomplete task)
- **[USn]**: user story label (story phases only)
- Paths are relative to the `elderly-mobile` repository root
- Constrained fields cite `data-model.md` + `Entity.field`

## Path Conventions

Flutter Clean Architecture + Riverpod: `lib/core/`, `lib/domain/entities/`, `lib/data/repositories/`, `lib/presentation/<feature>/`, tests in `test/unit/` and `test/widget/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Verify baseline test health and prepare domain/presentation directories

- [X] T001 Verify baseline `flutter analyze` and `flutter test` pass cleanly on branch `017-caregiver-add-resident` before feature edits (`pubspec.yaml` requires zero new dependencies) [Traces: FR-025]
- [X] T002 [P] Extend `Resident` entity with `accessSource` (data-model.md `Resident.accessSource`) and `isDemo` (data-model.md `Resident.isDemo`) plus `copyWith`/`fromJson` support in `lib/domain/entities/resident.dart` [Traces: FR-001, FR-021]
- [X] T003 [P] Create caregiver-access domain entities (`CreateResidentInput` honoring data-model.md `CreateResidentInput.firstName`, `CreateResidentInput.lastName`, `CreateResidentInput.dateOfBirth`, `CreateResidentInput.cognitiveStage`; `LookupResidentSummary`, `ResidentLookupResult` honoring data-model.md `ResidentLookupResult.relationship`; `DemoResidentSummary`; `CaregiverAccessRequest` honoring data-model.md `CaregiverAccessRequest.status`, `CaregiverAccessRequest.statedRole`, `CaregiverAccessRequest.message`; `FamilyCaregiverAccessView`) in `lib/domain/entities/caregiver_access.dart` [Traces: FR-005, FR-006, FR-010, FR-012, FR-021]
- [X] T004 [P] Create `AppNotification` and `NotificationListResult` entities honoring data-model.md `AppNotification.type` in `lib/domain/entities/app_notification.dart` [Traces: FR-015, FR-017, FR-018a]

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Pluggable repositories (`Http*` + `Mock*`), shared error mapping, and router scaffolding. **No user story work can begin until this phase is complete.**

- [X] T005 Extend `ApiClient` to support optional custom per-request headers (for `Idempotency-Key`), `DELETE` with optional JSON body, and structured `ApiException` exposing HTTP status, `code`, `fields`, `retryAfterSeconds`, and raw response map in `lib/core/network/api_client.dart` (depends on T001) [Traces: FR-008, FR-014, FR-027]
- [X] T006 [P] Extend `ResidentRepository` interface with `createResident(CreateResidentInput input, {required String idempotencyKey})` in `lib/data/repositories/resident_repository.dart` (depends on T002, T003) [Traces: FR-005, FR-008]
- [X] T007 Implement `HttpResidentRepository.getResidents()` (parsing `access_source`/`is_demo` and never falling back to `ResidentFixtures` in live mode) and `createResident` (`POST /patients/` with `Idempotency-Key`) in `lib/data/repositories/http_resident_repository.dart` (depends on T005, T006) [Traces: FR-001, FR-005, FR-008]
- [X] T008 [P] Update `MockResidentRepository` with `createResident` and scoped mock roster support in `lib/data/repositories/mock_resident_repository.dart` (depends on T006) [Traces: FR-001, FR-005]
- [X] T009 [P] Define abstract `CaregiverAccessRepository` and `caregiverAccessRepositoryProvider` in `lib/data/repositories/caregiver_access_repository.dart` per contracts/backend-api-consumption.md §2 (depends on T003) [Traces: FR-009, FR-012, FR-016, FR-019, FR-021]
- [X] T010 Implement `HttpCaregiverAccessRepository` covering lookup, demo list/add, request create/list/cancel, family list/approve/decline/remove, and plain-language error mapping (contracts/backend-api-consumption.md §4) in `lib/data/repositories/http_caregiver_access_repository.dart` (depends on T005, T009) [Traces: FR-009–FR-022, FR-025, FR-027]
- [X] T011 [P] Implement `MockCaregiverAccessRepository` with full in-memory parity for offline/widget tests in `lib/data/repositories/mock_caregiver_access_repository.dart` (depends on T009) [Traces: FR-009–FR-022]
- [X] T012 [P] Define abstract `NotificationRepository` and `notificationRepositoryProvider` in `lib/data/repositories/notification_repository.dart` per contracts/backend-api-consumption.md §3 (depends on T004) [Traces: FR-015, FR-017]
- [X] T013 Implement `HttpNotificationRepository` and `MockNotificationRepository` in `lib/data/repositories/http_notification_repository.dart` and `lib/data/repositories/mock_notification_repository.dart` (depends on T005, T012) [Traces: FR-015, FR-017, FR-026]
- [X] T014 [P] Add unit tests for `HttpCaregiverAccessRepository` and `HttpNotificationRepository` (contract parsing, `Idempotency-Key` header, `422`/`409`/`429` error mapping) in `test/unit/caregiver_access_repository_test.dart` and `test/unit/notification_repository_test.dart` (depends on T010, T013) [Traces: FR-008, FR-014, FR-025, FR-027]
- [X] T015 Register GoRouter routes (`/residents/add`, `/residents/add/new`, `/residents/add/find`, `/notifications`, `/caregiver-requests/:requestId`, `/residents/:patientId/caregivers`) with post-login redirect preservation for deep links and mid-flow session-expiry return to `/residents/add/new` in `lib/core/router/app_router.dart` per contracts/navigation-and-ui-flows.md (depends on T001) [Traces: FR-015, FR-023, FR-024a]

**Checkpoint**: Foundation ready — user stories can now proceed.

---

## Phase 3: User Story 1 - Scoped Resident List & Empty State (Priority: P1) 🎯 MVP

**Goal**: Live-mode caregivers see only their accessible residents (never `ResidentFixtures`), see a welcoming "Add a resident" empty state when they have none, see pending requests in a separate non-selectable "Waiting for approval" switcher group, and recover gracefully on revocation.

**Independent Test**: Sign in as a brand-new caregiver (0 residents) → verify all tabs show `NoResidentsEmptyState` with "Add a resident" and zero foreign names/photos; sign in with 2 residents + 1 pending request → verify switcher shows exactly 2 selectable residents, 1 non-selectable pending row, and an always-visible "Add a resident" button.

### Tests for User Story 1

- [X] T016 [P] [US1] Unit tests for `ResidentRosterNotifier` (live-mode empty list never falls back to fixtures, active resident selection, revocation removal + fallback to next resident or null) in `test/unit/resident_roster_provider_test.dart` [Traces: FR-001, FR-002, FR-003, SC-002]
- [X] T017 [P] [US1] Widget tests for `ResidentSwitchModal` and `NoResidentsEmptyState` (caregiver vs family empty copy, scoped list, non-selectable "Waiting for approval" group with zero clinical data, always-visible "Add a resident" CTA) in `test/widget/resident_switch_modal_test.dart` [Traces: FR-001, FR-002, FR-003, FR-004, SC-002]

### Implementation for User Story 1

- [X] T018 [US1] Refactor `lib/presentation/family_portal/resident_provider.dart` to introduce `ResidentRosterState`, `ResidentRosterNotifier` (`residentRosterProvider`), nullable `activeResidentProvider`, app-resume refresh, and revocation/403 recovery (clearing active regimen polling in `regimen_batch_provider.dart` on revocation) [Traces: FR-001, FR-002, FR-003, FR-026, FR-029]
- [X] T019 [P] [US1] Create accessible `NoResidentsEmptyState` widget (caregiver "You're not caring for anyone yet" + "Add a resident" CTA + compact pending-requests card; family "No residents linked yet" state; ≥48dp targets, `#F2FAF5` WCAG 2.1 AA) in `lib/presentation/shared/no_residents_empty_state.dart` [Traces: FR-002, FR-025]
- [X] T020 [US1] Rewrite `ResidentSwitchModal` to read `residentRosterProvider` (removing hardcoded `ResidentFixtures.allResidents`), render "Waiting for approval" non-selectable pending requests with cancel confirmation, and show an always-visible "Add a resident" footer button in `lib/presentation/shared/resident_switch_modal.dart` (depends on T018) [Traces: FR-001, FR-003, FR-004, FR-012]
- [X] T021 [US1] Update `ResidentHeader`, `SidebarNav`, and resident-dependent screens (`FamilyPortalScreen`, `CareTasksScreen`, `MemoryBoxScreen`, `MoodJournalScreen`, `HealthVitalsScreen`, `ActivityGuideScreen`) to handle `activeResidentProvider == null` cleanly via `NoResidentsEmptyState` and add pull-to-refresh in `lib/presentation/shared/resident_header.dart`, `lib/presentation/shared/sidebar_nav.dart`, `lib/presentation/family_portal/family_portal_screen.dart`, `lib/presentation/care_tasks/care_tasks_screen.dart`, `lib/presentation/memory_box/memory_box_screen.dart`, `lib/presentation/mood_journal/mood_journal_screen.dart`, `lib/presentation/health_vitals/health_vitals_screen.dart`, `lib/presentation/activity_guide/activity_guide_screen.dart` (depends on T018, T019) [Traces: FR-001, FR-002, FR-026, SC-002]

**Checkpoint**: US1 independently functional and testable (MVP foundation).

---

## Phase 4: User Story 2 - Add a Brand-New Resident (Priority: P1)

**Goal**: Caregivers open `/residents/add`, choose "Add someone new", complete a 2-step accessible form (only first name, last name, DOB required), retry safely without duplicate creation, and jump straight to "Generate their first 7-day regimen".

**Independent Test**: Complete "Add someone new" with minimal required fields → verify inline validation on invalid input, discard confirmation on back, idempotent retry, active resident selection, and "Generate their first 7-day regimen" handoff.

### Tests for User Story 2

- [X] T022 [P] [US2] Widget tests for `AddResidentHubScreen` and `CreateResidentScreen` (3-choice hub copy, Step 1 required validation, Step 2 optional fields, `PopScope` discard dialog, retry preserves input & reuses idempotency key, success CTA to regimen generation) in `test/widget/add_resident_flow_test.dart` [Traces: FR-005–FR-008, FR-023, FR-024, FR-025, SC-001]

### Implementation for User Story 2

- [X] T023 [US2] Implement `AddResidentDraftNotifier` (`addResidentDraftProvider`) with UUID v4 `idempotencyKey` generation (honoring data-model.md `AddResidentDraft.idempotencyKey`, regenerated on payload edit), inline validation honoring data-model.md `CreateResidentInput.firstName`, `CreateResidentInput.lastName`, `CreateResidentInput.dateOfBirth`, `CreateResidentInput.cognitiveStage`, and submission via `ResidentRepository.createResident` in `lib/presentation/residents/add_resident_provider.dart` (depends on T006, T018) [Traces: FR-005, FR-006, FR-008, FR-008a, FR-008b]
- [X] T024 [P] [US2] Build `AddResidentHubScreen` (`/residents/add`) with 3 clear high-contrast cards ("Add someone new", "Find an existing resident", and "Try a demo resident" section placeholder wired in US4), each with plain one-line description and ≥48dp targets in `lib/presentation/residents/add_resident_hub_screen.dart` (depends on T015) [Traces: FR-023, FR-025]
- [X] T025 [US2] Build `CreateResidentScreen` (`/residents/add/new`) with Step 1 required fields + Step 2 optional care details, progress indicator, back without losing input, `PopScope` discard confirmation, inline errors, retry preserving input, and success screen offering "Generate their first 7-day regimen" in `lib/presentation/residents/create_resident_screen.dart` (depends on T023, T024) [Traces: FR-005, FR-006, FR-007, FR-008, FR-024, FR-025, SC-001]

**Checkpoint**: US1 + US2 independently functional (MVP complete for new caregivers).

---

## Phase 5: User Story 3 - Find Existing Resident & Family Approval (Priority: P1)

**Goal**: Caregivers find an existing resident by exact full name + DOB (never browsing/partial search), see only limited details, request access (with optional role/message), and approved family members receive in-app notices & deep-link review to approve/decline atomically.

**Independent Test**: Search with wrong/partial input → neutral "We couldn't find a match"; search with exact match → limited confirmation card; no-family resident → blocked with explanation; submit request → "Waiting for family approval"; open family session → prominent banner + `/caregiver-requests/:id` Approve/Decline → caregiver refresh reflects new access or decline without decider identity.

### Tests for User Story 3

- [X] T026 [P] [US3] Widget tests for `FindResidentScreen` (neutral no-match, limited match card without clinical data, `already_yours` switch CTA, `request_pending` status, `approval_available == false` guidance, rate-limit `429` copy, request submission & cancel) in `test/widget/find_resident_and_approval_test.dart` [Traces: FR-009–FR-014a, FR-027, FR-028, SC-003, SC-007]
- [X] T027 [P] [US3] Widget tests for `NotificationsScreen`, `CaregiverRequestReviewScreen`, family portal pending banner, and `/caregiver-requests/:requestId` post-login redirect in `test/widget/notifications_and_deeplink_test.dart` [Traces: FR-015, FR-016, FR-017, FR-018, FR-018a, FR-026, SC-003]

### Implementation for User Story 3

- [X] T028 [US3] Add lookup & access-request state controllers (`FindResidentNotifier` honoring data-model.md `ResidentLookupResult.relationship`, `CaregiverAccessRequest.statedRole`, `CaregiverAccessRequest.message`) in `lib/presentation/residents/add_resident_provider.dart` (depends on T009, T018) [Traces: FR-009–FR-014a]
- [X] T029 [US3] Build `FindResidentScreen` (`/residents/add/find`) with exact full name + DOB form, neutral no-match card ("Check the details" / "Add someone new"), limited match confirmation card, no-family blocked guidance, optional role/message form, and "Waiting for family approval" confirmation in `lib/presentation/residents/find_resident_screen.dart` (depends on T028) [Traces: FR-009–FR-014a, FR-024, FR-025, FR-028]
- [X] T030 [P] [US3] Implement `NotificationsNotifier` (`notificationsProvider`) with unread count, list, mark read, mark all read, and app-resume/pull-to-refresh in `lib/presentation/notifications/notifications_provider.dart` (depends on T012) [Traces: FR-015, FR-017, FR-026]
- [X] T031 [US3] Build `NotificationsScreen` (`/notifications`) and wire notification bell with unread badge into `ResidentHeader` / `SidebarNav` plus prominent family pending-request banner on `FamilyPortalScreen` in `lib/presentation/notifications/notifications_screen.dart`, `lib/presentation/shared/resident_header.dart`, `lib/presentation/shared/sidebar_nav.dart`, `lib/presentation/family_portal/family_portal_screen.dart` (depends on T030) [Traces: FR-015, FR-017, FR-018a, FR-026, SC-003]
- [X] T032 [US3] Build `CaregiverRequestReviewScreen` (`/caregiver-requests/:requestId`) showing who is asking, stated role, message, clear explanation of what approval grants, Approve / Decline (with optional reason dialog honoring data-model.md `CaregiverAccessRequest.decisionReason`) actions, and `already_decided` / `expired` handling in `lib/presentation/notifications/caregiver_request_review_screen.dart` (depends on T009, T030) [Traces: FR-015, FR-016, FR-016a, FR-017, FR-018, FR-020, SC-003]

**Checkpoint**: US1–US3 independently functional (all P1 stories complete).

---

## Phase 6: User Story 4 - Instantly Add a Demo Resident (Priority: P2)

**Goal**: Caregivers can browse demo residents on `/residents/add` (with `"Demo"` badges) and add one with a single tap (≤3 taps from switcher), immediately selecting it without approval or family notification.

**Independent Test**: Open switcher → Add a resident → tap "Add" on Margaret T. → verify immediate selection, regimen generation enabled, and `"Added"` badge on revisit.

### Tests for User Story 4

- [X] T033 [P] [US4] Add widget tests for demo resident listing, single-tap instant add, `"Added"` idempotent state, and hidden section when demo list is empty in `test/widget/add_resident_flow_test.dart` [Traces: FR-021, FR-022, SC-005]

### Implementation for User Story 4

- [X] T034 [US4] Add `demoResidentsProvider` and `addDemoResident` controller action (refreshing `residentRosterProvider` and selecting the resident immediately) in `lib/presentation/residents/add_resident_provider.dart` (depends on T009, T018) [Traces: FR-021, FR-022]
- [X] T035 [US4] Wire the inline "Try a demo resident" section (with `"Demo"` badge, single-tap `"Add"` / `"Added"` state, hidden when list is empty) into `lib/presentation/residents/add_resident_hub_screen.dart` (depends on T024, T034) [Traces: FR-021, FR-022, SC-005]

**Checkpoint**: US4 independently functional.

---

## Phase 7: User Story 5 - Family Reviews & Manages Caregiver Access (Priority: P2)

**Goal**: Approved family members open the resident's "Caregivers" screen to view pending requests, current caregivers (name, role, source, since), and recent decisions, and can remove any caregiver's access (including the creator) after confirmation.

**Independent Test**: As approved family, open `/residents/:id/caregivers`, approve a pending request, remove an active caregiver with confirmation, and verify the caregiver loses access on refresh.

### Tests for User Story 5

- [X] T036 [P] [US5] Add widget tests for `FamilyCaregiversScreen` (pending Approve/Decline, current caregivers list, Remove access confirmation dialog, non-approved `403` error handling) in `test/widget/find_resident_and_approval_test.dart` [Traces: FR-016, FR-019, FR-020, FR-029]

### Implementation for User Story 5

- [X] T037 [US5] Build `FamilyCaregiversScreen` (`/residents/:patientId/caregivers`) with pull-to-refresh, pending requests (Approve/Decline honoring data-model.md `CaregiverAccessRequest.decisionReason`), active caregivers (name, stated role, access source, since, Remove access + confirmation dialog honoring data-model.md `RemoveCaregiverInput.reason`), and recent decisions (showing decider name & timestamp) in `lib/presentation/residents/family_caregivers_screen.dart` (depends on T009, T030) [Traces: FR-016, FR-016a, FR-019, FR-019a, FR-020, FR-025]
- [X] T038 [US5] Add "Caregivers" entry point for family users on `FamilyPortalScreen` / `TheirStoryScreen` navigating to `/residents/:patientId/caregivers` in `lib/presentation/family_portal/family_portal_screen.dart` and `lib/presentation/their_story/their_story_screen.dart` (depends on T037) [Traces: FR-019, FR-020]

**Checkpoint**: All user stories (US1–US5) independently functional.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T039 [P] Accessibility & text-scaling verification test (200% `TextScaler`, `Semantics` labels, ≥48x48dp touch targets across `AddResidentHubScreen`, `CreateResidentScreen`, `FindResidentScreen`, `ResidentSwitchModal`) in `test/widget/add_resident_accessibility_test.dart` [Traces: FR-025, FR-025a, SC-008]
- [X] T043 [P] Implement all seven "Edge Case Verification" Given/When/Then scenarios of spec.md (including mid-flow session-expiry draft return and cooldown minutes/hours display) in `test/widget/caregiver_access_edge_cases_test.dart` [Traces: FR-014, FR-014a, FR-014b, FR-024a, FR-027, FR-029]
- [X] T040 Run `flutter analyze` and `flutter test` across the entire repository, fixing any analyzer warnings or regressions in existing tests [Traces: FR-025, SC-002]
- [ ] T041 Execute `quickstart.md` scenarios `M1`–`M7` against local `elderly-microservices` (`./scripts/dev_stack.sh --skip-cdc`) and record outcomes in `specs/017-caregiver-add-resident/quickstart.md` [Traces: SC-001–SC-008]
- [ ] T042 [P] Spec sync & canonical rollup: ensure `spec.md`, `plan.md`, `contracts/` reflect final implementation; run `/speckit.blueprint-index.distill` and fold behavioral changes into `specs/000-product-baseline/spec.md` before merge [Traces: FR-025]

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies; T002, T003, T004 run in parallel.
- **Foundational (Phase 2)**: Depends on Setup; **blocks all user stories**. T005 precedes HTTP repo tasks (T007, T010, T013); Mock repos (T008, T011, T013) and router (T015) can run in parallel.
- **User Stories (Phases 3–7)**: All depend on Phase 2. US1 (Phase 3) establishes `ResidentRosterNotifier` used by US2–US5, so complete Phase 3 first; US2, US3, US4, and US5 can then proceed sequentially or in parallel (noting shared file `add_resident_provider.dart` across T023, T028, T034).
- **Polish (Phase 8)**: After all target user stories are complete.

### Parallel Opportunities

- Phase 1: T002, T003, T004
- Phase 2: T006/T008/T009/T011/T012/T015 in parallel once interfaces are defined
- Within each story: test tasks (`[P]`) before implementation; independent screens/widgets in parallel

### Implementation Strategy

- **MVP First**: Phase 1 + Phase 2 + Phase 3 (US1) + Phase 4 (US2) — immediately eliminates foreign-resident switcher leakage and lets new caregivers add their first resident and generate a 7-day regimen.
- **Incremental Delivery**: Add Phase 5 (US3: lookup + family approval + notifications) → Phase 6 (US4: demo instant add) → Phase 7 (US5: family caregiver management & removal) → Phase 8 (Polish).

---

## Requirement-to-Task Traceability Matrix

| Requirement | Tasks |
|-------------|-------|
| FR-001, FR-001a | T002, T007, T008, T016, T017, T018, T020, T021 |
| FR-002, FR-002a | T016, T017, T018, T019, T021 |
| FR-003, FR-003a | T016, T017, T018, T020 |
| FR-004 | T017, T020 |
| FR-005 | T003, T006, T007, T008, T022, T023, T025 |
| FR-006 | T003, T022, T023, T025 |
| FR-007, FR-007a | T022, T025 |
| FR-008, FR-008a, FR-008b | T005, T006, T007, T014, T022, T023, T025 |
| FR-009, FR-009a | T009, T010, T011, T026, T028, T029 |
| FR-010 | T003, T010, T026, T029 |
| FR-011 | T010, T026, T029 |
| FR-012, FR-012a, FR-012b | T003, T009, T010, T020, T026, T028, T029 |
| FR-013, FR-013a | T010, T026, T028, T029 |
| FR-014, FR-014a, FR-014b | T005, T010, T014, T026, T028, T029, T043 |
| FR-015 | T004, T012, T013, T015, T027, T030, T031, T032 |
| FR-016, FR-016a | T009, T010, T027, T032, T036, T037 |
| FR-017 | T004, T012, T013, T027, T030, T031, T032 |
| FR-018, FR-018a | T004, T027, T031, T032 |
| FR-019, FR-019a | T009, T010, T036, T037, T038 |
| FR-020 | T032, T036, T037, T038 |
| FR-021, FR-022 | T002, T003, T009, T010, T033, T034, T035 |
| FR-023 | T015, T022, T024 |
| FR-024, FR-024a | T015, T022, T025, T029, T043 |
| FR-025, FR-025a | T001, T010, T014, T019, T022, T024, T025, T029, T037, T039, T040, T042 |
| FR-026 | T013, T018, T021, T027, T030, T031 |
| FR-027 | T005, T010, T014, T026, T043 |
| FR-028 | T026, T029 |
| FR-029 | T018, T036, T043 |
| SC-001 | T022, T025, T041 |
| SC-002 | T016, T017, T021, T040, T041 |
| SC-003 | T026, T027, T031, T032, T041 |
| SC-004 | T026, T041 |
| SC-005 | T033, T035, T041 |
| SC-006 | T041 |
| SC-007 | T026, T041 |
| SC-008 | T039, T041 |
