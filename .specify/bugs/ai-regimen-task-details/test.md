# Bug Verification: Unable to View Details of Scheduled AI Regimen Tasks on Today's Schedule

- **Slug**: ai-regimen-task-details
- **Tested**: 2026-12-30T16:02:00-08:00
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: partial

## Summary

Automated widget reproduction, unit tests, integration specs, and static analysis all passed (44/44 tests across 9 test files, 0 analyzer issues) with no regressions. Marked `partial` rather than `verified` because live interactive on-device reproduction (signing in, generating an AI 7-day regimen against the backend, applying it, and tapping the task on the physical Pixel 8a) was not executed during this automated verification run.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (automated widget equivalent) | `flutter test test/widget/care_tasks_test.dart` | pass | Verified AI regimen task opens `Activity Facilitation Guide` via `Details` button and task without `materials`/`steps`/`historicalConnection` opens via card tap |
| Reproduction (live on-device e2e) | Manual sign-in, AI generate, Apply, tap on Pixel 8a | skipped | Requires live interactive UI session against local backend; automated widget equivalent passed |
| New / updated tests | `flutter test test/widget/care_tasks_test.dart test/widget/regimen_a2ui_test.dart` | pass | 9/9 passed |
| Regression suite (care tasks & regimen) | `flutter test test/unit/care_tasks_test.dart test/integration/regimen_spec_test.dart test/integration/batch_regimen_spec_test.dart` | pass | 27/27 passed combined with widget tests |
| Regression suite (CodeGraph-affected) | `flutter test test/widget/activity_guide_test.dart test/widget/release_surface_lockdown_test.dart test/unit/production_hardening_adversarial_test.dart test/unit/telemetry_hardening_test.dart` | pass | 17/17 passed |
| Lint / static analysis | `flutter analyze lib/presentation/care_tasks/care_tasks_screen.dart lib/presentation/a2ui/regimen_a2ui_surface.dart test/widget/care_tasks_test.dart` | pass | No issues found (0.5s) |

## Output Excerpts

```text
00:01 +27: All tests passed!
00:01 +17: All tests passed!
Analyzing 3 items...
No issues found! (ran in 0.5s)
```

## Residual Risks

- Live on-device verification on the Pixel 8a against the local backend (`http://127.0.0.1:8080/api/v1`) has not yet been performed after the fix.
- If the user's underlying expectation also included viewing Days 2–7 of the applied 7-day regimen on Today's Schedule (rather than only today's scheduled tasks), that is a separate scope/UX enhancement not covered by this fix.

## Recommendation

Hold briefly for a quick manual smoke check on the connected Pixel 8a (`flutter run --flavor dev ...` → open Today's Schedule → tap any scheduled task or its `Details` button); once confirmed on-device, close the bug.
