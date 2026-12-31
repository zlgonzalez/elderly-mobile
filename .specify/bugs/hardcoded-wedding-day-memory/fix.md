# Bug Fix: Hard-Coded "Wedding Day 1965" Latest Memory on Resident Profile Home

- **Slug**: hardcoded-wedding-day-memory
- **Fixed**: 2026-12-30T16:28:00-08:00
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Replaced the hard-coded `"Wedding Day 1965"` placeholder in `FamilyPortalScreen`'s **Latest Memory** card with live resident-scoped data from `memoryBoxProvider`, including loading and empty states, format-specific icons, and pull-to-refresh memory reloading.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `lib/presentation/family_portal/family_portal_screen.dart` | modified | Watched `memoryBoxProvider`, selected the resident's newest `MemoryItem` by `date`, refreshed memories on pull-to-refresh, and rendered dynamic title/date/`sharedBy`/icon with loading and empty states |
| `test/widget/family_portal_test.dart` | added tests | Added widget tests verifying custom resident memories and empty-memory state never display hard-coded `"Wedding Day 1965"` |

## Diff Highlights

- `lib/presentation/family_portal/family_portal_screen.dart`:
  - Watches `memoryBoxProvider` and computes `latestMemory` as the most recent `MemoryItem` by `date`.
  - Replaces static `'Wedding Day 1965'` / `'June 11, 1965 · Shared by Sarah'` with `_memoryFormatIcon(latestMemory.format)`, `latestMemory.title`, and `_formatMemorySubtitle(latestMemory)`, plus loading and `'No memories shared yet'` empty states.

## Tests Added or Updated

- `test/widget/family_portal_test.dart::FamilyPortalScreen renders active resident latest memory instead of hardcoded Wedding Day 1965` — pins down selecting the newest memory for the active resident and ensuring `'Wedding Day 1965'` is absent.
- `test/widget/family_portal_test.dart::FamilyPortalScreen renders empty state when resident has no memories` — pins down `'No memories shared yet'` empty state when the resident has no memories.

## Local Verification

- Commands run: `flutter test test/widget/family_portal_test.dart test/platform/ios_family_portal_test.dart test/platform/android_family_portal_test.dart test/widget/server_settings_modal_test.dart` → `8/8 passed`
- Commands run: `flutter analyze lib/presentation/family_portal/family_portal_screen.dart test/widget/family_portal_test.dart` → `No issues found!`

## Deviations from Assessment

None.

## Follow-ups

- Run `/speckit-bug-test slug=hardcoded-wedding-day-memory` to validate the fix and record the verification report.
- Separately replace the remaining static prototype cards on `FamilyPortalScreen` (`WellbeingAlertBanner` and `Recent Mood`) if live data wiring is desired.
