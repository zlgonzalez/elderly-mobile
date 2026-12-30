# Contract: Navigation, Screen Flows & UI Accessibility (Mobile)

## GoRouter Routes (`lib/core/router/app_router.dart`)

| Route | Role Access | Screen | Notes |
|-------|-------------|--------|-------|
| `/residents/add` | Caregiver | `AddResidentHubScreen` | First choice: "Add someone new", "Find an existing resident", plus inline "Try a demo resident" section (when demos exist). |
| `/residents/add/new` | Caregiver | `CreateResidentScreen` | 2-step form (Step 1 required essentials, Step 2 optional care profile) + `PopScope` discard confirmation + success screen offering "Generate their first 7-day regimen". |
| `/residents/add/find` | Caregiver | `FindResidentScreen` | Exact full name + DOB lookup → neutral no-match OR limited confirmation card → optional role/note → "Waiting for family approval". |
| `/notifications` | Caregiver, Family, Admin | `NotificationsScreen` | In-app notification center with unread badge, "Mark all read", pull-to-refresh, and tap-to-open action (e.g., `/caregiver-requests/:id`). |
| `/caregiver-requests/:requestId` | Family (or Caregiver view of own) | `CaregiverRequestReviewScreen` | Deep-link target from family emails. Requires sign-in first (post-login redirect preserved). Family sees caregiver name, stated role, message, what approval grants, and Approve / Decline buttons. |
| `/residents/:patientId/caregivers` | Family | `FamilyCaregiversScreen` | Pending requests (Approve/Decline) + Current caregivers (name, role, source, since, "Remove access" with confirmation dialog) + Recent decisions. |

## Resident Switcher Anatomy (`ResidentSwitchModal`)

1. **Header**: "Switch resident" + close button (≥48x48dp).
2. **Accessible residents section**: Only `roster.accessible` residents. Active resident highlighted; shows optional `"Demo"` pill when `resident.isDemo == true`. Never falls back to `ResidentFixtures` in live mode.
3. **"Waiting for approval" section** (caregivers only, shown when `roster.pendingRequests.isNotEmpty`): Non-selectable tiles showing limited details (`displayName`, `age`, "Sent {date}", `"Cancel"` action with confirmation). Zero clinical data.
4. **Always-visible footer CTA** (caregivers only, FR-004): Full-width primary button **"Add a resident"** (≥48dp height) → pushes `/residents/add`.

## Empty State (`NoResidentsEmptyState`)

Shown across all resident-dependent tabs (`/portal`, `/tasks`, `/memories`, `/mood`, `/health`, `/guide`) whenever `activeResidentProvider == null`:
- **Caregiver**: Friendly illustration, "You're not caring for anyone yet", one-line explanation, primary CTA **"Add a resident"** (→ `/residents/add`), and if they have pending requests, a compact "Waiting for approval" card showing status + pull-to-refresh.
- **Family**: "No residents linked yet" with guidance to request family association.

## Accessibility & Mobile Design Checklist (Constitution & FR-025)

- Every button, list tile, chip, and icon action ≥ **48x48dp** touch target with ≥ **8dp** spacing.
- WCAG 2.1 AA contrast on the calming `#F2FAF5` palette (`AppColors`).
- `Semantics` labels on all icon buttons, status badges, and resident cards.
- Dynamic text scaling supported (`TextScaler` without fixed-height overflows; `SingleChildScrollView` / `ListView.builder`).
- Pull-to-refresh (`RefreshIndicator`) on dashboard, notifications, and family caregivers screens; automatic refresh on `AppLifecycleState.resumed`.
