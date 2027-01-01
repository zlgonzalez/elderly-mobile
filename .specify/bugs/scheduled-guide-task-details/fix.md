# Bug Fix: Guide Tab Activity Details Stripped When Scheduled to Today's Schedule

- **Slug**: scheduled-guide-task-details
- **Fixed**: 2026-12-30T17:04:00-08:00
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Updated `HttpCareTasksRepository.createTask` and `ActivityCard._scheduleActivity` in `elderly-mobile` to serialize and preserve all Guide tab Montessori facilitation details (`summary`, `materials`, `materials_tray_setup`, `steps`, `script_prompt`, `dignity_tip`, `historical_connection`/`whyItMatters`, `safety_comfort`, and `montessori_domain`) when scheduling an activity to Today's Schedule, and updated `CreateActivityItemRequest` / `CreateActivityItem` in `../elderly-microservices` so all 6 guidance fields persist in Postgres alongside `materials` and `steps`.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `lib/data/repositories/http_care_tasks_repository.dart` | modified | Included `montessori_domain`, `materials`, `materials_tray_setup`, `steps`, `script_prompt`, `dignity_tip`, `historical_connection`, and `safety_comfort` in `POST /activities/items` body and preserved non-empty client values if omitted in response |
| `lib/presentation/activity_guide/widgets/activity_card.dart` | modified | Used `activity.summary` for `CareTask.description` (avoiding Step 1 duplication) and fell back `historicalConnection` to `activity.whyItMatters` when empty |
| `test/unit/care_tasks_test.dart` | added test | Verified `HttpCareTasksRepository.createTask` serializes and preserves all 8 Montessori facilitation fields |
| `test/widget/activity_guide_test.dart` | updated test | Asserted `dignityTip`, `historicalConnection`, and non-duplicated `description` when scheduling from `ActivityCard` |
| `../elderly-microservices/internal/activity/model.go` | modified | Added optional `montessori_domain`, `materials_tray_setup`, `script_prompt`, `dignity_tip`, `historical_connection`, and `safety_comfort` fields to `CreateActivityItemRequest` |
| `../elderly-microservices/internal/activity/service.go` | modified | Copied all 6 new Montessori fields onto `ActivityItem` in `CreateActivityItem` |
| `../elderly-microservices/internal/activity/activity_test.go` | added test | Added `TestCreateActivityItem_PreservesMontessoriDetails` verifying all Montessori fields are persisted on created items |

## Diff Highlights

- `lib/data/repositories/http_care_tasks_repository.dart`:
  - `POST /activities/items` now includes `montessori_domain`, `materials`, `materials_tray_setup`, `steps`, `script_prompt`, `dignity_tip`, `historical_connection`, and `safety_comfort`.
- `../elderly-microservices/internal/activity/model.go` & `service.go`:
  - `CreateActivityItemRequest` accepts the 6 optional guidance fields and `CreateActivityItem` populates them on `ActivityItem` before `s.repo.CreatePlan`.

## Tests Added or Updated

- `test/unit/care_tasks_test.dart::HttpCareTasksRepository createTask Montessori metadata serializes and preserves all Guide tab Montessori facilitation fields` — pins down full JSON request payload and response mapping for `POST /activities/items`.
- `test/widget/activity_guide_test.dart::ActivityGuideScreen shows role-gated Generate 7-Day Regimen CTA and copies materials/steps when scheduling` — pins down `summary`, `materials`, `steps`, `dignityTip`, and `historicalConnection` preservation on Guide card scheduling.
- `../elderly-microservices/internal/activity/activity_test.go::TestCreateActivityItem_PreservesMontessoriDetails` — pins down backend persistence of all Montessori fields in `CreateActivityItem`.

## Local Verification

- Commands run: `flutter test test/unit/care_tasks_test.dart test/widget/activity_guide_test.dart test/widget/care_tasks_test.dart` → `22/22 passed`
- Commands run: `flutter analyze lib/data/repositories/http_care_tasks_repository.dart lib/presentation/activity_guide/widgets/activity_card.dart test/unit/care_tasks_test.dart test/widget/activity_guide_test.dart` → `No issues found!`
- Commands run: `cd ../elderly-microservices && go test ./internal/activity/...` → `ok github.com/zlgonzalez/elderly-care/internal/activity`

## Deviations from Assessment

- Applied the companion 6-field update in `../elderly-microservices` with explicit user approval so all Guide tab details persist across reloads.

## Follow-ups

- Run `/speckit-bug-test slug=scheduled-guide-task-details` to validate across both repositories and record the verification report.
- Restart the local `elderly-microservices` server before testing on device so the updated `CreateActivityItem` handler is live.
