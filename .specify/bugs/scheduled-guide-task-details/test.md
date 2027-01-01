# Bug Verification: Guide Tab Activity Details Stripped When Scheduled to Today's Schedule

- **Slug**: scheduled-guide-task-details
- **Tested**: 2026-12-30T17:06:00-08:00
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: partial

## Summary

Automated unit, widget, integration, race-detector, and static analysis checks passed across both `elderly-mobile` (30/30 tests, 0 analyzer issues) and `elderly-microservices` (`go vet` and `go test -race ./internal/activity/...`). Marked `partial` because live interactive on-device end-to-end verification (restarting the local Go server and scheduling a Guide tab card on the Pixel 8a against Postgres) was not executed during this automated verification run.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (automated HTTP + widget + Go service equivalent) | `flutter test test/unit/care_tasks_test.dart test/widget/activity_guide_test.dart` + `go test -race ./internal/activity/...` | pass | Verified all 8 Montessori fields serialize in `POST /activities/items`, preserve on `ActivityCard` scheduling, and persist on `CreateActivityItem` |
| Reproduction (live on-device e2e) | Restart local `elderly-microservices`, schedule Guide card on Pixel 8a, inspect Details after reload | skipped | Requires restarting local backend server and interactive UI driving on device |
| New / updated mobile tests | `flutter test test/unit/care_tasks_test.dart test/widget/activity_guide_test.dart test/widget/care_tasks_test.dart` | pass | Included in 30/30 run |
| Regression suite (mobile regimen & A2UI) | `flutter test test/widget/regimen_a2ui_test.dart test/integration/regimen_spec_test.dart test/integration/batch_regimen_spec_test.dart` | pass | 30/30 passed combined |
| Mobile static analysis | `flutter analyze lib/data/repositories/http_care_tasks_repository.dart lib/presentation/activity_guide/widgets/activity_card.dart test/unit/care_tasks_test.dart test/widget/activity_guide_test.dart` | pass | No issues found (0.5s) |
| Backend vet & race tests | `cd ../elderly-microservices && go vet ./internal/activity/... && go test -race ./internal/activity/...` | pass | `ok github.com/zlgonzalez/elderly-care/internal/activity 1.886s` |

## Output Excerpts

```text
00:01 +30: All tests passed!
Analyzing 4 items...
No issues found! (ran in 0.5s)
ok  	github.com/zlgonzalez/elderly-care/internal/activity	1.886s
```

## Residual Risks

- Existing rows already saved in Postgres before this fix (e.g., previously scheduled manual Guide items with `materials = null` and `steps = null`) will remain without those fields; newly scheduled Guide activities after restarting `elderly-microservices` will persist all details.
- Live on-device smoke verification against the restarted local backend has not yet been run.

## Recommendation

Restart your local `elderly-microservices` server, schedule an activity from the Guide tab on the Pixel 8a, and open **Details** on Today's Schedule to confirm all steps, materials, and guidance render cleanly; then ship both repositories.
