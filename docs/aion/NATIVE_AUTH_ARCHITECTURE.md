# AION GYM Native Authentication Architecture

Status: proposal only (Phase 7.4.2). No application, backend, dependency, or Android source changes are included in this phase.

## Executive decision

The current backend authentication contract is browser-oriented and is not safe as a production native-client contract. It provides a random, in-memory cookie session and password Basic authentication, but no token issuance, refresh rotation, device sessions, or persistent revocation. Native clients must not reuse browser cookies, Basic credentials, or fitness-state storage for credentials.

The recommended additive design is a server-managed opaque-token session API. Short-lived access tokens authorize the existing person-space routes; rotating refresh tokens renew sessions and support replay detection and device revocation. Browser cookie authentication, same-origin CSRF checks, and existing Web `ServerLink` behavior remain unchanged. Native synchronization uploads remain disabled until the existing pending-state loss on HTTP 409 is fixed.

## Current implementation

- `server/lib/src/server.dart` authenticates a configured space with a password, a random cookie token, or HTTP Basic authentication.
- Cookie tokens are random, expire after approximately 12 hours, are revoked on logout, and are held in memory; server restart invalidates them.
- Hosted mode fails closed unless explicit loopback development mode is enabled. Hosted authenticated requests require HTTPS (including an explicitly configured trusted proxy), and cookie-authenticated unsafe requests require an exact same-origin `Origin`.
- Web requests use browser-managed cookies and same-origin fetch. The shared `SyncTransport` currently has a Web fetch implementation and an unavailable native stub.
- Local workout data remains offline-first in the existing store. Native credentials are not currently persisted because native authentication is not implemented.

The existing contract is adequate for the current local/Web workflow, but not for native production use. Basic authentication would repeatedly expose a password and has no device lifecycle. In-memory sessions cannot provide durable revocation or coordinated multi-device refresh. Read-only native connectivity may be evaluated separately, but it must use the proposed token contract over HTTPS; it must not silently enable state uploads.

## Proposed backend API (additive)

All native endpoints require HTTPS in hosted mode and return non-sensitive generic errors. Passwords and tokens are never logged.

### `POST /api/auth/native/login`

Request: `{ "space": "<person-space>", "password": "...", "device_name": "optional display name" }`.

Response `200`: `{ "access_token": "opaque", "token_type": "Bearer", "expires_in": 900, "refresh_token": "opaque", "refresh_expires_in": 2592000, "session_id": "...", "device_id": "...", "space": "..." }`.

The server validates the configured space and password, applies per-IP/per-space/device rate limits, and creates a session family. It never returns a cookie and never accepts a device identifier as a secret.

### `POST /api/auth/native/refresh`

Request: `{ "refresh_token": "opaque" }`.

Response: the same token shape with a new access token and a new refresh token. The presented refresh token is atomically consumed. Reuse of an already-consumed token revokes the complete session family and returns `401`.

Concurrent refreshes are serialized per session (or compare-and-swap protected): exactly one request can consume a token. A losing request receives `401`/`409` and must not mint another token.

### `POST /api/auth/native/logout`

Bearer access token or refresh token for the current session. Revokes that session family. The operation is idempotent and returns `204` for an already revoked session.

### `GET /api/auth/native/sessions`

Bearer access token. Returns non-secret metadata only: session/device ID, display name, created/last-used times, expiry, and revoked status where appropriate.

### `DELETE /api/auth/native/sessions/{sessionId}`

Bearer access token for the same person-space. Revokes only the selected device session; cross-space IDs return `404`/`403` without revealing existence.

Existing `/api/info`, `/api/rev`, `/api/state`, and media/synchronization routes accept either the existing Web cookie path or `Authorization: Bearer <access-token>`. The route authorization principal must include the resolved person-space. Browser authentication behavior is unchanged.

## Token and session lifecycle

- Tokens are at least 32 cryptographically random bytes, encoded as base64url. Only a SHA-256/HMAC-derived token hash is stored; raw access or refresh tokens are never stored at rest.
- Access-token lifetime: 15 minutes (configurable only within a bounded secure range). Keep the access token in memory where possible.
- Refresh-token lifetime: 30 days of inactivity with a 60-day absolute session-family limit; both are server enforced.
- Each refresh rotates the token and records a one-time token hash, family ID, session/device ID, person-space, issued/expiry/revocation timestamps, and last-use metadata.
- Reuse detection revokes the entire family, records a security event without token material, and requires interactive login.
- Session metadata and revocation survive restart in the protected existing data directory. This remains a filesystem-backed, single-server-process design; cross-process deployment is not supported without a tested lock/store.
- Device-specific revocation is separate from account/space isolation. A token is valid only for its recorded person-space and session family.
- Rate limits apply to failed login, refresh abuse, and session-management endpoints. Password comparison and token lookup should be constant-time where applicable.
- Native requests must use HTTPS. Forwarded scheme/host is trusted only from configured proxy addresses; untrusted forwarded headers cannot make an HTTP request appear secure.

## Native Flutter design

The future native adapter will implement the existing `SyncTransport` contract and add an authentication layer rather than changing domain models.

1. An HTTPS native transport adds a Bearer access header, bounded timeout, and the existing `TransportFailure` mapping. It must not use browser cookies.
2. Access tokens are memory-first. Refresh tokens are stored only in Android Keystore-backed secure storage. A secure-storage dependency (for example, `flutter_secure_storage`) is a future approval item; no dependency is added now. A platform-channel Keystore implementation is an alternative if dependency policy requires it.
3. A single-flight refresh coordinator prevents multiple requests from rotating the same refresh token. On one `401`, the coordinator refreshes once and retries only a request whose outcome is safe to retry. State writes must not be blindly retried after an unknown network outcome; an idempotency key and durable pending queue belong to the later synchronization milestone.
4. Offline application access remains intact. An expired session makes synchronization unavailable and never blocks local workout use. Credentials are never placed in SharedPreferences, `state.json`, ZIP exports, logs, analytics, or error text.
5. Account switching uses isolated local namespaces and an explicit logout. The client must not merge one account's local state into another account or delete local data implicitly; migration and cleanup require an explicit user action.

## Web compatibility

Web continues to use browser cookies, same-origin requests, exact-origin CSRF validation, and existing person-specific routes. Native Bearer authentication is additive and must not weaken cookie rules, introduce wildcard CORS, or accept a Bearer token in a browser URL. Media and existing ZIP/Syncthing flows remain available.

## Release-blocking synchronization defect

The current `ServerLink` clears `_pending` when a state PUT receives HTTP `409`, then pulls remote state. This can discard local unsynchronized data. It is a release-blocking data-loss defect. Do not enable automatic native state uploads until pending state is durable, conflicts are surfaced/retained, and concurrent and restart scenarios are tested. Authentication, session lifecycle, and read-only health/info/revision retrieval may be validated independently.

## Future AION Identity compatibility

Keep authentication behind an interface such as `AuthSessionProvider`/`AuthPrincipal` containing issuer, subject, person-space, session/device IDs, scopes, and expiry. The first implementation is a local server-session provider. A future AION Identity service can issue or exchange tokens and populate the same principal without changing fitness-domain authorization or synchronization models. OAuth providers, wallet/blockchain login, and a second identity platform are explicitly out of scope.

## Threat model and controls

| Threat | Required control |
|---|---|
| Password theft/brute force | HTTPS, bounded login attempts, generic errors, no password logging |
| Access/refresh token theft | TLS, memory-first access token, Keystore refresh storage, hash-at-rest, short expiry |
| Refresh replay | Rotation, atomic consume, family-wide reuse revocation |
| Device loss | Device session listing and targeted revocation |
| MITM/proxy spoofing | TLS termination at trusted Traefik/Coolify proxy; explicit trusted-proxy allowlist |
| Cross-person access | Principal-bound space on every route; opaque IDs and non-disclosing errors |
| Browser CSRF | Existing exact same-origin checks for cookie-authenticated unsafe requests |
| Log/data leakage | Redacted structured security events; no tokens, passwords, or fitness payloads |
| Filesystem compromise | Protect data directory and backups; document that application-level encryption is not provided |

## Exact future files (not modified in this phase)

Backend: `server/lib/src/config.dart`, `server/lib/src/server.dart`, a new `server/lib/src/auth_store.dart` (or equivalent persistent session store), and focused server auth/session tests. Flutter: new `lib/services/auth/auth_session.dart`, `lib/services/auth/secure_credential_store.dart`, a native transport adapter next to `lib/services/server/transport_web.dart`, and coordinator tests. `server_link.dart` should be changed only when the durable pending/conflict design is approved. No Android/Gradle files are required by this architecture.

## Migration strategy

1. Add persistent session records and native endpoints behind hosted HTTPS; retain Web cookies and Basic only in explicitly controlled compatibility/development modes.
2. Add backend contract tests and a localhost HTTPS/proxy fixture using synthetic users.
3. Implement secure native credential storage and read-only login/refresh/health/info/revision connectivity. Keep uploads disabled.
4. Implement durable pending state, conflict UX, idempotent write semantics, and recovery tests.
5. Enable native state synchronization only after the data-loss gate passes. Later, an AION Identity adapter can replace the session issuer without changing domain code.

## Test strategy

Backend tests must cover successful/failed login, expiry, token-hash-at-rest, refresh rotation, replay and concurrent refresh, logout/revocation, restart persistence, device revocation, cross-space isolation, rate limits, HTTPS and trusted/untrusted proxy headers, malformed requests, and redacted logs. Flutter tests must cover secure-storage boundaries, no credential leakage to SharedPreferences/ZIP/logs, single-flight refresh, one-time `401` handling, offline access, expiry, logout, account switching, and transport failure mapping. An integration test should use two synthetic spaces against a private localhost HTTPS/proxy fixture; no public deployment is needed.

## Risks and blockers

- The filesystem backend remains single-process and is not a horizontally scalable session store.
- Existing Basic authentication and optional legacy modes require explicit production policy before exposure.
- A secure storage dependency or platform channel requires approval and platform validation.
- Native automatic uploads are blocked by pending-state loss on `409`; authentication does not solve this.
- Browser UI-to-backend and native runtime validation require a later implementation milestone; this document provides no claim of successful native synchronization.

## Acceptance criteria for implementation approval

- Native endpoints issue only opaque, hashed-at-rest, expiring tokens and enforce HTTPS, rate limits, person-space isolation, rotation, replay detection, revocation, and restart behavior.
- Web cookie/CSRF behavior and all existing ZIP/Syncthing functionality remain unchanged.
- Flutter never stores passwords or refresh tokens in app state, exports, preferences, or logs; refresh is coordinated and logout is explicit.
- Read-only native connectivity is demonstrated with synthetic data before any upload capability.
- Durable pending/conflict handling and the HTTP 409 data-loss defect are fixed and tested before native uploads are enabled.

## Approval gate

This phase intentionally makes no source or dependency changes. Approval is requested for the additive endpoint/session design, secure-storage approach, and the staged migration above. After explicit approval, implementation can proceed in the exact files listed above, with native synchronization still disabled until the data-loss gate is separately accepted.
