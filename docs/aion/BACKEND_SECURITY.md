# AION GYM Backend Security Hardening

Status: Phase 7.3.1 implementation
Baseline: `b50304a`
Scope: Dart server security and filesystem state integrity. Flutter, MediaStore, timeline tests, dependencies and ZIP protocol were not modified.

## Completed controls

- Environment startup now fails closed when no password is configured unless `GYMMANE_DEV_LOCAL=true` is explicitly set with a loopback host.
- `GYMMANE_DEV_LOCAL=true` is rejected for non-loopback hosts.
- Hosted authenticated spaces require a revision header for state writes unless the explicitly controlled legacy compatibility mode is enabled.
- State writes are serialized per server process; revision checks execute inside the serialized operation.
- State and metadata writes use unique temporary files.
- Pending transaction markers preserve the previously committed state/metadata pair and restore it after restart; uncommitted temporary data is never promoted.
- Negative and malformed revision headers return `400`.
- Random 32-byte session tokens replace deterministic password-derived cookies.
- Sessions expire after twelve hours, logout revokes the token, and restart rotates tokens.
- Session cookies remain HttpOnly, SameSite=Lax and path scoped; hosted mode always adds Secure.
- Hosted mode rejects authenticated requests that are not HTTPS. Forwarded HTTPS is trusted only when the immediate peer address is listed in `GYMMANE_TRUSTED_PROXIES`.
- Hosted cookie-authenticated unsafe requests require an exact same-origin `Origin` matching the effective scheme and Host. No wildcard CORS was added.
- Existing request-size limits remain 64 MiB for state and 80 MiB for media.
- Phone synchronization writes through the same `StateStore.write` serialized mechanism.

## Secure environment defaults

```text
GYMMANE_HOST=0.0.0.0                 # hosted bind; requires auth
GYMMANE_PASSWORD=<strong secret>     # required unless explicit local-dev mode
GYMMANE_PEOPLE="Ana:<secret>,Pablo:<secret>"
GYMMANE_DEV_LOCAL=false              # only true with 127.0.0.1/::1/localhost
GYMMANE_TRUSTED_PROXIES=<proxy IPs>  # comma-separated immediate proxy addresses
GYMMANE_LEGACY_STATE_WRITES=false    # hosted clients must send base revision
```

`GYMMANE_TRUSTED_PROXIES` must contain only the direct peer addresses that Coolify/Traefik uses to connect to the container. The server does not trust `X-Forwarded-Proto` from arbitrary clients.

## Coolify and Traefik requirements

1. Terminate TLS at Traefik/Coolify and issue a valid certificate for the public hostname.
2. Forward requests to the container over the private Docker network.
3. Set `GYMMANE_TRUSTED_PROXIES` to the actual Traefik container/network peer address, not `0.0.0.0`.
4. Preserve the original `Host` and forward `X-Forwarded-Proto: https`.
5. Do not publish the container port directly to the public internet.
6. Keep `/data` as a private persistent volume and back it up off-host.
7. Configure proxy request/body timeouts above the server's state/media transfer limits and restrict administrative access to Coolify/Traefik.

The Dart server is not a TLS endpoint. A reverse proxy is mandatory for hosted HTTPS.

## Transaction guarantees and limitations

Within one server process, state writers are serialized and stale base revisions cannot both commit. A pending transaction marker plus backups restores the last committed state/meta pair after an interrupted write. The mechanism intentionally never promotes a partially written transaction.

Limitations:

- The filesystem backend is single-process only. Cross-process locking is not implemented.
- Filesystem rename and flush semantics depend on the host filesystem; the implementation cannot promise database-grade durability after power loss.
- State validation remains root-object and JSON based for forward compatibility; it does not enforce every nested application field.
- Body reads are bounded by size but do not yet expose a separate slow-client timeout status.
- Concurrent request admission is not globally semaphore-bounded; deploy behind proxy connection and rate limits until that control is added.

## Session lifecycle

1. Login creates a cryptographically random token.
2. The token is scoped by the person-space cookie path.
3. The server enforces a twelve-hour expiry.
4. Logout adds the presented token to the in-memory revocation set and clears the cookie.
5. Restart rotates the generated token, invalidating prior sessions.
6. Revocation and expiry state are process-local; a restart invalidates all sessions rather than persisting them.

Passwords, tokens, state payloads and personal fitness data are not logged by the server implementation.

## Tests

Server analysis: no issues.
Server suite: 17 tests passed, including concurrent revision-zero writes, stale revision rejection, malformed revision rejection, authentication, multi-user isolation, media traversal rejection, restart-compatible storage behavior and sync compatibility.

The complete sync and MCP suites remain unchanged and should be run with the server suite before release. Flutter Web UI synchronization remains a separate integration check using synthetic data; no browser automation was added in this hardening patch.

## Remaining vulnerabilities and blockers

- No cross-process lock or multi-replica write coordination.
- No distributed rate limiting, MFA, account lifecycle, or persisted session revocation.
- No streaming request-body implementation or global concurrency semaphore.
- No deep application-state schema validation.
- Proxy configuration remains deployment-sensitive; incorrect trusted-proxy IPs can make HTTPS detection fail closed or, if overly broad, weaken header trust.
- Native Android HTTP synchronization remains unimplemented and still requires a future secure transport/credential-storage milestone.
