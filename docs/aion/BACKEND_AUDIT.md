# AION GYM Backend Architecture Audit

Audit date: 2026-12-12
Scope: `server/`, `mcp/`, `packages/sync/`, Flutter synchronization integration, Docker/Compose and backend documentation.
Method: read-only source and test review; no application, dependency, MediaStore or timeline-test changes.

## Executive assessment

The existing Dart server is a compact, coherent self-hosting backend for one trusted household or a small number of named users. It can evolve into an AION GYM production backend without rewriting the Flutter client or breaking the current synchronization protocol if the existing HTTP contracts, state JSON shape, revision header and ZIP format remain compatibility layers.

It is not yet a hardened internet-facing multi-tenant service. The largest confirmed limitations are optional authentication, no built-in TLS, whole-document state writes, process-local locking, and filesystem-based synchronization. PostgreSQL, Redis, object storage, AION Identity and n8n are not required by the current product; they become justified only if hosted multi-tenant operation, durable concurrent writes, high media volume, centralized identity or workflow automation are approved as new scope.

## 1. Architecture

The server is a single Dart `HttpServer` process (`server/lib/src/server.dart`). It serves the compiled Flutter Web directory and exposes a small JSON API. A `GymManeServer` owns one or more `Space` objects. Each space contains a `StateStore`, `MediaFiles` store and optional `PhoneSync` worker.

Storage is filesystem-first:

- `state.json`: complete application state JSON.
- `state.meta.json`: revision, save timestamp and source.
- `history/state-YYYY-MM-DD.json`: daily prior snapshots, bounded by `GYMMANE_KEEP_DAYS`.
- `media/`: user media files.
- `sync/`: ZIP snapshots exchanged through Syncthing or another shared-folder tool.

Shared mode is configured by `GYMMANE_PEOPLE`. The first configured person owns the existing data directory; later people are placed under `data/people/<slug>`. Requests are routed by the first URL segment and each space has a separate cookie name, state directory, media directory and sync directory.

The MCP server is a separate read-only Dart stdio process. It reads a state file, backup ZIP, or sync folder and formats six query tools. It is not an HTTP service and does not participate in browser authentication.

## 2. HTTP API contracts

All API routes are under `/api/` (or `/<person>/api/` in shared mode). JSON errors have the shape `{ "error": "..." }`.

| Route | Methods | Contract |
| --- | --- | --- |
| `/api/health` | GET | `{ "ok": true }`; intentionally public. |
| `/api/info` | GET | app/version, current `rev`, optional `savedAt`, source, auth flag, person display name and sync info. |
| `/api/rev` | GET | `{ "rev": number }`. |
| `/api/state` | GET | Complete state JSON body; `204` when empty; headers `x-gymmane-rev` and `x-gymmane-source`. |
| `/api/state` | PUT | Complete JSON object, max 64 MiB. Optional `x-gymmane-base-rev`; stale base returns `409` with current `rev`; success returns `{ "rev": number }`. |
| `/api/media/<name>` | GET/HEAD | Media bytes with inferred content type and private immutable cache. |
| `/api/media/<name>` | PUT | Raw bytes, max 80 MiB; success `{ "ok": true }`. |
| `/api/media/<name>` | DELETE | Deletes one file; success `{ "ok": true }`. |
| `/api/sync/scan` | POST | Imports newest phone/device ZIPs; returns `imported`, current `rev`, and sync info. |
| `/api/sync/export` | POST | Creates a server ZIP; returns `exported` and sync info. |

Non-API GET paths serve Flutter Web assets and fall back to `index.html` for app routes. The server rejects traversal segments and non-GET static methods.

## 3. Authentication and authorization

Authentication is a shared password, configured globally or per person. Login is a form POST. Successful login derives a deterministic HMAC-SHA256 token from a persisted 32-byte `login.key` and the password, then sets an HttpOnly, SameSite=Lax cookie for one year. API requests may also use HTTP Basic authentication. Failed attempts are delayed and rate-limited in memory at 20 failures per 10 minutes per `Space`.

Confirmed behavior:

- Authentication is optional; unset password means full access to state and media.
- `/api/health` is public by design.
- Shared-mode cookies are path-scoped (`/person/`) and authorization checks the selected space, preventing the tested cross-person cookie reuse.
- Basic credentials are accepted over whatever transport is provided.

Confirmed production defects/limitations:

- **High:** TLS is not provided by the Dart server. Passwords and state are exposed if the port is reachable over plain HTTP; documentation correctly requires a VPN or HTTPS reverse proxy for external access.
- **High:** Authentication is optional and there is no server-side user/role model, refresh/revocation store, MFA, or audit log.
- **Medium:** Login throttling is process-local and resets on restart; it is not shared across replicas or proxy nodes.
- **Medium:** CSRF protection is not explicit. SameSite=Lax reduces common cross-site requests, but state-changing cookie-authenticated PUT/DELETE endpoints have no CSRF token or Origin validation.
- **Medium:** Cookies do not include an explicit `__Host-` prefix or `Domain` hardening. Secure is added only when HTTPS is detected.

## 4. Multi-user isolation

Isolation is directory and route based, not database-policy based. Each `Space` has separate state, media and sync paths. Tests verify that Ana and Pablo cannot read each other's state/media with the wrong cookie and that per-person passwords work.

Risks:

- Configuration is the trust boundary: the process user can read every person directory.
- A person with filesystem access can bypass HTTP isolation.
- Shared mode has no administrator/owner role or user lifecycle API; removing a configured person hides data but does not delete it.
- A reverse proxy must preserve path prefixes and should not expose `/data` directly.

## 5. Application state schema

The state is an extensible JSON object owned by the Flutter client. It contains profile/settings, routines, sessions, exercises/custom exercises, notes, nutrition, bodyweight/measures, progress/timeline references, media maps, and other feature data. The server validates only that the root is a JSON object; it does not validate field-level schema or migrations.

This is a deliberate compatibility advantage: the client can add fields without a server release. It is also a governance risk: malformed or oversized semantically invalid state is accepted, and schema/version enforcement is absent.

## 6. Storage and backups

Writes use a temporary file followed by rename for state and media. Before each state write, the prior state is retained once per UTC day in `history/`; old snapshots beyond `GYMMANE_KEEP_DAYS` are removed. Phone backups are ZIP archives containing `gymmane.json` and media files. Docker persists `/data` as a volume. Compose optionally runs Syncthing.

Confirmed limitations:

- Daily history is not an off-host backup and has no integrity manifest or encryption.
- There is no transactional coupling between state JSON and media writes.
- `_atomic` uses a fixed `.tmp` filename; concurrent writers in one process can collide.
- A crash between state and metadata rename can leave a recoverable but inconsistent revision marker.

## 7. Synchronization and conflict resolution

The Flutter app and server exchange ZIP snapshots through a shared folder; they do not make a direct phone-to-server network connection. `PhoneSync` polls every 15 seconds, waits for file size stability, imports newest files per device, merges JSON with `packages/sync`, rewrites media references, and schedules server export 30 seconds after a change.

Merge policy:

- Newer side wins scalar/settings values.
- Keyed lists union by `id`, or by date/kind fallback keys.
- Configured union lists (`checkins`, `awardsSeen`, `trkKnown`) deduplicate.
- Local-only live-session fields remain local.
- Media maps are removed from merged state and reconstructed from files.
- Deletion is not represented; documented behavior is that deletion must occur on both sides.

This protocol is compatible with the Flutter client and can be retained as an import/export adapter around a future database. It is not a general CRDT and has last-writer/union semantics that can preserve stale records or resurrect deleted data.

## 8. Concurrent write safety

The `StateStore` checks an optional client base revision and returns `409` on stale writes. This is useful optimistic concurrency control for sequential requests. There is no mutex around `write`, `_keepHistory`, media writes, or sync merges. Two simultaneous writes can both read the same revision, race on `.tmp`, overwrite each other, or corrupt the intended history boundary.

**Confirmed defect:** concurrency safety is process-local and not sufficient for multiple isolates, replicas, or simultaneous sync/API writes. A production evolution needs a serialized write queue or transactional database while preserving the revision endpoint/header contract.

## 9. Media storage security

Names are restricted to 1–160 ASCII characters and reject `..`; paths are stored below the configured media directory. Writes are atomic and response caching is private/immutable. Authorization is inherited from the containing space.

Risks:

- No content sniffing, virus scanning, image normalization, quota, per-file ownership metadata, or cryptographic integrity check.
- User-controlled extensions determine the response MIME type; a reverse proxy/CDN must not execute uploaded content.
- A valid filename can overwrite an existing file with PUT; the client protocol uses generated names, but the API does not enforce create-only semantics.
- 80 MiB per request is a memory-buffer limit, not a streaming upload limit.

## 10. MCP tools and capabilities

MCP exposes read-only stdio JSON-RPC tools:

1. `get_overview`
2. `list_workouts(days, limit)`
3. `exercise_history(exercise, limit)`
4. `personal_records(limit)`
5. `weekly_summary(weeks)`
6. `body_weight(days)`

The server supports `initialize`, `ping`, `tools/list`, and `tools/call`; unsupported methods return JSON-RPC `-32601`. Tool annotations mark all tools read-only. Inputs are bounded by minimum-positive integer handling and textual exercise matching. Sources are state JSON, backup ZIP, or merged sync folder.

## 11. MCP authentication and isolation

MCP has no authentication layer. It is intended to run locally under the invoking user's OS account, and the command line explicitly grants it a path (`--state`, `--backup`, or `--sync`). Isolation therefore comes from OS filesystem permissions and the MCP host's process sandbox, not from GymMane identity. It cannot safely be exposed as a shared network MCP endpoint without an external authenticated gateway and per-user source mapping.

## 12. Client-server integration

The Flutter client uses `ServerLink` through `MediaStore` for remote media and the server's state API for Web persistence. The native phone app remains offline and synchronizes through ZIP files. The stable compatibility points are the state JSON object, revision headers/base-revision conflict, media route/name contract, and ZIP `gymmane.json` layout. These should be treated as versioned protocol surfaces before any backend replacement.

## 13. Production deployment requirements

Current Docker deployment builds Flutter Web and the Dart server into a scratch image, runs as UID 1000, persists `/data`, exposes port 8080, and has a healthcheck. Compose adds optional Syncthing.

Before internet-facing production use:

- terminate TLS at a hardened reverse proxy;
- restrict network exposure or require VPN access;
- set a strong password and non-default host policy;
- protect and back up `/data` off-host, including restore drills;
- add container image pinning, vulnerability scanning, resource limits and log/metric collection;
- define a backup retention and encryption policy;
- add a serialized write path and migration/schema validation;
- add CSRF/origin controls if cookie auth remains;
- separate MCP processes by OS user or sandbox and never expose raw state paths to untrusted callers.

## 14. PostgreSQL, Redis, object storage, AION Identity and n8n

- **PostgreSQL:** justified for hosted multi-user accounts, transactional state revisions, concurrent writes, queryable history and audit records. Not required for current self-hosted single-document compatibility.
- **Redis:** not justified for the current process. It becomes useful for distributed rate limiting, short-lived sessions, job queues or websocket fanout after horizontal scaling.
- **Object storage:** justified for large media, CDN delivery, lifecycle policies and independent backup. It requires signed URLs/ownership metadata and a compatibility adapter for current `/api/media/<name>` routes.
- **AION Identity:** justified only when product scope adds centralized accounts, MFA, revocation, organization membership or cross-device hosted identity. It must map identities to existing person spaces without changing current local mode.
- **n8n:** not justified by current requirements. It could consume explicit future events for reminders/exports, but should not be introduced into core synchronization or workout writes.

## 15. Test coverage

Executed successfully on 2026-12-12:

- `server/test/server_test.dart`: 15 tests, including revision conflicts, media traversal rejection, password login/lockout, multi-user isolation, sync import/export, history snapshots and static routing.
- `packages/sync/test/merge_test.dart`: 4 tests covering keyed list merge, idempotence, device file parsing and media renaming.
- `mcp/test/mcp_test.dart`: 6 tests covering handshake, all tools, units, merged sync source, missing source errors and stdio framing.

Coverage gaps include TLS/proxy behavior, crash recovery, concurrent writers, large payload/resource exhaustion, malformed field-level state, media MIME/content attacks, password rotation, cookie/CSRF behavior across browsers, backup restore drills, and multi-process/replica deployment.

## 16. Licensing and attribution

The repository is GymMane by InlitX and current product surfaces retain the upstream attribution. The backend, MCP, sync package, Docker assets and documentation should preserve the repository's existing license and attribution files when extracted or rehosted. AION branding must not remove GymMane/InlitX attribution. Third-party package licenses and any future PostgreSQL/object-storage/identity service terms must be inventoried before distribution.

## Confirmed defects vs potential risks

### Confirmed from source/tests

- Optional plaintext HTTP deployment; no built-in TLS.
- Whole-state JSON storage and whole-document PUT protocol.
- Process-local optimistic revision check without serialized writes.
- In-memory login throttling only.
- No MCP authentication beyond OS/path permissions.
- Deletions do not propagate through the sync merge protocol.
- Field-level state validation and schema versioning are absent.

### Potential risks requiring deployment/context confirmation

- Cookie CSRF exposure depends on proxy/browser topology; add explicit Origin/CSRF defenses for internet hosting.
- Media content-type execution risk depends on reverse-proxy headers and browser handling; force download or normalize uploads for untrusted multi-user hosting.
- Shared-mode filesystem and backup access may expose all users to an administrator or compromised container user.
- Memory buffering may become a denial-of-service vector under concurrent large requests.

## Recommended next steps for approval

1. Keep the current HTTP/state/ZIP contracts as a compatibility façade.
2. First harden deployment: HTTPS/VPN, secrets, backups, limits, logs and restore testing.
3. Add serialized writes and crash/concurrency tests without changing the client contract.
4. Define an explicit state schema/version and migration policy.
5. If hosted multi-tenant requirements are approved, introduce PostgreSQL behind the same revision/state adapter; add AION Identity only then.
6. Add object storage only when media scale or CDN requirements justify it.
7. Keep MCP local/read-only; add a separately authenticated gateway only if remote MCP is an approved product requirement.

## Phase 7.3 implementation status

- Hosted environment configuration now fails closed when no password is configured unless explicit `GYMMANE_DEV_LOCAL=true` is used with a loopback host.
- State writes are serialized per process, revision checks occur inside the write queue, temporary filenames are unique, and pending transaction markers restore the previously committed state/metadata pair on restart.
- Negative and malformed revision headers are rejected; hosted authenticated spaces can require a revision header while the legacy direct-constructor/test mode remains explicit.
- Authentication cookies now use random 32-byte tokens, twelve-hour expiry, logout revocation, and restart invalidation through token rotation.
- The filesystem backend remains explicitly single-process; cross-process locking is not implemented.
