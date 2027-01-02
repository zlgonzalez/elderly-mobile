# Product Baseline Specification: Kubo Elderly Mobile (Montessori Care App)

**Feature ID**: `000-product-baseline`  
**Status**: Canonical Living Baseline (Reverse-Engineered from Shipped Code)  
**Architectural Companion**: `.specify/memory/blueprint.md`

> This specification is the canonical behavioral source of truth ("What") for currently shipped functionality. Implementation structure, file paths, frameworks, and subsystem dependencies live in `.specify/memory/blueprint.md`.

---

## 1. User Roles & Actors

| Role | Description | Key Capabilities |
| :--- | :--- | :--- |
| **Family Member** (`familyMember`) | Relative linked to a resident profile | Sign in (demo or credentials), read-only view of Family Portal, Their Story, Memory Box, Mood Journal, Care Tasks, Health & Vitals, and Activity Guide; ask Kubo AI; view notifications and approve/decline/remove caregiver access requests. Clinical and care write controls are hidden on the client to match backend read-only RBAC (`GET`-only on clinical/care domains). |
| **Visiting Caregiver** (`visitingCaregiver`) | Care staff member supporting residents | Full care, clinical, memory, mood, vitals, nutrition, task, regimen generation/refinement, resident onboarding/lookup, and AI workflows with caregiver attribution on recorded entries |
| **Administrator** (`admin`) | Facility/platform administrator | Full access across resident profiles, demo resets, resident onboarding, and care/clinical workflows |

*(Note: Client-side `GoRouter` route guards enforce both authentication and role boundaries matching backend Casbin RBAC: caregiver/admin-only routes `/residents/add*` redirect `familyMember` to `/portal`, while family-only caregiver-management routes `/residents/:patientId/caregivers` and `/caregiver-requests/:requestId` redirect non-family roles to `/portal`.)*

---

## 2. Domain 1: Authentication, Session Access & Server Configuration

### Requirements

- **FR-001 (Authentication Gate & Release Root Entry):** Unauthenticated users MUST be redirected to the credential Sign-In entry screen (`/`) when attempting to access any protected care tab or resident story screen. Authenticated users navigating to Sign-In, Sign-Up, or Demo Login MUST be redirected to the Family Portal. In release builds, Demo Login and Server Settings MUST be hidden and unreachable by direct navigation (debug-only via `kDebugMode && allowDevTools`).
- **FR-002 (Demo Profile Login — Debug Only):** In debug builds with developer tools enabled, the application MAY present available demo accounts (with resident linkage and role metadata) and allow one-tap sign-in into a selected demo profile.
- **FR-003 (Credential Login & Fail-Closed Error Handling):** Users MUST be able to sign in with username/email and password. In live (non-mock) mode, invalid credentials, network errors, or timeouts MUST fail closed—keeping the user unauthenticated and displaying a user-facing error message without ever falling back to mock authentication or synthetic clinical fixtures.
- **FR-004 (Server-Side Logout Revocation & Local Wipe):** Authenticated users MUST be able to sign out, attempting server-side token revocation (`POST /api/v1/auth/logout`, tolerating `404`/`501`/offline errors gracefully) while unconditionally wiping all locally persisted tokens and session state and returning to `/`.
- **FR-005 (Environment, HTTPS Enforcement & Mock/Live Mode):** The application MUST support `dev`, `uat`, and `prod` build flavors (`com.kubocare.app.dev`, `com.kubocare.app.uat`, `com.kubocare.app`) and `Local Dev`, `UAT / Staging`, and `Production` environment presets. All non-debug environments and release builds MUST enforce `https://` transport globally (disabling Android cleartext traffic globally, allowing loopback cleartext only in debug builds, and enforcing strict iOS ATS).
- **FR-006 (Configurable API Base URL — Debug Only):** In debug builds with developer tools enabled, developers MUST be able to open Server Settings to view, test, save, or reset a custom API base URL.
- **FR-007 (URL Normalization & Validation):** Custom server URLs MUST be validated before testing or saving: empty strings, non-HTTP(S) schemes, and inputs containing spaces MUST be rejected with a clear validation message, and non-debug/release environments MUST reject non-`https://` URLs.
- **FR-008 (Token Wipe on Base URL Change):** Saving or resetting a custom API base URL in debug builds MUST immediately wipe all stored authentication tokens and active session state before any request is issued to the new host.

### Acceptance Scenarios

- **Given** an unauthenticated user attempts to open Care Tasks or Their Story, **When** navigation resolves, **Then** the user is redirected to the Demo Login screen.
- **Given** a user enters `192.168.1.50` in Server Settings and taps Save, **When** validation succeeds, **Then** the URL is normalized to `http://192.168.1.50:8080/api/v1`, persisted locally, and active demo/resident data is refreshed.
- **Given** a user enters `http://bad host` in Server Settings, **When** they tap Test Connection or Save, **Then** the form blocks submission and displays `Server URL cannot contain spaces`.

---

## 3. Domain 2: Resident Profiles, Family Portal & Their Story

### Requirements

- **FR-009 (Active Resident Switching):** Authenticated users MUST be able to switch between available resident profiles (including demo profiles Margaret, Robert, and Dorothy in mock mode) and have all care, clinical, mood, memory, and activity views update to the selected resident.
- **FR-010 (Demo State Reset):** Users MUST be able to reset demo data from the resident switcher, restoring default tasks, memories, vitals, meals, moods, and resident attributes.
- **FR-011 (Their Story Life Portrait):** Users MUST be able to open a dedicated full-screen Their Story view displaying the active resident's biography, personal quote, education, interests, life milestones timeline, medical conditions, allergies, and emergency/family contacts.
- **FR-012 (Family Portal Overview, Latest Memory, Recent Mood & Wellbeing Alerts):** The Family Portal MUST present the resident header, a wellbeing alert banner dynamically bound to the active resident's low-intake meals (navigating to Health & Vitals on tap), a Recent Mood card dynamically bound to the active resident's latest mood entry (navigating to Mood Journal on tap), at-a-glance care/activity summary cards, and a **Latest Memory** card bound dynamically to the active resident's newest memory (rendering a loading or `"No memories shared yet"` empty state when the resident has no memories rather than hard-coded demo text).
- **FR-013 (Responsive Shell Navigation):** The application MUST provide 6 primary care destinations (Family Portal, Memory Box, Mood Journal, Care Tasks, Health & Vitals, Activity Guide), adapting between a persistent sidebar on wide viewports and bottom navigation on compact viewports, while preserving tab state across switches.

### Acceptance Scenarios

- **Given** an authenticated user is viewing Margaret's Family Portal, **When** they switch to Robert via the Resident Switcher, **Then** the active resident context updates to Robert across all six primary tabs.
- **Given** an authenticated user views the Family Portal for a resident whose memories do not include `"Wedding Day 1965"` (or who has no memories yet), **When** the Latest Memory card renders, **Then** it displays that resident's actual newest memory (or `"No memories shared yet"`) and never displays hard-coded `"Wedding Day 1965"`.
- **Given** an authenticated user taps Their Story, **When** the screen opens, **Then** the resident's biography, milestones, interests, conditions, and allergies are displayed.

---

## 4. Domain 3: Care Tasks & Weekly Montessori Regimen Planning

### Requirements

- **FR-014 (Care Task Management):** Users MUST be able to view care tasks for the active resident, filter tasks by category (`Physical`, `Activity`, `Social`, `Purposeful`), create new tasks (including scheduling activities from the Montessori Activity Guide while preserving full facilitation metadata: `montessoriDomain`, `materials`, `materialsTraySetup`, `steps`, `scriptPrompt`, `dignityTip`, `historicalConnection`, and `safetyComfort`), and update task status across `pending`, `inProgress`, `completed`, and `skipped` (with optional completion attribution, notes, or skip reason).
- **FR-015 (Weekly Regimen Generation & Lifecycle Phases):** Users MUST be able to generate a personalized 7-day Montessori regimen for the active resident, tracking generation progress through `idle`, `retrieval`, `synthesis`, `refinement`, `scoring`, and `completed` phases, and capturing resident cognitive/physical capabilities when needed.
- **FR-016 (Asynchronous Batch Regimen Jobs):** Users MUST be able to enqueue weekly regimen generation or refinement as an asynchronous background batch job (`queued`, `in_progress`, `completed`, `failed`, `canceled`), view live job progress in a persistent banner across Care Tasks and Activity Guide, cancel an active job, or dismiss a finished job. Only one active batch job per resident MUST be permitted at a time; conflicting requests MUST surface a conflict error referencing the active job.
- **FR-017 (Regimen Preview, Iterative Refinement & Immediate Baseline Fallback):** Generated regimens MUST support previewing activities grouped by day (days 1–7) alongside synthesis notes and clinical scorecard metrics, submitting natural-language refinement instructions, or falling back to an immediate clinical baseline plan when needed.
- **FR-018 (Clinical Safety & Low-Score Gates):**
  - A regimen plan flagged with `emergencyEscalationRequired` or containing a `CRITICAL`, `EMERGENCY`, or `ESCALAT` safety flag MUST be treated as having a critical safety block.
  - A regimen plan with a clinical scorecard `compositeScore < 70` MUST require explicit low-score confirmation (`acknowledgeLowScore`) before being applied to the resident's schedule.

### Acceptance Scenarios

- **Given** a resident has no active batch job, **When** a caregiver enqueues weekly regimen generation, **Then** the job enters `queued`/`in_progress`, displays a progress banner, and upon `completed` allows opening the 7-day regimen preview.
- **Given** a generated regimen has a clinical scorecard composite score of `62`, **When** the caregiver attempts to apply the plan, **Then** the system flags `requiresLowScoreConfirmation` and requires explicit acknowledgment before applying tasks.
- **Given** a caregiver updates a care task status to `skipped` with a skip reason, **When** saved, **Then** the task reflects `skipped` status in the resident's task list.

---

## 5. Domain 4: Health Vitals & Meal/Nutrition Tracking

### Requirements

- **FR-019 (Health Vitals Recording & History):** Users MUST be able to view historical vital signs (blood pressure, heart rate, temperature, optional weight, mobility level, pain level, recorder, and clinical notes) and record new vital-sign readings for the active resident.
- **FR-020 (Abnormal Vitals Clinical Thresholds):** A recorded vital sign MUST be flagged as abnormal whenever ANY of the following thresholds is met:
  - Systolic blood pressure `>= 140` mmHg or diastolic blood pressure `>= 90` mmHg,
  - Heart rate `> 100` bpm or `< 55` bpm,
  - Temperature `> 100.4` °F or `< 96.0` °F,
  - Pain level `>= 7`.
- **FR-021 (Food Library & Custom Foods):** Users MUST be able to browse and search the food library by keyword and category, select foods to compose a meal, and add custom food items with nutritional values.
- **FR-022 (Meal Logging, Intake Scaling & Low-Intake Flag):** Users MUST be able to log meals by meal type (`Breakfast`, `Lunch`, `Dinner`, `Snack`) with expected and actual intake percentages. Consumed calories, protein, carbohydrates, and fat MUST scale proportionally by the actual intake percentage against daily nutrition targets (calories, protein, carbs, fat, fluid ml). Any meal with `actualIntakePercent <= 50` MUST be flagged as low intake.

### Acceptance Scenarios

- **Given** a caregiver records vitals with blood pressure `145/88`, heart rate `76`, temperature `98.6`, and pain `2`, **When** evaluated, **Then** the vital sign is flagged as abnormal due to systolic pressure `>= 140`.
- **Given** a caregiver logs a Lunch meal with `actualIntakePercent = 50`, **When** saved, **Then** consumed nutrients are scaled to 50% of the plated food items and the meal is flagged as low intake (`isLowIntake == true`).

---

## 6. Domain 5: Mood Journal, Memory Box, Activity Guide & Kubo AI Assistant

### Requirements

- **FR-023 (Mood Journal & Weekly Trends):** Users MUST be able to log mood entries for the active resident using the six supported mood states (`happy`, `content`, `neutral`, `sad`, `anxious`, `upset`) with optional notes, view chronological mood history, and inspect weekly mood frequency trends.
- **FR-024 (Memory Box & Authenticated Media Retrieval):** Users MUST be able to browse shared family memories for the active resident and inspect full memory details; caregivers and administrators MUST be able to create new memory entries and delete existing memories (family members are read-only). All protected backend media URLs (`/api/v1/media/...`) across Memory Box and resident avatars MUST be retrieved through `ApiClient` with Bearer authentication, supporting both production R2 presigned JSON responses (`{"url", "expires_at"}` with session-epoch-scoped caching until shortly before `expires_at`) and local development direct-byte `image/*` responses, and MUST render with DPR-scaled `cacheWidth`/`cacheHeight` decoding bounds.
- **FR-025 (Montessori Activity Guide):** Users MUST be able to browse and filter curated Montessori activities across five categories (`Practical Life`, `Cognitive`, `Creative`, `Sensory`, `Social`) and by search query, viewing duration, materials, step-by-step instructions, why it matters, dignity tips, safety comfort notes, and script prompts.
- **FR-026 (Contextual Kubo AI Assistant):** Users MUST be able to open the Kubo AI Assistant drawer from any primary care tab, receiving responses tailored to the active resident and current screen context via streaming or single-shot replies.

### Acceptance Scenarios

- **Given** a caregiver logs a `content` mood entry with a note, **When** submitted, **Then** the entry appears in the resident's mood history and updates the weekly trends counts.
- **Given** a signed-in `familyMember` opens Memory Box, Mood Journal, Care Tasks, Health & Vitals, or Activity Guide, **When** the screen renders, **Then** write controls ("Add Memory", "Log Current Mood", "Record Health Vitals", "Save Meal Log", "Add Task", "Complete", "Skip", "Schedule to Care Tasks") are hidden while read-only history and details remain accessible.
- **Given** a caregiver opens the Kubo AI Assistant while on the Health & Vitals tab, **When** they submit a question, **Then** the assistant includes both the active resident context and the `Health & Vitals` screen context in the request and streams the reply into the drawer.

---

## 7. Domain 6: Telemetry, Privacy & Observability

### Requirements

- **FR-027 (W3C Distributed Tracing & Route Sanitization):** Outgoing HTTP requests MUST attach a W3C `traceparent` header (`00-<traceId>-<spanId>-01`) when absent and emit network tracing telemetry with UUIDs and numeric path segments replaced by `{id}` placeholders.
- **FR-028 (Zero-PII Telemetry Sanitization & Build-Time Privacy Salt):** Before any telemetry payload is buffered or dispatched, sensitive keys (passwords, tokens, secrets, auth headers, names, email, phone, SSN/government IDs, clinical notes, diagnosis, medical history, DOB, address, medication, allergies) MUST be recursively redacted to `[REDACTED]`, free-text values MUST be scrubbed for embedded emails, JWT/Bearer tokens, SSNs, and URL query strings, and user/caregiver/resident identifiers MUST be pseudonymized using HMAC-SHA256 with a build-time injected privacy salt (release telemetry dispatch MUST disable itself if the production salt, HTTPS endpoint, or production app key is unconfigured).
- **FR-029 (Category Sampling & Remote/Debug Overrides):** Telemetry collection MUST gate events by category (`CRASH_AND_EXCEPTIONS`, `NETWORK_TRACING`, `UI_INTERACTIONS`, `LOCAL_DATA_OPS`, `BUSINESS_EVENTS`) using configurable enablement, sample rates (`0.0–1.0`), and Wi-Fi-only flags, supporting remote config updates and temporary debug overrides.
- **FR-030 (Bounded Buffering, Staging Ring Cap & Async Crash Capture):** Telemetry events MUST be stored in a bounded in-memory staging queue capped at `500` events (FIFO ring eviction) and a bounded ring buffer capped at `5 MB` (evicting lowest-priority events when full), flushed in compressed batches with backoff on dispatch failure. Uncaught asynchronous platform errors MUST be chained into the crash reporting pipeline without being dropped.

### Acceptance Scenarios

- **Given** a telemetry event payload contains `patient_name: "Margaret"`, `clinical_notes: "Elevated BP"`, and `caregiver_id: "cg_123"`, **When** sanitized prior to buffering, **Then** `patient_name` and `clinical_notes` are replaced with `[REDACTED]` and `caregiver_id` is replaced with its deterministic HMAC-SHA256 hex digest.
- **Given** the local telemetry buffer reaches its `5 MB` limit, **When** a new crash event arrives, **Then** lower-priority buffered events are evicted to preserve the memory cap without crashing the app.

---

## 8. Domain 7: Reliable Batch Regimen Delivery & A2UI Review Surfaces

### Requirements

- **FR-031 (Direct-by-Job-ID Fallback Polling & Non-Blocking Completion Delivery):** While a batch regimen job is active, caregivers MUST be able to navigate freely across all tabs and switch residents without blocking modals. If `getActiveBatchJob` returns `null` or omits the hydrated `plan` for a known in-flight `job_id`, the app MUST fall back to `getBatchJob(residentId, jobId)` (and hydrate missing plans via `GET /activities/plan/{planId}`) so terminal completion or failure transitions are delivered reliably within one polling interval.
- **FR-032 (A2UI v1.0 Regimen Review Panels, Step Normalization & Unconditional Task Detail Access):** Both the post-generation 7-day regimen preview sheet (`RegimenPreviewSheet`) and the post-apply care task detail sheet (`CareTasksScreen`) MUST render through the official Dart A2UI v1.0 renderer (`a2ui_flutter` + `a2ui_core`) using the Kubo Regimen A2UI catalog (`RegimenClinicalScorecard`, `RegimenDaySchedule`, `RegimenActivityCard`). Facilitation steps MUST strip redundant leading numbering prefixes (preventing `"1. 1. ..."` duplication) and display numbered step badges, checkable tray materials, and clinical guidance callouts. Every scheduled task card on Today's Schedule MUST be tappable to open the task detail sheet (regardless of whether `materials`, `steps`, or `historicalConnection` are populated), MUST display a clear detail affordance (trailing chevron and explicit `Details` button on pending tasks), and MUST render a resilient native fallback detail card if A2UI surface creation returns `null`.

### Acceptance Scenarios

- **Given** an in-flight batch regimen job where `getActiveBatchJob` returns `null` right as the backend finishes, **When** the next poll ticks, **Then** the app falls back to `getBatchJob(residentId, jobId)`, emits the completion event, and stages the hydrated preview plan without losing the result.
- **Given** a generated or applied activity whose facilitation steps contain `"1. Prepare Tray & Seating: ..."`, **When** opened in either the regimen preview or task detail sheet, **Then** the A2UI surface renders a single numbered badge (`1`) with bold heading `Prepare Tray & Seating` and never displays `"1. 1."`.
- **Given** any scheduled task on Today's Schedule (whether AI-generated with full Montessori metadata or lacking `materials`, `steps`, and `historicalConnection`), **When** the user taps the task card or its `Details` button, **Then** the **Activity Facilitation Guide** bottom sheet opens and renders the task's details without a blank body.


---

## 9. Domain 8: Caregiver Email Sign-Up, Deep-Link Finalization & Sign-Out

### Requirements

- **FR-033 (Login Page Caregiver Sign-Up Entry & Email Initiation):** The credential login screen (`LoginScreen`) MUST provide a visible **Sign Up as Caregiver** button navigating unauthenticated users to `/signup` (`CaregiverSignUpScreen`), where they validate and submit their email address (`POST /api/v1/auth/onboarding/initiate`) and receive a confirmation card with a direct action to proceed to `/signup/finalize?email=<encoded>`.
- **FR-034 (In-App & Deep-Link Sign-Up Finalization with Editable Username):** Both direct navigation and email finalization links MUST open `/signup/finalize?email=...` (`CaregiverFinalizeSignUpScreen`) as an unauthenticated route with the email pre-populated and an editable **Caregiver Username** field pre-filled from the email local-part prefix. Users MUST be able to enter the 6-digit verification code, confirm or customize their username (3–64 chars, no spaces), enter and confirm an 8+ character password, resend the 6-digit verification email (`POST /api/v1/auth/onboarding/resend`), and upon successful finalization (`POST /api/v1/auth/onboarding/finalize`) automatically store the JWT bearer token, hydrate `AuthState` as `UserRole.visitingCaregiver` with the default standalone resident context, and navigate directly to `/portal`.
- **FR-035 (Header Sign-Out & Username/Email Re-Authentication):** The shared resident header (`ResidentHeader`) MUST expose a **Sign Out** button (`Key('header_logout_button')`) in the top brand bar that clears the active session and navigates to `/login`. Credential login (`loginWithCredentials`) MUST send the caregiver's raw username or email identifier without unconditionally appending `@kubocare.com`.

### Acceptance Scenarios

- **Given** an unauthenticated caregiver on `LoginScreen`, **When** they tap **Sign Up as Caregiver**, submit `clara.nurse@example.com`, and proceed to `/signup/finalize?email=clara.nurse%40example.com`, **Then** the finalization screen pre-populates `clara.nurse@example.com` and pre-fills the editable username field with `clara.nurse`.
- **Given** a caregiver on `/signup/finalize` who enters a valid 6-digit code, customizes their username to `nurse_clara`, enters a matching 8+ character password, and taps **Complete Sign Up**, **Then** the app auto-authenticates them and navigates directly to `/portal`.
- **Given** an authenticated caregiver on any primary care tab, **When** they tap the **Sign Out** icon in the top header, **Then** their session is cleared and they are redirected to `/`, where they can sign back in with `nurse_clara` and their password.

---

## 10. Domain 9: Production Security Hardening, Secure Session Lifecycle & Store Release Readiness

### Requirements

- **FR-036 (Hardware-Backed Secure Token Persistence & Cold-Start Restoration):** Access tokens, optional refresh tokens, institution context, user metadata, and last-activity timestamps MUST be persisted in OS hardware-backed secure storage (iOS Keychain `unlocked_this_device` / Android Keystore-backed encrypted storage) with serialized writes so logout cannot be resurrected. On cold start, stored sessions MUST be restored only if elapsed inactivity is strictly less than the configured inactivity timeout; expired sessions MUST be wiped immediately.
- **FR-037 (Coalesced 401 Token Refresh & Reactive Auto-Logout):** When an authenticated API call returns `401 Unauthorized`, concurrent 401s MUST coalesce behind a single in-flight `POST /api/v1/auth/refresh` request guarded by a monotonic session epoch. On refresh failure (or when no refresh token exists / endpoint returns `401`/`404`/`501`), all local credentials MUST be wiped and the router MUST reactively redirect immediately to `/` with a session-expired notice, unmounting all resident PHI views.
- **FR-038 (Caregiver Inactivity Session Timeout):** Authenticated sessions MUST enforce a configurable inactivity timeout (default: 15 minutes). In the foreground, a 60-second accessible warning dialog ("Stay Signed In" / "Sign Out") MUST appear before expiration; if unconfirmed or if the app resumes from background after the timeout has elapsed, the session MUST terminate immediately and redirect to `/`.
- **FR-039 (PHI Platform Hardening — Backups, Screenshots & Task Switcher):** Android MUST disable cloud backups and Android 12+ device-to-device transfers (`allowBackup="false"`, `fullBackupContent="false"`, `dataExtractionRules`), enforce app-wide `FLAG_SECURE` in release builds, and iOS MUST obscure the window with an opaque brand-colored privacy curtain whenever resigning active or during screen capture (`UIScreen.main.isCaptured`). Unused client-side AI API keys (`GEMINI_API_KEY`), hardcoded resident/institution UUID defaults, and unguarded release console logs MUST be eliminated.
- **FR-040 (Store Identity, Multi-Flavor Signing, Obfuscation & Release CI/CD):** Production mobile builds MUST use `com.kubocare.app` (`Kubo Care`) across Android and iOS with side-by-side `dev` (`com.kubocare.app.dev`), `uat` (`com.kubocare.app.uat`), and `prod` (`com.kubocare.app`) flavors, fail-closed CI-secret release signing (`.aab` and `.ipa`), release code obfuscation with split debug symbols, and automated PR verification + release packaging workflows.

### Acceptance Scenarios

- **Given** live (non-mock) mode and an unreachable backend, **When** a caregiver signs in or loads clinical tabs, **Then** every repository fails closed with a typed error state and zero synthetic fixtures or mock accounts are shown.
- **Given** an authenticated caregiver whose access token expires while three clinical requests execute concurrently, **When** all three receive `401`, **Then** only one `/auth/refresh` request is dispatched, updated tokens are persisted, and all three requests succeed on retry.
- **Given** an authenticated caregiver whose session is invalidated (`401` with failed refresh) or idle past 15 minutes, **When** the event triggers, **Then** local tokens are wiped and the app immediately redirects to `/` (`LoginScreen`).

---

## 11. Domain 10: Caregiver Resident Onboarding, Scoped Switcher, Family Approval & Notifications

### Requirements

- **FR-041 (Strictly Scoped Resident Roster & Empty States):** In live mode, the resident roster and switcher (`ResidentSwitchModal`) MUST display ONLY residents the signed-in user is authorized to access and MUST NEVER fall back to built-in `ResidentFixtures` or default to an unauthorized resident. When a caregiver has zero accessible residents, resident-dependent screens MUST display the welcoming `NoResidentsEmptyState` ("You're not caring for anyone yet") with a primary "Add a resident" action; when a family member has none, it MUST show a "No residents linked yet" state.
- **FR-042 (Pending Requests Group & Add-Resident Switcher Entry):** The resident switcher MUST display the caregiver's pending access requests in a separate, non-selectable "Waiting for approval" section revealing only limited identifying details (zero clinical data), remove residents immediately on refresh when access ends, and provide an always-visible "Add a resident" action for caregivers.
- **FR-043 (Three-Path Add Resident Hub & Instant Demo Addition):** Opening "Add a resident" (`/residents/add`) MUST present a clear choice between "Add someone new", "Find an existing resident", and (when available) "Try a demo resident" listing platform-flagged demo residents with a "Demo" badge. Tapping "Add" on a demo resident MUST grant immediate access with no approval step, select them as active, and mark already-added demo residents as "Added".
- **FR-044 (Guided Multi-Step Resident Creation with Idempotent Retry & Draft Preservation):** Caregivers MUST be able to create a new resident (`/residents/add/new`) with required first name (1–100 chars), last name (1–100 chars), and date of birth (past date >= `1900-01-01`, age <= 120) plus optional care details (cognitive stage, physical ability, motor limitations, interests, conditions, allergies, biography). The flow MUST display step progress, validate inline in plain language, confirm before discarding dirty input on back navigation, preserve draft state across failures and mid-flow session-expiry re-login, reuse a stable client-generated `Idempotency-Key` on retry, and on success select the new resident and present "Generate their first 7-day regimen" as the primary CTA.
- **FR-045 (Exact-Match Lookup & Caregiver Access Request Flow):** Caregivers MUST find existing residents (`/residents/add/find`) exclusively by exact full name and date of birth (no browsing or partial search). Unique matches MUST display only limited details (first name, last initial, age, photo, demo flag) and allow requesting access with optional stated role (<= 80 chars) and message (<= 280 chars). No-match, partial, or ambiguous results MUST display a neutral "We couldn't find a match" message with "Check the details" and "Add someone new". The UI MUST handle `already_yours` ("Already in your care" + "Switch to them"), `request_pending`, `approval_available = false` (blocking request submission when no approved family exists), 5-pending-request cap, 24-hour decline cool-down remaining wait time, and `429` rate-limit countdowns without logging search inputs. Caregivers MUST be able to view and cancel their pending requests after confirmation.
- **FR-046 (Family In-App Notifications, Email Deep Links & Request Decisions):** Approved family members MUST see unread in-app notifications (`/notifications`) with badge counts in the header and be able to open caregiver access requests (`/caregiver-requests/:id`, preserving post-login redirect on email deep links). The review screen MUST display caregiver name, stated role, time, and what approval grants, with "Approve" and "Decline" (optional reason <= 280 chars) actions, gracefully handling already-decided/expired requests (showing decider and timestamp for family). Caregivers MUST receive outcome notifications (`approved`, `declined`, `expired`, `removed`) without learning the decider's identity; institution caregivers MUST see informational approval notices with no decision controls.
- **FR-047 (Family Caregiver Management & Revocation Handling):** Approved family members MUST be able to view current caregivers (name, stated role, access source, since when) and pending requests (`/residents/:id/caregivers`) and remove any caregiver (including the resident's creator) after confirmation. Non-approved family members, caregivers, and admins MUST NOT be shown family decision or removal controls. When a caregiver's access ends, the app MUST immediately remove that resident from the roster, cancel active client-side regimen polling for that resident, and switch to another accessible resident or `NoResidentsEmptyState`.
- **FR-048 (Live Refresh & Accessibility):** Access status changes MUST refresh on app resume (`AppLifecycleState.resumed`) and pull-to-refresh without requiring sign-out. All new screens MUST use plain non-clinical copy, support dynamic text scaling up to 200%, provide screen-reader `Semantics`, preserve WCAG 2.1 AA contrast, and enforce minimum 48×48dp touch targets.

### Acceptance Scenarios

- **Given** a newly signed-up caregiver in live mode with zero grants, **When** they open the app, **Then** `NoResidentsEmptyState` is shown across resident-dependent screens with "Add a resident" and zero sample residents or unauthorized data appear.
- **Given** a caregiver on `/residents/add/new` who enters first name, last name, and date of birth, **When** they save (retrying once on transient failure), **Then** the same `Idempotency-Key` prevents duplicates, the resident becomes active, and "Generate their first 7-day regimen" is offered.
- **Given** a caregiver requesting access to an existing non-demo resident via `/residents/add/find`, **When** submitted, **Then** the resident appears only under "Waiting for approval" in the switcher with zero clinical data; when an approved family member opens `/caregiver-requests/:id` and approves, the resident moves into the caregiver's selectable list on refresh; if the family member later removes that caregiver via `/residents/:id/caregivers`, the resident disappears and active regimen polling stops.
- **Given** a caregiver on `/residents/add` who taps "Add" on a demo resident, **When** the call completes, **Then** the demo resident is immediately selected with no approval step and appears as "Added" in the demo list.

---

## 12. Domain 11: Production Domain Wiring & Deep-Link Alignment (`kubonorth.com`)

### Requirements

- **FR-049 (Production & UAT API Domain Defaults):** `AppConfig`, `Makefile`, and `.github/workflows/release.yml` MUST default production builds to `https://api.kubonorth.com/api/v1` and UAT builds to `https://uat-api.kubonorth.com/api/v1` over HTTPS.
- **FR-050 (Verified Mobile Deep Links on `app.kubonorth.com`):** Android `AndroidManifest.xml` MUST declare verified HTTPS App Links (`android:autoVerify="true"`) for `https://app.kubonorth.com` (`/signup/finalize` and `/caregiver-requests`), and iOS `Runner.entitlements` MUST be linked via `CODE_SIGN_ENTITLEMENTS` in `project.pbxproj` with `applinks:app.kubonorth.com`.

### Acceptance Scenarios

- **Given** `AppConfig.resolveDefaultBaseUrl(AppEnvironment.production)` and `AppEnvironment.uat`, **When** evaluated, **Then** they return `https://api.kubonorth.com/api/v1` and `https://uat-api.kubonorth.com/api/v1` respectively.
