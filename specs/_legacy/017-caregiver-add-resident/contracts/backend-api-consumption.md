# Contract: Backend API Consumption & Repository Interfaces (Mobile)

Maps every mobile repository method to the live `elderly-microservices` REST contracts (`elderly-microservices/specs/017-caregiver-add-resident/contracts/`). Every repository has both `Http*` and `Mock*` implementations wired via `appConfigProvider.useMockData`.

## 1. `ResidentRepository` (extended)

| Method | Backend Endpoint | Notes |
|--------|------------------|-------|
| `getResidents()` | `GET /api/v1/patients/` | Parses `access_source` and `is_demo`. Returns `[]` on empty list (never falls back to fixtures in live mode). |
| `createResident(CreateResidentInput input, {required String idempotencyKey})` | `POST /api/v1/patients/` | Sends `Idempotency-Key` header. Accepts `201` (created) or `200` (`Idempotent-Replay: true`). Maps `422 validation_failed` `fields` to inline form errors; `409 idempotency_key_reuse` regenerates key & prompts retry. |

## 2. `CaregiverAccessRepository` (new)

| Method | Backend Endpoint | Notes |
|--------|------------------|-------|
| `lookupResident({required String fullName, required String dateOfBirth})` | `POST /api/v1/patients/lookup` | `200` `{result: "no_match"}` or `{result: "match", resident, relationship, approval_available, lookup_token}`. Maps `429` (`Retry-After`) to friendly throttle message. Never logs DOB/name. |
| `listDemoResidents()` | `GET /api/v1/patients/demo` | Returns `List<DemoResidentSummary>` (`[]` in production). |
| `addDemoResident(String patientId)` | `POST /api/v1/patients/{patientId}/demo-access` | `200` idempotent; refreshes roster and selects the resident immediately. |
| `createAccessRequest({required String lookupToken, String? statedRole, String? message})` | `POST /api/v1/caregiver-access/requests` | `201` created / `200` existing pending. Maps `403 invalid_lookup_token`, `409 already_has_access`, `409 cooldown_active` (`retry_after_seconds`), `409 pending_limit_reached` (`limit`), `422 approval_unavailable`, `422 validation_failed`. |
| `listMyRequests({String? status})` | `GET /api/v1/caregiver-access/requests` | Optional `?status=pending` filter for switcher's "Waiting for approval" section. |
| `cancelRequest(String requestId)` | `POST /api/v1/caregiver-access/requests/{id}/cancel` | `200` cancelled; `409 already_decided` refreshes list. |
| `getFamilyCaregiverAccess(String patientId)` | `GET /api/v1/patients/{patientId}/caregiver-access` | Family-only (`403` handled gracefully). Returns `pending`, `caregivers`, `recent_decisions`. |
| `approveRequest(String requestId)` | `POST /api/v1/caregiver-access/requests/{id}/approve` | `200` approved; `409 already_decided` displays who decided & when; `409 expired` displays expired notice. |
| `declineRequest(String requestId, {String? reason})` | `POST /api/v1/caregiver-access/requests/{id}/decline` | `200` declined; `409 already_decided` / `409 expired` handled as above. |
| `removeCaregiver(String patientId, String caregiverId, {String? reason})` | `DELETE /api/v1/patients/{patientId}/caregivers/{caregiverId}` | `204` removed; refreshes family caregiver list. |

## 3. `NotificationRepository` (new)

| Method | Backend Endpoint | Notes |
|--------|------------------|-------|
| `listNotifications({bool? unread, int limit = 50, DateTime? before})` | `GET /api/v1/notifications` | Returns `NotificationListResult(notifications, unreadCount)`. |
| `markRead(String notificationId)` | `POST /api/v1/notifications/{id}/read` | `204` idempotent. |
| `markAllRead()` | `POST /api/v1/notifications/read-all` | `204` idempotent. |

## 4. Plain-Language Error Mapping (FR-025)

| Backend Code | User-Facing Copy |
|--------------|------------------|
| `rate_limited` (`429`) | "You've made too many searches. Please try again in {N} seconds." |
| `approval_unavailable` (`422`) | "No family member is linked to approve requests yet. Ask a family member to register first." |
| `already_has_access` (`409`) | "This resident is already in your care." (offers "Switch to them") |
| `cooldown_active` (`409`) | "Your previous request was declined recently. You can request again in {hours} hours." (or "{minutes} minutes" when under 1 hour, minimum 1 minute) |
| `pending_limit_reached` (`409`) | "You already have 5 pending requests. Cancel one before sending another." |
| `already_decided` (`409`) | "This request was already decided by {decided_by_name}." |
| `expired` (`409`) | "This request has expired." |
| `invalid_lookup_token` (`403`) | "Your search session timed out. Please search again." |
| `not_demo_resident` (`422`) | "This resident isn't available as a demo resident." |
| Network / timeout | "We couldn't reach the server. Your details are still here — tap Retry." |
