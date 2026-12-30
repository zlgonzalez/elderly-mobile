# Feature Specification: Caregiver Add Resident & Family-Approved Resident Access

**Feature Branch**: `017-caregiver-add-resident`  
**Created**: 2026-12-30  
**Status**: Draft  
**Input**: User description: "Support adding a new resident for a caregiver. Ensure that everything necessary is done in elderly-microservices as well if the capabilities on the backend still don't exist. Fix the resident switch capability to only show residents associated with the caregiver, but let a new caregiver add an existing resident (even the demo resident) but the family of the resident should be notified and approve this addition before it is enabled. For the demo residents, let the addition be allowed automatically. Come up with an intuitive design for adding residents."

> **Scope note**: This is a coordinated, cross-repository feature. This document (in `elderly-mobile`) is the primary, user-experience-centric specification. The companion specification in `elderly-microservices` (`specs/017-caregiver-add-resident/spec.md`) defines the server-side capabilities this experience depends on.

## Clarifications

### Session 2026-12-30

- Q: When a non-demo resident has no family member on file who can approve, how should a caregiver get access? → A: Blocked: no request can be made until a family member is linked to the resident; the caregiver is told to ask a family member to register first.
- Q: Once a resident's family exists, is one family member's approval enough, or must every approved family member agree? → A: Any one approved family member can approve or decline, and that single decision settles the request (any family member can still remove the caregiver later).
- Q: If family removes a caregiver who originally created the resident, should removal always take effect? → A: Yes, removal always takes effect, even for the creator; the resident's records stay with the resident for future caregivers.
- Q: For a resident belonging to a care institution, who is notified and can approve a standalone caregiver's request? → A: Family decides alone; the institution's caregivers are notified when access is approved but have no veto.
- Q: After approval, should the caregiver see the resident's history from before they joined? → A: Yes, the approved caregiver sees the resident's full history, the same as the creator.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A new caregiver sees only their own residents and is guided to add their first one (Priority: P1)

A caregiver who has just signed up opens the app and has no residents yet. Instead of seeing someone else's residents (or an unexplained error screen), they see a friendly "Add your first resident" welcome. From then on, the resident switcher only ever lists residents the caregiver is actually allowed to care for.

**Why this priority**: Today a new caregiver can switch among residents they have no access to, and every action then fails with "forbidden". This is both confusing and a privacy-expectation problem. Fixing it is the foundation for every other story.

**Independent Test**: Sign up as a brand-new caregiver. Verify no resident names, photos, or data from other people appear anywhere (home, tabs, switcher), and that a clear "Add your first resident" call to action is shown. Then sign in as a seeded caregiver with residents and verify the switcher lists exactly those residents.

**Acceptance Scenarios**:

1. **Given** a newly signed-up caregiver with no residents, **When** they open the app, **Then** every resident-dependent area shows a single welcoming empty state ("You're not caring for anyone yet") with a primary "Add a resident" action, and no other person's name, photo, or data is shown.
2. **Given** a caregiver who cares for 2 residents, **When** they open the resident switcher, **Then** exactly those 2 residents are listed, with the current one marked, and no other residents appear.
3. **Given** a caregiver with a pending (not yet approved) request for a resident, **When** they open the switcher, **Then** that resident appears in a separate "Waiting for approval" group, is not selectable, and shows no clinical data.
4. **Given** a caregiver whose access to a resident is removed (for example, revoked by family), **When** the app next refreshes, **Then** that resident disappears from the switcher and, if they were the active resident, the app switches to another of the caregiver's residents or to the empty state.
5. **Given** the app is running in live mode, **When** the switcher is shown, **Then** it never falls back to built-in sample residents.

---

### User Story 2 - A caregiver adds a brand-new resident (Priority: P1)

A caregiver who is caring for someone not yet in the system adds that person with a short, forgiving guided form, and can immediately start caring for them (including generating their first 7-day regimen).

**Why this priority**: This is the primary way a standalone caregiver gets started; without it the app is unusable for new caregivers.

**Independent Test**: As a new caregiver, complete "Add someone new" using only first name, last name, and date of birth. Verify the resident appears in the switcher, becomes the active resident, and the "Generate 7-Day Regimen" action works for them.

**Acceptance Scenarios**:

1. **Given** the caregiver chooses "Add someone new", **When** they enter first name, last name, and date of birth and confirm, **Then** the resident is created, becomes the active resident, and a success message offers "Generate their first 7-day regimen" as a next step.
2. **Given** the form, **When** the caregiver has filled only the required essentials, **Then** the "Save" action is available and all other details (care needs, interests, conditions, allergies) are clearly optional and can be completed later from the resident's profile.
3. **Given** the caregiver chooses to add optional care details (cognitive stage, physical ability, motor limitations, interests, conditions, allergies), **When** they save, **Then** those details are stored and used for regimen personalization.
4. **Given** invalid input (missing name, future date of birth, unrealistic age), **When** the caregiver tries to continue, **Then** the problem is explained inline next to the field in plain language and nothing is lost.
5. **Given** an unreliable connection, **When** saving fails, **Then** the entered information is preserved, a clear retry option is shown, and the resident is never created twice by retrying.
6. **Given** the caregiver is part way through the form, **When** they back out, **Then** they are asked to confirm before discarding what they typed.

---

### User Story 3 - A caregiver requests to add an existing resident, and family approves (Priority: P1)

A caregiver who is caring for someone who already exists in the system (because family or another caregiver registered them) finds that person and asks for access. The resident's family is notified and must approve before the caregiver can see or do anything for that resident.

**Why this priority**: Residents' health information is sensitive. Letting a caregiver attach themselves to an existing resident without the family's consent would be a privacy failure; this story delivers the consent flow that makes "add an existing resident" safe.

**Independent Test**: As caregiver A, find an existing (non-demo) resident by name and date of birth and request access. Verify A sees only "Waiting for family approval" with no resident data. As a family member of that resident, verify a notification arrives, review the request, approve it, and verify A can now see and care for the resident. Repeat with "decline" and verify A is told and gains no access.

**Acceptance Scenarios**:

1. **Given** the caregiver chooses "Find an existing resident", **When** they enter the resident's full name and date of birth and the details match exactly one resident, **Then** a confirmation card shows only limited identifying details (first name, last initial, age, photo) and a "Request access" action.
2. **Given** the details do not match anyone, **When** the caregiver searches, **Then** a neutral "We couldn't find a match" message is shown that does not reveal whether near-matches exist, and offers "Check the details" and "Add someone new" instead.
3. **Given** the caregiver confirms a match, **When** they send the request (optionally stating their role, e.g. "Visiting nurse"), **Then** the request is recorded, the caregiver sees "Waiting for family approval" with the date sent, and no resident data becomes accessible.
4. **Given** a pending request, **When** a family member of that resident opens the app, **Then** they are shown a prominent, actionable notice describing who is asking (caregiver name, stated role, when), with clear "Approve" and "Decline" actions and an explanation of what access approval grants.
5. **Given** a pending request, **When** family members are not in the app, **Then** each approved family member of the resident is also notified by email with a link that opens the request in the app.
6. **Given** a family member approves, **When** the caregiver next opens the app (or is notified), **Then** the resident moves from "Waiting for approval" into the caregiver's resident list and is selectable with full care access.
7. **Given** a family member declines (optionally with a reason), **When** the caregiver next opens the app, **Then** they see "Your request wasn't approved" (with the reason if given), the resident does not appear in their list, and they are not told which family member declined.
8. **Given** multiple family members could decide, **When** one of them decides, **Then** the request is resolved for everyone, and other family members see it as already decided, who decided and when.
9. **Given** a request has been pending for 14 days with no decision, **When** that time passes, **Then** it expires, the caregiver is told, and they may request again.
10. **Given** a pending request, **When** the caregiver cancels it, **Then** it is withdrawn and family can no longer act on it.

---

### User Story 4 - A caregiver instantly adds a demo resident (Priority: P2)

A caregiver exploring or demonstrating the app can add one of the sample residents (such as Margaret Thompson) with a single tap and no approval, so that they can try the full experience.

**Why this priority**: Enables evaluation, demos, and training, but is not required for real-world care.

**Independent Test**: As a new caregiver, open "Add a resident", choose "Try a demo resident", pick Margaret, and verify she is in the switcher immediately and "Generate 7-Day Regimen" works with no approval step and no family notification.

**Acceptance Scenarios**:

1. **Given** the add-resident screen, **When** the caregiver looks at it, **Then** a clearly labeled "Try a demo resident" section lists the available demo residents with a "Demo" badge.
2. **Given** the caregiver taps "Add" on a demo resident, **When** the action completes, **Then** the resident is immediately available (no waiting state), selected as the active resident, and no family approval or notification is required.
3. **Given** the caregiver already has a demo resident, **When** they view the demo list, **Then** that resident shows "Added" and cannot be added twice.
4. **Given** a non-demo resident, **When** a caregiver looks at the demo list, **Then** that resident never appears there.

---

### User Story 5 - Family reviews and manages caregiver access (Priority: P2)

Family members can see who currently has access to their loved one, review any pending requests, and remove a caregiver's access at any time.

**Why this priority**: Consent is only meaningful if it can be reviewed and withdrawn.

**Independent Test**: As a family member, open the loved one's "Caregivers" area. Verify pending requests and current caregivers are listed, approve a request, then remove an approved caregiver and verify that caregiver loses access on their next refresh.

**Acceptance Scenarios**:

1. **Given** a family member, **When** they open the resident's "Caregivers" area, **Then** they see pending requests (with Approve/Decline) and current caregivers (with Remove access).
2. **Given** a family member removes a caregiver's access after confirming, **When** the caregiver next uses the app, **Then** the resident is gone from their list and any in-progress actions for that resident are refused with a clear message.
3. **Given** a family member who is not (or no longer) approved for the resident, **When** they try to view or decide requests, **Then** they are refused.

---

### Edge Cases

- A caregiver searches for a resident they already care for: the result says "Already in your care" and offers to switch to them.
- A caregiver already has a pending request for the same resident: the result shows the existing pending status instead of allowing a duplicate request.
- A caregiver was declined recently: they may re-request after a short cool-down (24 hours) to avoid repeated pestering of family.
- A resident has no family members on file who can approve: the caregiver is told that no one is available to approve and is guided to ask a family member to join first; no request is created.
- A caregiver repeatedly searches with incorrect details: lookups are rate-limited with a friendly "Please try again shortly" message to prevent guessing of residents.
- A caregiver floods the system with requests: a cap on simultaneous pending requests applies with a clear explanation.
- Two family members decide at the same moment: exactly one decision is recorded; the second sees "Already decided".
- A family member is removed from the resident while a request is pending: remaining approved family members can still decide; if none remain, the request cannot be approved and expires.
- The resident is both a demo resident and has real family attached: demo behavior (instant add) applies only to residents flagged as demo.
- Offline or poor connectivity at any step: no partial resident or request is created; the user sees what happened and can retry safely.
- The caregiver's own session expires mid-flow: after signing back in they return to the add-resident screen with their input preserved where possible.
- Accessibility: all steps are usable with large text, screen readers, and large touch targets suitable for older or less technical users.

### Edge Case Verification

Each key edge case has an explicit Given/When/Then automated check (see `tasks.md` `T043` and traceability matrix):

1. **Given** a caregiver searches for a resident they already care for, **When** lookup returns `already_yours`, **Then** the UI shows "Already in your care" with a "Switch to them" action.
2. **Given** a caregiver already has a pending request for a resident, **When** lookup returns `request_pending`, **Then** the UI displays the existing pending status and disables duplicate submission.
3. **Given** a caregiver was declined within 24 hours, **When** they attempt to re-request, **Then** the UI displays the remaining wait time (in hours, or minutes when under 1 hour).
4. **Given** a non-demo resident has no approved family member, **When** lookup returns `approval_available=false`, **Then** request submission is disabled and the UI offers "Check the details" and "Add someone new".
5. **Given** the caregiver exceeds the lookup rate limit (`429`), **When** the response arrives, **Then** the UI displays a plain-language retry countdown without crashing or losing form input.
6. **Given** the caregiver's session expires mid-way through "Add someone new", **When** they sign back in, **Then** they return to `/residents/add/new` with their draft fields intact.
7. **Given** a family member removes the caregiver's access while the caregiver has that resident active, **When** the caregiver next refreshes or acts, **Then** the resident is removed, active regimen polling stops, and the app switches to another accessible resident or the empty state.

## Requirements *(mandatory)*

### Functional Requirements

**Resident switcher & scoping**

- **FR-001**: In live mode, the resident list and switcher MUST show only residents the signed-in user is currently allowed to access.
- **FR-001a**: In live mode, the resident list and switcher MUST NOT fall back to built-in sample residents.
- **FR-002**: The app MUST NOT default the active resident to any resident the user does not have access to.
- **FR-002a**: When a caregiver has no accessible residents, resident-dependent screens MUST show an "Add a resident" empty state; when a family member has none, they MUST show a "No residents linked yet" empty state.
- **FR-003**: The switcher MUST list pending caregiver requests in a separate, non-selectable "Waiting for approval" group that reveals no clinical data.
- **FR-003a**: The switcher MUST remove residents as soon as the user's access ends on refresh.
- **FR-004**: The switcher MUST include an always-visible "Add a resident" action for caregivers.

**Adding a new resident**

- **FR-005**: Caregivers MUST be able to add a new resident by providing first name (1–100 characters), last name (1–100 characters), and date of birth (valid past date on or after 1900-01-01, age ≤ 120) as the only required fields.
- **FR-006**: Caregivers MUST be able to optionally provide cognitive stage (`mild`, `moderate`, or `severe`), physical ability, motor limitations, interests, conditions, allergies, and a short biography, at creation or later.
- **FR-007**: On creation success, the new resident MUST become the active resident in the caregiver's accessible list.
- **FR-007a**: On creation success, the confirmation screen MUST offer "Generate their first 7-day regimen" as the primary next action.
- **FR-008**: The app MUST validate resident creation fields before submission with plain-language inline messages.
- **FR-008a**: On network or server failure during creation, the app MUST preserve all entered data and provide a retry action.
- **FR-008b**: Retrying a failed creation submission MUST reuse the same client-generated submission identifier so a resident is never created twice.

**Requesting an existing resident**

- **FR-009**: Caregivers MUST be able to find an existing resident only by supplying the resident's full name and date of birth.
- **FR-009a**: The app MUST NOT offer browsing or partial-text searching of residents.
- **FR-010**: A unique lookup match MUST reveal only limited identifying information (first name, last initial, age, photo, demo flag) and MUST NOT reveal clinical or family details before approval.
- **FR-011**: A no-match, partial, or ambiguous lookup result MUST display a neutral "We couldn't find a match" message that does not disclose whether similar residents exist.
- **FR-012**: Caregivers MUST be able to submit an access request with an optional stated role (≤ 80 characters) and optional message (≤ 280 characters).
- **FR-012a**: Caregivers MUST be able to view their requests and statuses (`pending`, `approved`, `declined`, `expired`, `cancelled`).
- **FR-012b**: Caregivers MUST be able to cancel their own pending requests after confirmation.
- **FR-013**: A caregiver MUST have zero access to any resident data while a request is pending, declined, expired, or cancelled.
- **FR-013a**: Once approved, the caregiver MUST be able to view the resident's full existing history (assessments, nutrition, moods, memories, regimens), the same as the creating caregiver.
- **FR-014**: The app MUST prevent duplicate pending requests and requests for residents already in the caregiver's care, guiding the caregiver to the existing status or resident.
- **FR-014b**: The app MUST display a clear explanation when the 5-pending-request limit or 24-hour decline cool-down prevents a new request.
- **FR-014a**: For a non-demo resident with no approved family member able to approve, the app MUST NOT allow a request to be submitted (neither the creator caregiver nor any other caregiver can approve in the family's place); it MUST explain that a family member needs to register for the resident first and offer "Check the details" and "Add someone new" instead.

**Family notification & approval**

- **FR-015**: When a request is created for a non-demo resident, every approved family member of that resident MUST see an actionable in-app notice (caregiver name, stated role, time) and be able to open the request via email deep link after signing in.
- **FR-016**: Approved family members MUST be able to approve or decline (with optional reason ≤ 280 characters) a pending request from the app.
- **FR-016a**: When a request was already decided by another family member or expired, the app MUST display the settled status (including who decided and when for family) without crashing.
- **FR-017**: The caregiver MUST be notified in-app of request outcomes (`approved`, `declined`, `expired`, `removed`) without revealing which family member decided, and approval MUST take effect on refresh without further action.
- **FR-018**: Expired requests (after 14 days) MUST display their expired status to the caregiver so they may request again.
- **FR-018a**: When a standalone caregiver is approved for a resident who belongs to a care institution, the institution's caregivers MUST see an in-app notification of the newly approved access and MUST NOT see approve, decline, or block controls.
- **FR-019**: Approved family members MUST be able to view current caregivers for their loved one (name, stated role, access source, since when).
- **FR-019a**: Approved family members MUST be able to remove any caregiver's access (including the resident's creator) after confirmation, with immediate effect while keeping the resident's records intact.
- **FR-020**: Non-approved family members, caregivers, and admins MUST NOT be shown family decision or caregiver-removal controls, and any server refusal MUST be handled gracefully.

**Demo residents**

- **FR-021**: The "Add a resident" hub MUST present a "Try a demo resident" section listing demo residents with a "Demo" badge when demo residents are available, and tapping "Add" MUST grant immediate access and select the resident with no approval or family notification.
- **FR-022**: Only residents flagged as demo by the platform MUST appear in the demo section or use the instant-add path; already-added demo residents MUST display "Added".

**Intuitive experience**

- **FR-023**: "Add a resident" MUST open with a clear first choice between "Add someone new", "Find an existing resident", and "Try a demo resident", each with a one-line plain description.
- **FR-024**: Multi-step resident creation MUST display step progress and allow navigating back without losing entered input.
- **FR-024a**: Backing out of a dirty resident creation form MUST ask for confirmation before discarding input, and session expiry mid-flow MUST return to the form with draft input preserved.
- **FR-025**: All user-facing copy MUST use plain, non-clinical language understandable by non-technical users.
- **FR-025a**: All new screens and controls MUST support dynamic text scaling (up to 200%), screen-reader `Semantics` labels, WCAG 2.1 AA contrast (`#F2FAF5` palette), and minimum 48×48dp touch targets.
- **FR-026**: Status changes (approved, declined, expired, removed) MUST be reflected on app resume and via pull-to-refresh without requiring sign-out.

**Security, privacy & audit**

- **FR-027**: Lookup rate-limit responses (`429`) MUST be surfaced with a friendly wait message and never leak search inputs into client logs.
- **FR-028**: Lookups MUST NOT permit resident enumeration and caregiver views MUST NOT expose family members' identities.
- **FR-029**: When a caregiver's access is declined or removed, the app MUST immediately stop displaying that resident, cancel any active client-side regimen polling for that resident, and switch to another accessible resident or the empty state.

### Key Entities

- **Resident**: A person receiving care; has identity (name, date of birth), optional care profile, optional demo flag, and zero or more associated caregivers and family members.
- **Caregiver Access**: The relationship granting a caregiver the ability to view and care for a resident; created by creating the resident, by approval of a request, or by instant demo addition; can be removed.
- **Caregiver Access Request**: A caregiver's request to gain access to an existing resident; has status (waiting, approved, declined, expired, cancelled), stated role/message, timestamps, deciding family member, and optional reason.
- **Family Member**: An approved person linked to a resident who may receive notifications, approve or decline requests, and remove caregivers.
- **Notification**: A message to a family member (in-app and email) about a pending request, and to a caregiver about the outcome.
- **Demo Resident**: A resident flagged as available for instant addition for evaluation and training.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A brand-new caregiver can add their first resident and reach the "Generate 7-Day Regimen" action in under 2 minutes, with at least 90% of first-time testers completing it without help.
- **SC-002**: 100% of resident switcher entries and resident-dependent screens for a caregiver correspond to residents that caregiver can actually access; zero "forbidden" errors caused by selecting a listed resident.
- **SC-003**: A caregiver can request access to an existing resident in under 90 seconds, and a family member can find and decide on a request in under 30 seconds from opening the app.
- **SC-004**: 100% of non-demo access requests grant zero data access until family approval; 100% of declined, expired, cancelled, or removed accesses grant zero data access afterwards.
- **SC-005**: A demo resident can be added and used in under 15 seconds (3 taps or fewer from the switcher) with no approval step.
- **SC-006**: 95% of family notifications are delivered (in-app visible and email sent) within 1 minute of a request being created.
- **SC-007**: No lookup response ever allows a caregiver to learn about a resident without supplying that resident's exact full name and date of birth.
- **SC-008**: At least 90% of usability test participants (including participants aged 60+) rate the add-resident flow as "easy" or "very easy".

## Glossary

- **Resident**: The person receiving care (called "patient" in backend API URLs).
- **Limited details**: Only `id`, `display_name` (first name + last initial), `age`, `avatar_url`, and `is_demo` — revealed on lookup or pending requests before approval.
- **Waiting for approval**: Non-selectable group in the caregiver's resident switcher showing pending access requests with zero clinical data.
- **Approved family member**: A family user whose association to the resident was previously approved and who may approve/decline caregiver requests and remove caregivers.
- **Live mode**: Running with `USE_MOCK_DATA=false` against `elderly-microservices` (no built-in fixture fallback).

## Out of Scope

- Mobile push notifications (APNs/FCM) — notifications are in-app + email only.
- Inviting or registering new family members from the add-resident flow.
- Editing the platform-controlled demo flag from the mobile app.
- Changes to `kubo-agents` or `kubo-datastack`.

## Dependencies

- Companion backend capabilities implemented in `elderly-microservices` (`specs/017-caregiver-add-resident/contracts/`).
- Existing authentication (`authProvider`), `ApiClient`, and `AppConfig` infrastructure in `elderly-mobile`.
- Existing 7-day regimen flow (`regimen_flow_helper.dart` / `regimen_batch_provider.dart`) for the post-creation CTA and revocation cleanup.

## Document Map

[plan.md](./plan.md) (technical approach) → [research.md](./research.md) (decisions) → [data-model.md](./data-model.md) (entities & state) → [contracts/](./contracts/) (API consumption & navigation) → [quickstart.md](./quickstart.md) (validation M1–M7) → [tasks.md](./tasks.md) (work items with FR/SC traceability).

## Assumptions

- Any one approved family member of a resident may approve or decline a request; one decision resolves it (no unanimous approval requirement).
- Approval grants the caregiver the same care access as a caregiver who created the resident (view, record, and generate regimens), and may be revoked by any approved family member.
- Residents with institution affiliation follow the same family-approval flow when requested by a standalone caregiver; family alone decides, and the institution's caregivers are only notified after approval.
- "Notified" means both an in-app notice (visible on next app open and via refresh) and an email to each approved family member; mobile push notifications are out of scope for this version.
- Demo residents are identified by an explicit flag set by the platform (the three sample residents), and instant demo access does not notify demo family accounts.
- Requests expire after 14 days; a declined caregiver may re-request after 24 hours; a caregiver may have at most 5 pending requests at once.
- Family members must already be registered and associated with the resident; this feature does not invite new family members.
- Existing caregiver sign-in, resident profile, and regimen generation behavior are unchanged apart from the access scoping described here.
- This feature depends on the server-side capabilities defined in the companion `elderly-microservices` specification; `kubo-agents` and `kubo-datastack` require no changes.
