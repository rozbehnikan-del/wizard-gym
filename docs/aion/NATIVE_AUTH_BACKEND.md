# Native Backend Token Authentication

Status: Phase 7.4.2A implementation. Native authentication is implemented in the Dart backend only; Flutter native credentials and automatic uploads remain disabled.

## Implemented contracts

The person-space routes now expose additive endpoints:

- `POST /api/auth/native/login` accepts a password and optional device name and returns a Bearer access token, rotating refresh token, session ID, device ID, and lifetimes.
- `POST /api/auth/native/refresh` consumes a refresh token and issues a new access/refresh pair.
- `POST /api/auth/native/logout` revokes the current session family.
- `GET /api/auth/native/sessions` lists non-secret device/session metadata.
- `DELETE /api/auth/native/sessions/{id}` revokes a device session family.

Bearer access tokens are accepted by existing protected API routes. Browser cookie authentication, Basic compatibility, same-origin CSRF checks, and HTTPS/trusted-proxy enforcement are unchanged.

## Token and storage lifecycle

Tokens contain 256 bits of cryptographically secure random material. Only SHA-256 token hashes are persisted in `<space>/native_sessions.json`; plaintext tokens exist only in the login/refresh response. Access tokens expire after 15 minutes. A refresh session expires after 30 days and rotates on every successful refresh. The consumed token remains represented as a revoked session record, allowing replay detection to revoke the complete family. Refresh operations and persistence are serialized per backend process.

Session files are atomically replaced with unique temporary files and are separate from `state.json`, media, ZIP exports, and MCP-visible state. Invalid or partially written session files fail closed (no sessions are restored). This filesystem implementation remains single-process; cross-process locking and distributed storage are not provided.

Restart restores only valid persisted session metadata. Revoked, expired, or replayed sessions remain unusable. Passwords, tokens, and workout data are not logged by the new endpoints.

## Configuration and security

No new environment variables or dependencies were added. Existing password configuration, hosted HTTPS enforcement, trusted proxy allowlist, request limits, and login rate limiting remain authoritative. Native endpoints reject hosted HTTP requests with `426 Upgrade Required`. Device IDs are opaque identifiers and are never authentication secrets. Route-space selection and the session's recorded space are checked before access.

## Limitations and remaining blockers

- Session records are currently JSON filesystem records and inherit the existing single-server-process restriction.
- The backend still supports legacy browser Basic authentication where configured; production policy must continue to restrict exposure to HTTPS.
- Native Flutter secure storage and native UI are Phase 7.4.2B work.
- The existing `ServerLink` behavior clears pending local state on HTTP 409. This remains a release-blocking data-loss defect; native automatic state uploads are not enabled by this change.
- Full end-to-end native runtime validation requires the Phase 7.4.2B client work. Synthetic API tests should be added/expanded before production use, especially concurrent refresh, replay, restart, and proxy cases.

## Phase 7.4.2B requirements

Implement Android Keystore-backed refresh-token storage, an HTTPS Bearer transport adapter, single-flight refresh coordination, explicit logout/account switching, and read-only connectivity tests first. Do not enable native state uploads until durable pending-state persistence, conflict retention/UX, and unknown-outcome write handling replace the current 409 data-loss path.
