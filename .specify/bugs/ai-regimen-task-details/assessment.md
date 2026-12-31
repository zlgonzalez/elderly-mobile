# Bug Assessment: Unable to View Details of Scheduled AI Regimen Tasks on Today's Schedule

- **Slug**: ai-regimen-task-details
- **Created**: 2026-12-30T15:46:00-08:00
- **Source**: pasted text
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

> After generating the 7-day regimen using AI and scheduling the generated regimen to care tasks, users are not able to look at the details of the tasks that were moved to the Today's Schedule page.

## Symptom

After generating a 7-day AI Montessori regimen and applying/scheduling it to Care Tasks, caregivers viewing the **Today's Schedule** page (`CareTasksScreen`) cannot reliably open or inspect the facilitation details of scheduled tasks. Tasks whose `materials`, `steps`, and `historicalConnection` fields are empty have their card `onTap` handler set to `null` (completely non-interactive), and even tasks that do satisfy the gate lack a clear, discoverable detail affordance (such as a "View Details" button or chevron), relying only on an 11px muted hint (`· Tap for Montessori steps`).

## Reproduction

1. Sign in as a caregiver and open the **Care Tasks** (`Today's Schedule`) tab (`/tasks`).
2. Tap **Generate 7-Day Regimen** to generate an AI Montessori regimen, then tap **Apply 7-Day Plan** in `RegimenPreviewSheet` to schedule it to Care Tasks.
3. Return to the **Today's Schedule** screen (`CareTasksScreen`) where `GET /api/v1/activities/agenda/today` loads today's applied tasks.
4. Attempt to open task details on the scheduled task cards:
   - Any task where `materials`, `steps`, and `historicalConnection` are empty (even if `materialsTraySetup`, `scriptPrompt`, `dignityTip`, `safetyComfort`, or `description` are populated — or for baseline/manual tasks alongside the AI task) ignores taps completely (`onTap: null`).
   - Tasks that do have `materials`/`steps`/`historicalConnection` have no explicit "Details" action button or chevron icon on the card, making the detail sheet non-obvious, and `_openTaskDetailSheet` currently has zero widget test coverage.
5. [NEEDS CLARIFICATION: Confirm whether tapping an AI-generated task card such as "Sensory Texture Sorting" failed to open the bottom sheet on device, opened a blank sheet, or whether the non-tappable cards / missing detail button was the primary blocker.]

## Suspected Code Paths

- `lib/presentation/care_tasks/care_tasks_screen.dart:387-405` — `_buildTaskCard` computes `hasRichMontessori` using only `task.materials.isNotEmpty || task.steps.isNotEmpty || (task.historicalConnection?.isNotEmpty ?? false)` and sets `InkWell.onTap` to `null` when false, blocking access to `_openTaskDetailSheet` even when `materialsTraySetup`, `scriptPrompt`, `dignityTip`, `safetyComfort`, `montessoriDomain`, or `description` exist.
- `lib/presentation/care_tasks/care_tasks_screen.dart:517-537` — Only renders a small 11px `· Tap for Montessori steps` text hint when `hasRichMontessori` is true, with no explicit "View Details" button or chevron affordance on the card.
- `lib/presentation/care_tasks/care_tasks_screen.dart:62-145` — `_openTaskDetailSheet` opens a `DraggableScrollableSheet` hosting `RegimenA2uiSurface.forTask(task: task, ...)`. This code path has no widget tests in `test/widget/care_tasks_test.dart`.
- `lib/presentation/a2ui/regimen_a2ui_surface.dart:105-186` — `RegimenA2uiBlueprintBuilder.buildTaskDetailMessages` builds the A2UI v1.0 `RegimenActivityCard` payload (`mode: 'detail'`), which renders `traySetup`, `materials`, `steps`, `scriptPrompt`, `dignityTip`, `safetyComfort`, `historicalConnection`, and pending actions (`completeAction`, `skipAction`).
- `lib/presentation/a2ui/regimen_a2ui_surface.dart:255-302` — `_RegimenA2uiSurfaceState` silently returns `SizedBox.shrink()` if `_surface` is `null` (e.g., if A2UI message processing ever errors), with no fallback UI shown to the user.
- `lib/data/repositories/http_care_tasks_repository.dart:113-149, 657-723` — `getTasks` fetches `/activities/agenda/today` (falling back to `/family/feed`) and maps fields via `_mapActivityItemToTask`. Verified against live `oltp.activity.activity_items` that `kubo_agent` items persist `materials`, `steps`, `dignity_tip`, and `historical_connection`, while `baseline_fallback` and `manual` items on the same day have empty/null arrays for `materials` and `steps`.

## Root Cause Hypothesis

**Confidence: high** (for the restrictive `hasRichMontessori` tap gate, missing explicit detail affordance, and lack of A2UI fallback/tests).

In `CareTasksScreen._buildTaskCard`, opening the task detail sheet (`_openTaskDetailSheet`) is gated on `hasRichMontessori`, which checks only three fields (`materials`, `steps`, `historicalConnection`) and disables `InkWell.onTap` (`null`) otherwise. This prevents caregivers from opening details for any task that carries other Montessori facilitation fields (`materialsTraySetup`, `scriptPrompt`, `dignityTip`, `safetyComfort`) or standard task details (`description`, `montessoriDomain`, completion/skip notes). Compounding this, cards have no explicit "View Details" button or chevron indicator, and `RegimenA2uiSurface` falls back to `SizedBox.shrink()` if surface creation ever fails, leaving the sheet body blank rather than displaying a native fallback detail view.

## Proposed Remediation

**Preferred**:
1. Remove the restrictive `onTap` gate in `CareTasksScreen._buildTaskCard` so **every** task card on Today's Schedule is tappable and opens `_openTaskDetailSheet(context, ref, task)`.
2. Broaden `hasRichMontessori` (used for the compact preview metadata strip on the card) to include `materialsTraySetup`, `scriptPrompt`, `dignityTip`, and `safetyComfort` in addition to `materials`, `steps`, and `historicalConnection`.
3. Add a clear, accessible detail affordance on every task card — e.g., a subtle chevron icon in the card header or a `Details` button alongside `Complete` / `Skip` (and for completed/skipped tasks, a `View Details` text button) — so caregivers can unmistakably open task details.
4. Add a resilient fallback in `RegimenA2uiSurface` (or `_openTaskDetailSheet`) so if A2UI surface creation ever fails or returns `null`, the detail sheet still displays the task's title, description, materials, steps, and caregiver guidance instead of a blank `SizedBox.shrink()`.
5. Add widget tests in `test/widget/care_tasks_test.dart` covering:
   - Applying an AI-generated 7-day regimen and tapping the resulting scheduled task on Today's Schedule to verify the **Activity Facilitation Guide** bottom sheet opens and renders materials, steps, and guidance.
   - Tapping a task that only has `materialsTraySetup`/`dignityTip` or basic description (no `materials`/`steps`/`historicalConnection`) and verifying the detail sheet still opens and displays its details.

**Alternatives**:
- Keep `onTap` gated on a broader `hasAnyMontessoriDetails` check (including `materialsTraySetup`, `scriptPrompt`, `dignityTip`, `safetyComfort`) — *Trade-off*: still leaves manual or basic tasks un-tappable, creating inconsistent UX on Today's Schedule.

**Files likely to change**:
- `lib/presentation/care_tasks/care_tasks_screen.dart`
- `lib/presentation/a2ui/regimen_a2ui_surface.dart`
- `test/widget/care_tasks_test.dart`

**Tests to add or update**:
- Widget test in `test/widget/care_tasks_test.dart`: tap an applied AI regimen task on `CareTasksScreen` (via card tap and via the explicit Details affordance) and assert `Activity Facilitation Guide` and its A2UI detail card (`a2ui_activity_detail_card`), materials, steps, and actions render properly.
- Widget test in `test/widget/care_tasks_test.dart`: tap a task with empty `materials`/`steps`/`historicalConnection` (e.g., only `materialsTraySetup`/`dignityTip` or plain description) and assert the detail sheet opens without error.

## Risks & Considerations

- **No backend or API breaking changes**: All proposed fixes are client-side in `elderly-mobile` and use the existing `/activities/agenda/today` contract.
- **Completed/skipped tasks**: When opening details for a `completed` or `skipped` task, `RegimenA2uiBlueprintBuilder.buildTaskDetailMessages` already sets `includeActions: false`, so users can inspect details without accidentally re-completing or skipping the task.
- **Spec synchronization**: Check `specs/000-product-baseline/spec.md` (or any active feature spec) during `/speckit-bug-fix` if task card interaction behavior is specified there.

## Open Questions

- [NEEDS CLARIFICATION: When you tapped an AI-scheduled task on Today's Schedule, did nothing happen at all, did the sheet open blank, or were you trying to view Days 2–7 of the 7-day regimen in addition to today's tasks?]
