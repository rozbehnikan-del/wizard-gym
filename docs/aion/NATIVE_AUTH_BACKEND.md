# Native backend token authentication

Status: Phase 7.4.2A implementation; Phase 7.4.2A.1 remediation and validation complete locally. Native Flutter credentials and automatic uploads remain disabled.

## Implemented contracts

Person-space routes expose these additive endpoints:

- `POST /api/auth/native/login`: password plus optional device name (maximum 100 characters); returns opaque Bearer access token, rotating refresh token, stable session/device IDs, and lifetimes.
- `POST /api/auth/native/refresh`: consumes a refresh token and issues a new access/refresh pair.
- `POST /api/auth/native/logout`: accepts a valid Bearer access token or a JSON refresh token and revokes its complete session family. It is idempotent.
- `GET /api/auth/native/sessions`: lists non-secret metadata, with one row per device session family.
- `DELETE /api/auth/native/sessions/{id}`: revokes the selected device session family.

Bearer access tokens are accepted by existing protected API routes. Browser cookie authentication, Basic compatibility, same-origin CSRF checks, and existing ZIP/Syncthing paths remain available.

## Token and storage lifecycle

- Tokens contain 256 bits of cryptographically secure random material. Only SHA-256 token hashes are persisted in `<space>/native_sessions.json`; plaintext tokens exist only in login/refresh responses.
- Access tokens expire after 15 minutes. Refresh sessions have a 30-day absolute expiry measured from initial login; rotation does not extend it.
- Refresh rotation is serialized within one backend process. Previous refresh hashes remain represented for replay detection; reusing a consumed token revokes every generation in that family.
- Session IDs remain stable across refresh. Device-session listings collapse token generations and expose only identifiers, device display name, creation/expiry times, and revoked status.
- Session files are replaced through a temporary file. The complete file is validated before restore; malformed, duplicate-record, or wrong-space data raises an explicit format error and prevents partial restoration.
- Failed persistence rolls back the corresponding in-memory create/rotate/revoke operation.
- Session records are isolated from `state.json`, media, ZIP exports, and MCP-visible fitness data.

The filesystem implementation is single-process. It does not provide cross-process locking or distributed session coordination.

## Configuration and security

Hosted authenticated routes require HTTPS. The server itself is not a TLS endpoint: forwarded HTTPS is accepted only when the immediate peer address is in `GYMMANE_TRUSTED_PROXIES` and its `X-Forwarded-Proto` begins with `https`. An untrusted forwarded header cannot establish HTTPS.

Failed native logins use the existing in-memory, per-space login lockout. Refresh abuse and session-management endpoints do not yet have independent throttles. Passwords and tokens are not logged. The existing cookie and Basic compatibility behavior is unchanged.

## Validation evidence (2026-12-12)

With Dart 3.14.2 and `PUB_CACHE=G:\dev-cache\pub`:

- Server suite: 27 tests passed.
- Server analyzer: no issues found.
- Shared sync package: 4 tests passed.
- MCP package: 6 tests passed.

Coverage includes token issue/rotation, stable IDs, concurrent refresh/replay, family revocation, restart, malformed all-or-nothing restore, failed-persistence rollback, HTTP Bearer access, refresh logout, device-name limits, person-space isolation, and trusted/untrusted proxy behavior. No Android device, browser, PWA, or hosted deployment validation is claimed.

After resuming from commit `24865ad`, an additional synthetic runtime lifecycle passed: native login returned no-store token responses; Bearer `/api/info` succeeded; a revisioned synthetic state write succeeded; refresh preserved the session ID; refresh/state restoration worked after server restart; refresh-token replay returned 401 and revoked the family; refresh-token logout returned 204 and revoked its access token. The focused filesystem persistence-failure rollback test was rerun and passed. This is local synthetic HTTP/runtime evidence, not Android device validation.

## Limitations and next milestone

- Native Android secure storage, UI, account switching, and read-only connectivity are Phase 7.4.2B.
- The current Web `ServerLink` discards pending state on HTTP `409`, while its callback applies the remote snapshot without honoring the conflict flag. This is a confirmed data-loss blocker. Do not enable native writes until durable pending/conflict retention and recovery tests address it.
- The filesystem session store remains single-process.
- Basic authentication remains for compatibility and must only be used over a protected HTTPS deployment.

See the [native authentication architecture](NATIVE_AUTH_ARCHITECTURE.md) and [master roadmap](MASTER_ROADMAP.md) for gates and subsequent work.
