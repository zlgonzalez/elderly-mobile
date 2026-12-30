# Research: Caregiver Add Resident & Family-Approved Resident Access (Mobile)

All Technical Context unknowns are resolved below. No `NEEDS CLARIFICATION` items remain.

## R1 — Scoping the Resident Switcher & Empty State Without Breaking Existing Screens

- **Decision**: Introduce `ResidentRosterNotifier` (`residentRosterProvider`) backed by `ResidentRepository.getResidents()` and `CaregiverAccessRepository.listMyRequests()`, exposing `ResidentRosterState(accessible: List<Resident>, pendingRequests: List<CaregiverAccessRequest>, isLoading, error)`. In live mode (`!AppConfig.useMockData`), `ResidentNotifier` never falls back to `ResidentFixtures`; when `accessible` is empty, `activeResidentProvider` (`Resident?`) is `null` and resident-dependent shells render a unified `NoResidentsEmptyState` ("You're not caring for anyone yet" + primary "Add a resident" CTA for caregivers; "No residents linked yet" for family).
- **Rationale**: Today `ResidentSwitchModal` hardcodes `ResidentFixtures.allResidents` and `ResidentNotifier` defaults `_lastSelectedResidentId` to `ResidentFixtures.margaretThompson.id`, causing brand-new caregivers to see foreign residents and receive `403 forbidden` on every action. Keeping a `Resident?` active state (with a compatibility selector for tests in mock mode) eliminates fixture leakage while preserving existing mock-mode widget tests.
- **Alternatives considered**: Keeping `Resident` non-nullable with a sentinel "empty" `Resident` object (error-prone; screens might accidentally call backend APIs with a dummy UUID).

## R2 — Intuitive "Add a Resident" Information Architecture (Accessibility-First)

- **Decision**: Dedicated GoRouter flow rooted at `/residents/add` ("Add a resident" hub) presenting three clear, high-contrast cards (minimum 48dp touch targets, `#F2FAF5` palette, large typography, `Semantics` labels):
  1. **Add someone new** → `/residents/add/new` — 2-step progressive form:
     - Step 1 (Required): First name, Last name, Date of birth (native date picker + manual `YYYY-MM-DD` friendly input), with inline plain-language validation. Save is enabled as soon as Step 1 is valid ("Save now" or "Add care details (optional) →").
     - Step 2 (Optional): Cognitive stage (`mild | moderate | severe`), physical ability, motor limitations chips, interests, conditions, allergies, short biography.
     - Success screen: Confirms creation, selects the new resident as active, and offers primary CTA **"Generate their first 7-day regimen"** (navigating directly to `/tasks` and triggering the regimen flow) + secondary "Go to dashboard".
  2. **Find an existing resident** → `/residents/add/find` — Exact full name + date of birth form → neutral "We couldn't find a match" (with "Check the details" and "Add someone new") OR limited confirmation card (first name + last initial, age, photo, demo badge if demo) → optional stated role (≤80) & short note (≤280) → "Request access" → confirmation screen showing "Waiting for family approval". If `approval_available == false`, explains that a family member must register first and offers "Check the details" / "Add someone new".
  3. **Try a demo resident** — Inline section on `/residents/add` (when `GET /patients/demo` returns non-empty list) showing each demo resident with a `"Demo"` badge and single-tap `"Add"` (or `"Added"` disabled state), completing in ≤3 taps from the switcher (SC-005).
- **Back-navigation & draft safety**: Wrap `/residents/add/new` in `PopScope(canPop: false)` when dirty to prompt "Discard unsaved details?" before losing input (FR-024). Keep draft state in a Riverpod `StateProvider` scoped to the flow so session expiry re-auth can return to `/residents/add/new` with input preserved.
- **Alternatives considered**: Putting all fields on a single long scrolling form (overwhelming for 60+ users; hurts SC-001/SC-008); using bottom sheets for multi-step forms (poor keyboard handling on small phones).

## R3 — Client-Side Idempotency for Resident Creation

- **Decision**: Generate a UUID v4 `idempotencyKey` once when the user initiates a new draft in `AddResidentDraftNotifier` (using `crypto` / `Random.secure()` — zero new packages needed). Send it in the `Idempotency-Key` header on `POST /api/v1/patients/`. Keep the same key across retries until the user starts a fresh resident or edits the payload (editing the payload regenerates the key so the backend never returns `409 idempotency_key_reuse` on intentional edits).
- **Rationale**: Satisfies FR-008 (retries after timeout never double-create) while avoiding adding a `uuid` package dependency (Constitution: keep dependencies minimal).

## R4 — Repository Pluggability & Refresh Semantics

- **Decision**: Add two new abstract repository interfaces with both `Http*` and `Mock*` implementations (Constitution Principle II):
  - `CaregiverAccessRepository` (`HttpCaregiverAccessRepository` + `MockCaregiverAccessRepository`) covering lookup, demo list/add, access requests (create/list/cancel), and family management (list access/approve/decline/remove).
  - `NotificationRepository` (`HttpNotificationRepository` + `MockNotificationRepository`) covering list (`unread_count`), mark read, mark all read.
  - Extend `ResidentRepository` with `createResident(CreateResidentInput, {String? idempotencyKey})` and `accessSource` / `isDemo` parsing on `getResidents()`.
- **Refresh without sign-out (FR-026)**: Refresh `residentRosterProvider` and `notificationsProvider` on: (a) app resume (`WidgetsBindingObserver.didChangeAppLifecycleState(AppLifecycleState.resumed)`), (b) pull-to-refresh on home/portal/notifications/caregivers screens, and (c) immediately after any create, demo-add, approve, decline, cancel, or remove mutation.

## R5 — Deep Linking & Family Actionability

- **Decision**: Add GoRouter route `/caregiver-requests/:requestId` (matching the backend email link `{APP_LINK_BASE_URL}/caregiver-requests/{request_id}`). If the user is not signed in, `AppRouter` stores the intended `from` path and redirects to `/login`, then returns directly to `/caregiver-requests/:requestId` after login. In-app, family members also see a prominent top banner on `FamilyPortalScreen` whenever unread `caregiver_access.requested` notifications exist, plus a bell icon with unread badge in `ResidentHeader` / `SidebarNav` opening `/notifications`, and a "Caregivers" management entry on the resident profile opening `/residents/:patientId/caregivers`.
- **Rationale**: Meets SC-003 (family can find and decide on a request in under 30 seconds from opening the app) and honors email links requiring sign-in first.

## R6 — Revocation & Forbidden Recovery

- **Decision**: When any resident-scoped call returns `403` (or when a roster refresh no longer contains the currently active resident ID), `ResidentRosterNotifier` removes that resident, shows a non-alarming SnackBar ("Access to this resident has ended"), cancels/clears any active client-side regimen batch polling for that resident, and switches to the next accessible resident or to `null` (empty state).
- **Rationale**: Satisfies FR-003, FR-029, and SC-002 (zero dead-end "forbidden" screens).
