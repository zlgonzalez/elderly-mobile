# Contract: Authentication Session, Token Refresh & Logout Revocation

**Feature**: `016-production-release-hardening`  
**Scope**: `ApiClient`, `HttpAuthRepository`, `AuthNotifier`, `SecureTokenStorage`

## 1. Credential Sign-In (`POST /api/v1/auth/login`)

- **Request**:
  ```json
  {
    "username": "<email or username>",
    "email": "<email or username>",
    "password": "<password>"
  }
  ```
- **Expected Response (`200 OK`)**:
  ```json
  {
    "token": "<access_jwt>",
    "refresh_token": "<optional_refresh_token>",
    "user": {
      "id": "<user_uuid>",
      "username": "<username>",
      "name": "<display_name>",
      "role": "caregiver | family | admin",
      "phone_number": "<optional_phone>",
      "linked_resident_id": "<optional_resident_uuid>",
      "institution_id": "<optional_institution_uuid>"
    }
  }
  ```
- **Client Behavior**:
  - Persist `token` and optional `refresh_token` (also accepts camelCase `refreshToken` / `access_token`) in `SecureTokenStorage`.
  - Never fall back to `MockAuthRepository` on network failure, timeout, or 5xx error; throw typed `ApiException` so `LoginScreen` surfaces an error message and keeps the user unauthenticated.
  - Never assign a hardcoded fallback resident UUID (`3b471508-...`) or hardcoded institution UUID (`00000000-...`).

## 2. Token Refresh (`POST /api/v1/auth/refresh`)

- **Trigger**: Any authenticated request (excluding `/auth/login`, `/auth/refresh`, `/auth/logout`, `/auth/onboarding/*`) receives HTTP `401 Unauthorized`.
- **Concurrency Rule**: `ApiClient` coalesces concurrent 401s behind a single in-flight `Future<bool>? _refreshInFlight` so only one refresh request is dispatched per expiry window.
- **Request**:
  ```json
  {
    "refresh_token": "<stored_refresh_token>"
  }
  ```
- **Response Handling**:
  - `200 OK` with new `token` (and optional rotated `refresh_token`): Update `ApiClient` and `SecureTokenStorage`, retry the failed request once with the new `Authorization: Bearer <token>`.
  - No stored refresh token, OR `401`/`403`/`404`/`501`/network error: Wipe `ApiClient` + `SecureTokenStorage`, invoke `onUnauthorized()`, redirect to `/` with session-expired notice.

## 3. Server-Side Logout Revocation (`POST /api/v1/auth/logout`)

- **Trigger**: Explicit user Sign Out action (`ResidentHeader` logout button or programmatic logout).
- **Request**:
  - Header: `Authorization: Bearer <access_token>` (if present)
  - Body (if refresh token stored): `{ "refresh_token": "<stored_refresh_token>" }`
- **Response Handling**:
  - `200`/`204`: Server revoked session.
  - `404`/`501`/network error/timeout: Logged in debug mode only; never blocks logout.
  - **Unconditional post-condition**: Local `SecureTokenStorage`, `ApiClient` tokens/institution ID, and `AuthState` are always cleared and user is redirected to `/`.

## 4. Live-Mode Repository Error Contract

When `AppConfig.useMockData == false`, all `Http*Repository` classes MUST throw `ApiException` (with `statusCode`, `message`, and `isNetworkError` / `isTimeout` flags) on transport failure or non-2xx responses instead of returning `Mock*Repository` fixtures.
