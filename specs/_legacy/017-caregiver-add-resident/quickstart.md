# Quickstart: Validating Caregiver Add Resident (Mobile)

Validation guide for `elderly-mobile` connected to local `elderly-microservices`.

## Prerequisites

1. Start the local backend stack with demo data enabled:
   ```bash
   cd /Users/zlgonzalez/Documents/code/kubo/elderly-microservices
   ./scripts/dev_stack.sh --skip-cdc
   ```
   (API on `http://localhost:8080`, Mailpit on `http://localhost:8025`.)
2. Run static analysis and automated tests in `elderly-mobile`:
   ```bash
   cd /Users/zlgonzalez/Documents/code/kubo/elderly-mobile
   flutter analyze
   flutter test
   ```
3. Launch the mobile app in live mode (`--dart-define=USE_MOCK_DATA=false`).

## Validation Scenarios

### M1 — New caregiver empty state & scoped switcher (US1, SC-002)
1. Complete caregiver sign-up with a fresh email (grab 6-digit OTP from Mailpit).
2. Verify `/portal` and all tabs show "You're not caring for anyone yet" with **"Add a resident"** — zero sample/foreign resident names or photos appear.
3. Open the resident switcher → list is empty, "Add a resident" CTA is visible.

### M2 — Add a brand-new resident & generate regimen (US2, SC-001)
1. Tap **Add a resident → Add someone new**.
2. Try submitting with blank name or future DOB → verify inline plain-language errors and data preserved.
3. Enter `Eleanor`, `Vance`, `1942-05-14` and tap **Save** (skipping optional Step 2).
4. Verify success screen offers **"Generate their first 7-day regimen"**, tap it, and confirm 7-day regimen generation succeeds without `403`.
5. Repeat with airplane mode / retry to verify no duplicate resident is created.

### M3 — Find existing resident & family approval flow (US3, SC-003, SC-004, SC-007)
1. Sign in as a second new caregiver → **Add a resident → Find an existing resident**.
2. Search with wrong DOB or partial name → verify neutral "We couldn't find a match" message.
3. Search for a non-demo resident with an approved family member using exact name + DOB → verify limited confirmation card (first name + last initial, age, photo only).
4. Submit request with role `"Visiting nurse"` → verify switcher shows resident under **"Waiting for approval"** (non-selectable, zero clinical data).
5. Sign in as the resident's approved family member → verify prominent pending-request banner on Family Portal (and email in Mailpit with `/caregiver-requests/{id}` link) → tap **Approve**.
6. Return to the caregiver session and pull-to-refresh → verify resident moves into accessible list and full history is visible.

### M4 — No approved family member (FR-014a)
1. As caregiver B, search for Eleanor (created in M2 with no linked family).
2. Verify the app states no family member is linked to approve yet, disables request submission, and offers "Check the details" and "Add someone new".

### M5 — Demo resident instant add (US4, SC-005)
1. From the switcher, tap **Add a resident** → under **Try a demo resident**, tap **Add** on Margaret T. (≤3 taps total).
2. Verify immediate access (no waiting state, no notification in Sarah's family account) and Margaret shows **"Added"** on revisit.

### M6 — Family caregiver management & removal (US5, FR-019, FR-029)
1. As approved family, open resident's **Caregivers** screen → verify current caregivers and pending requests are listed.
2. Tap **Remove access** on a caregiver (including creator) and confirm.
3. Refresh the removed caregiver's app → verify the resident disappears and the app switches to another resident or empty state with zero dead-end `403` screens.

### M7 — Accessibility & mock-mode parity
1. Enable 200% system text scale and VoiceOver/TalkBack → walk through `/residents/add`, `/residents/add/new`, and `/residents/add/find` confirming no clipped text and all targets ≥48x48dp.
2. Run `flutter test` confirming all unit and widget tests pass in mock mode without network access.
