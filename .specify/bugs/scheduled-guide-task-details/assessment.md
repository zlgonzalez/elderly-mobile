# Bug Assessment: Guide Tab Activity Details Stripped When Scheduled to Today's Schedule

- **Slug**: scheduled-guide-task-details
- **Created**: 2026-12-30T16:56:00-08:00
- **Source**: pasted text
- **Verdict**: valid
- **Severity**: high

## Report (verbatim or summarized)

> While I am now able to click on Details when a generated task is added to Today's Schedule, clicking on Details doesn't show all the details that one is able to see in the Guide tab.

## Symptom

When a caregiver schedules an activity from the **Guide** tab (`ActivityGuideScreen` → `ActivityCard`) onto **Today's Schedule** (`CareTasksScreen`), opening **Details** on the resulting task shows only the title and a single description line — missing the materials, tray setup, numbered facilitation steps, warm invitation prompt, dignity tip, safety & comfort notes, and personal memory link ("Why this matters" / `historicalConnection`) that were visible in the **Guide** tab.

## Reproduction

1. Sign in as a caregiver against the live backend (`USE_MOCK_DATA=false`).
2. Open the **Guide** tab (`ActivityGuideScreen`), expand an activity card (either from the personalized Montessori guide or hydrated from a generated regimen), and observe its materials, "Why this matters", numbered facilitation steps, and dignity tip.
3. Tap **Schedule to Care Tasks** on that `ActivityCard`.
4. Navigate to the **Care Tasks** (`Today's Schedule`) tab and tap **Details** (or the task card) for the newly scheduled task.
5. Observe that the **Activity Facilitation Guide** detail sheet is missing materials, tray setup, facilitation steps, script prompt, dignity tip, safety & comfort, and memory link.

## Suspected Code Paths

- `lib/data/repositories/http_care_tasks_repository.dart:153-184` — `HttpCareTasksRepository.createTask` POSTs only `patient_id`, `title`, `description`, `montessori_area`, and `goal` to `/activities/items`, completely omitting `materials`, `materials_tray_setup`, `steps`, `script_prompt`, `dignity_tip`, `historical_connection`, `safety_comfort`, and `montessori_domain`. It then overwrites the in-memory task with `_mapActivityItemToTask(res, fixtureId)`, discarding all rich Montessori fields.
- `lib/presentation/activity_guide/widgets/activity_card.dart:22-44` — `_scheduleActivity` sets `description` to `widget.activity.steps.first` instead of `widget.activity.summary` (duplicating Step 1 and losing the activity summary) and passes `historicalConnection: widget.activity.historicalConnection` without falling back to `widget.activity.whyItMatters` when `historicalConnection` is null/empty.
- `../elderly-microservices/internal/activity/model.go:136-145` — `CreateActivityItemRequest` accepts `materials` and `steps`, but omits `montessori_domain`, `materials_tray_setup`, `script_prompt`, `dignity_tip`, `historical_connection`, and `safety_comfort`.
- `../elderly-microservices/internal/activity/service.go:383-420` — `activityService.CreateActivityItem` only copies `Materials` and `Steps` onto `ActivityItem` and leaves the remaining 6 Montessori columns blank (even though `pgRepository.CreatePlan` in `repository.go:92-128` already persists all 6 columns to `activity.activity_items`).

## Root Cause Hypothesis

**Confidence: high**

Two compounding serialization gaps strip Guide tab details when an activity is scheduled to Today's Schedule:
1. **Mobile client (`HttpCareTasksRepository.createTask`)** drops every rich Montessori field (`materials`, `steps`, `materials_tray_setup`, `script_prompt`, `dignity_tip`, `historical_connection`, `safety_comfort`, `montessori_domain`) from the `POST /activities/items` request body.
2. **Backend (`elderly-microservices` `CreateActivityItemRequest` / `CreateActivityItem`)** only accepts `materials` and `steps` on `POST /activities/items` and does not accept or copy `montessori_domain`, `materials_tray_setup`, `script_prompt`, `dignity_tip`, `historical_connection`, or `safety_comfort` onto the persisted `ActivityItem`.

Verified directly in live Postgres (`oltp.activity.activity_items`): Guide-scheduled items (`Arranging Cut Garden Flowers`, `Classic Song Lyric Completion`) were stored with `materials = null`, `steps = null`, and empty strings for all 6 guidance fields.

## Proposed Remediation

**Preferred**:
1. **`elderly-mobile` (`lib/data/repositories/http_care_tasks_repository.dart`)**:
   - Update `HttpCareTasksRepository.createTask` to include all non-empty Montessori fields in the `POST /activities/items` payload: `materials`, `materials_tray_setup`, `steps`, `script_prompt`, `dignity_tip`, `historical_connection`, `safety_comfort`, and `montessori_domain`.
   - When mapping the response, preserve any non-empty client-supplied Montessori fields as fallback if an older backend instance omits them in its JSON response.
2. **`elderly-mobile` (`lib/presentation/activity_guide/widgets/activity_card.dart`)**:
   - Use `widget.activity.summary` for `CareTask.description` (falling back to `steps.first` only if `summary` is empty) so Step 1 is not duplicated and the summary shown in the Guide tab is preserved.
   - Populate `historicalConnection` from `widget.activity.historicalConnection` falling back to `widget.activity.whyItMatters` when non-empty, so the "Why this matters" rationale shown in the Guide tab is also visible in Task Details.
3. **`elderly-microservices` (`internal/activity/model.go` and `internal/activity/service.go`)**:
   - Add optional JSON fields `montessori_domain`, `materials_tray_setup`, `script_prompt`, `dignity_tip`, `historical_connection`, and `safety_comfort` to `CreateActivityItemRequest` and copy them onto `ActivityItem` in `CreateActivityItem` (no DB migration required since `activity.activity_items` and `CreatePlan` already store all of these columns).
4. **Tests**:
   - Add unit test in `elderly-mobile` (`test/unit/care_tasks_test.dart`) verifying `HttpCareTasksRepository.createTask` sends and preserves all rich Montessori fields in `POST /activities/items`.
   - Update/add widget test in `test/widget/activity_guide_test.dart` verifying scheduling an `ActivityCard` passes `summary`, `materials`, `steps`, `dignityTip`, and `whyItMatters`/`historicalConnection` to `CareTasksNotifier.addTask`.
   - Add Go unit test in `../elderly-microservices/internal/activity/activity_test.go` verifying `CreateActivityItem` persists and returns all Montessori facilitation fields.

**Alternatives**:
- Fix only `elderly-mobile` (`createTask` sending `materials` and `steps` + preserving client fields in memory) — *Trade-off*: `materials_tray_setup`, `script_prompt`, `dignity_tip`, `historical_connection`, `safety_comfort`, and `montessori_domain` would be lost as soon as `Today's Schedule` reloads from `GET /activities/agenda/today`.

**Files likely to change**:
- `lib/data/repositories/http_care_tasks_repository.dart`
- `lib/presentation/activity_guide/widgets/activity_card.dart`
- `test/unit/care_tasks_test.dart`
- `test/widget/activity_guide_test.dart`
- `../elderly-microservices/internal/activity/model.go` (cross-repo backend fix)
- `../elderly-microservices/internal/activity/service.go` (cross-repo backend fix)
- `../elderly-microservices/internal/activity/activity_test.go` (cross-repo backend test)

**Tests to add or update**:
- `test/unit/care_tasks_test.dart`: verify `HttpCareTasksRepository.createTask` serializes `materials`, `materials_tray_setup`, `steps`, `script_prompt`, `dignity_tip`, `historical_connection`, `safety_comfort`, and `montessori_domain` in `POST /activities/items` and maps them back.
- `test/widget/activity_guide_test.dart`: verify scheduling an activity from `ActivityCard` preserves `summary`, `whyItMatters`/`historicalConnection`, `materials`, `steps`, and `dignityTip`.
- `../elderly-microservices/internal/activity/activity_test.go`: verify `CreateActivityItem` persists all Montessori fields on the created `ActivityItem`.

## Risks & Considerations

- **Cross-repo coordination**: Updating `elderly-microservices` is required so the 6 non-array Montessori fields survive reloads from `GET /activities/agenda/today`. Note that `/speckit-bug-fix` has a workspace guardrail ("Never modify files outside the project workspace"), so we should either apply the mobile fix here first and apply the matching `elderly-microservices` fix separately, or confirm whether you want the sibling `../elderly-microservices` repo updated too.
- **No database migration needed**: `activity.activity_items` and `pgRepository.CreatePlan` already store all 8 Montessori fields (`materials`, `materials_tray_setup`, `steps`, `script_prompt`, `dignity_tip`, `historical_connection`, `safety_comfort`, `montessori_domain`).
- **Backwards compatibility**: All new fields on `CreateActivityItemRequest` are optional (`omitempty`), so older clients sending only `patient_id`, `title`, and `description` remain unaffected.

## Open Questions

- [NEEDS CLARIFICATION: Should `/speckit-bug-fix` update only `elderly-mobile` (sending all fields + preserving them in memory), or would you also like the companion `CreateActivityItemRequest` update applied in `../elderly-microservices` so all 6 guidance fields persist across reloads?]
