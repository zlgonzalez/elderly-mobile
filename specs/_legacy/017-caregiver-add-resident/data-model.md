# Data Model: Caregiver Add Resident & Family-Approved Resident Access (Mobile)

Client-side domain entities, state containers, and validation rules mapped to the `elderly-microservices` API contracts.

## Domain Entities (`lib/domain/entities/`)

### `Resident` (extended in `lib/domain/entities/resident.dart`)

| Field | Type | Notes |
|-------|------|-------|
| existing fields | — | `id`, `name`, `firstName`, `lastName`, `age`, `dateOfBirth`, `avatarUrl`, `biography`, `quote`, `education`, `interests`, `milestones`, `conditions`, `allergies`, `contacts`, `cognitiveCapability`, `physicalCapability`, `cognitiveStage`, `motorLimitations` |
| `accessSource` | `String?` | **New.** `'created' \| 'assigned' \| 'approved_request' \| 'demo' \| 'institution'` (caregivers only; `null` for family/admin) |
| `isDemo` | `bool` | **New.** Default `false`; set from backend `is_demo` |

### `CreateResidentInput` (`lib/domain/entities/caregiver_access.dart`)

| Field | Type | Validation (FR-005, FR-006, FR-008) |
|-------|------|-------------------------------------|
| `firstName` | `String` | Required, trimmed, 1–100 characters |
| `lastName` | `String` | Required, trimmed, 1–100 characters |
| `dateOfBirth` | `DateTime` | Required, real past date `>= 1900-01-01`, age `<= 120` |
| `cognitiveStage` | `String?` | Optional: `mild \| moderate \| severe` |
| `cognitiveCapability` | `String?` | Optional |
| `physicalCapability` | `String?` | Optional |
| `motorLimitations` | `List<String>` | Optional |
| `interests` | `List<String>` | Optional |
| `conditions` | `List<String>` | Optional |
| `allergies` | `List<String>` | Optional |
| `biography` | `String?` | Optional |

### `LookupResidentSummary` & `ResidentLookupResult` (`lib/domain/entities/caregiver_access.dart`)

- `LookupResidentSummary`: `id`, `displayName` (`"Margaret T."`), `age`, `avatarUrl`, `isDemo`. (Never contains DOB or clinical fields.)
- `ResidentLookupResult`:
  - `matched`: `bool` (`result == "match"`)
  - `resident`: `LookupResidentSummary?`
  - `relationship`: `'none' | 'already_yours' | 'request_pending'`
  - `approvalAvailable`: `bool`
  - `lookupToken`: `String?` (present only when `matched && relationship == 'none' && approvalAvailable`)

### `DemoResidentSummary` (`lib/domain/entities/caregiver_access.dart`)

- `id`, `displayName`, `age`, `avatarUrl`, `isDemo` (`true`), `added` (`bool`).

### `CaregiverAccessRequest` (`lib/domain/entities/caregiver_access.dart`)

- `id`, `status` (`pending | approved | declined | expired | cancelled`), `resident` (`LookupResidentSummary`), `statedRole` (≤80, no control chars), `message` (≤280, no control chars), `createdAt`, `expiresAt`, `decisionReason` (optional, ≤280, no control chars).
- Caregiver-facing entity never holds `decidedBy` (FR-028).

### `RemoveCaregiverInput` (`lib/domain/entities/caregiver_access.dart`)

- `reason`: optional `String?` (≤280 chars, no control chars).

### `FamilyCaregiverAccessView` (`lib/domain/entities/caregiver_access.dart`)

- `pending`: `List<FamilyPendingRequest>` (`id`, `caregiverId`, `caregiverName`, `statedRole`, `message`, `createdAt`, `expiresAt`)
- `caregivers`: `List<ActiveCaregiverEntry>` (`id`, `name`, `statedRole`, `accessSource`, `since`)
- `recentDecisions`: `List<FamilyDecisionSummary>` (`id`, `status`, `decidedByName`, `decidedAt`)

### `AppNotification` (`lib/domain/entities/app_notification.dart`)

- `id`, `type` (`caregiver_access.requested | approved | declined | expired | removed | institution_notice`), `title`, `body`, `payload` (`request_id`, `patient_id`, `patient_label`, `actor_label`), `link`, `createdAt`, `readAt`, `resolvedAt`.
- Helper getters: `isUnread => readAt == null`, `isResolved => resolvedAt != null`, `requestId`, `patientId`.

## Riverpod State Models

### `ResidentRosterState` (`lib/presentation/family_portal/resident_provider.dart`)

- `accessible`: `List<Resident>` (only residents the signed-in user can currently access)
- `pendingRequests`: `List<CaregiverAccessRequest>` (caregiver's pending requests for the switcher's "Waiting for approval" section)
- `activeResidentId`: `String?` (`null` when `accessible` is empty)
- `isLoading`: `bool`
- `errorMessage`: `String?`

### `AddResidentDraft` (`lib/presentation/residents/add_resident_provider.dart`)

- Holds in-progress form fields, `currentStep` (`0` = essentials, `1` = optional care details), `idempotencyKey` (stable UUID v4 across retries for the same payload), `isDirty`, `isSubmitting`, `fieldErrors` (`Map<String, String>`), and `submitError`.

## State Transitions (Client View)

```mermaid
stateDiagram-v2
    [*] --> EmptyRoster: new caregiver (accessible=[])
    EmptyRoster --> ActiveResident: create new resident OR add demo resident
    EmptyRoster --> PendingOnly: submit access request (no active resident yet)
    PendingOnly --> ActiveResident: family approves + refresh
    PendingOnly --> EmptyRoster: family declines / expires / caregiver cancels
    ActiveResident --> ActiveResident: switch resident / add another
    ActiveResident --> EmptyRoster: last resident revoked by family + refresh
```
