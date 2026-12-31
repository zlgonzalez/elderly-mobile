# Bug Fix: Unable to View Details of Scheduled AI Regimen Tasks on Today's Schedule

- **Slug**: ai-regimen-task-details
- **Fixed**: 2026-12-30T15:57:00-08:00
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Removed the restrictive `hasRichMontessori` tap gate on `CareTasksScreen` task cards so every scheduled task on Today's Schedule opens the **Activity Facilitation Guide** detail sheet, added clear card-level detail affordances (trailing chevron + explicit `Details` button for pending tasks), added a resilient native fallback card to `RegimenA2uiSurface.forTask` in case A2UI surface creation returns `null`, and added widget test coverage for opening task details.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `lib/presentation/care_tasks/care_tasks_screen.dart` | modified | Always wire `InkWell.onTap` to `_openTaskDetailSheet`, broaden `hasRichMontessori` to include `materialsTraySetup`/`scriptPrompt`/`dignityTip`/`safetyComfort`, add `clipBehavior: Clip.antiAlias`, trailing chevron, and `Details` button on pending cards |
| `lib/presentation/a2ui/regimen_a2ui_surface.dart` | modified | Added `fallbackBuilder` to `RegimenA2uiSurface` and `_TaskDetailFallbackCard` in `RegimenA2uiSurface.forTask` so task details render even if `_surface` is `null` |
| `test/widget/care_tasks_test.dart` | added test | Added widget test verifying opening `Activity Facilitation Guide` via `Details` button for AI regimen tasks and via card tap for tasks without `materials`/`steps`/`historicalConnection` |

## Diff Highlights

- `lib/presentation/care_tasks/care_tasks_screen.dart`:
  - `onTap: () => _openTaskDetailSheet(context, ref, task)` (previously gated by `hasRichMontessori ? ... : null`).
  - Added `Icons.chevron_right` to the card header row and `TextButton.icon(..., label: Text('Details'))` to the pending task action bar.
- `lib/presentation/a2ui/regimen_a2ui_surface.dart`:
  - `RegimenA2uiSurface.forTask` supplies `fallbackBuilder: (_) => _TaskDetailFallbackCard(task: task)` instead of returning `SizedBox.shrink()` when `_surface == null`.

## Tests Added or Updated

- `test/widget/care_tasks_test.dart::CareTasksScreen opens Activity Facilitation Guide for scheduled AI regimen tasks and tasks without materials/steps` — pins down opening the detail sheet via the `Details` button for AI-generated tasks (`a2ui_activity_detail_card`, materials, steps, and `Mark Completed`) and via card tap for tasks with empty `materials`/`steps`/`historicalConnection`.

## Local Verification

- Commands run: `flutter test test/widget/care_tasks_test.dart test/widget/regimen_a2ui_test.dart` → `9/9 passed`
- Commands run: `flutter analyze lib/presentation/care_tasks/care_tasks_screen.dart lib/presentation/a2ui/regimen_a2ui_surface.dart test/widget/care_tasks_test.dart` → `No issues found!`

## Deviations from Assessment

- Completed/skipped cards rely on full-card tap plus the header trailing chevron rather than an extra bottom `View Details` button row, keeping card vertical height compact so existing `CareTasksScreen` list layout and viewport tests remain unaffected.

## Follow-ups

- Run `/speckit-bug-test slug=ai-regimen-task-details` to run broader regression checks and record the verification report.
