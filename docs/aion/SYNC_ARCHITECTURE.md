# AION GYM Unified Cross-Platform Synchronization Architecture

Status: incremental implementation in Phase 7.4.3A; native writes remain gated
Baseline: `f10044b`, branch `aion-gym/phase-4`
Scope: Android, Flutter Web/PWA and the existing self-hosted Dart backend.

## Current implementation status (2026-12-12)

The Web synchronization path now persists each full local state snapshot before a remote write, with a durable one-entry outbox containing its base revision. A `409` retains the local state and a separate conflict record with the remote snapshot and revision; the record references the local snapshot in the existing state key instead of duplicating it. Reconnect restores pending/conflict metadata before attempting remote work. The UI offers explicit keep-local/retry, use-server, and export-both choices. An unknown write outcome is reconciled by comparing the retained snapshot to the server snapshot before clearing the outbox.

This is the existing Web/SharedPreferences storage boundary, not a general durable queue for native platforms. A storage/quota failure is surfaced and the client does not proceed with the remote write when local persistence fails. The previous local value and outbox are retained where the platform allows. Browser storage quotas and platform process-kill behavior still require browser/PWA integration validation; do not enable native writes or claim production-grade multi-device safety from unit tests alone. The server protocol and state JSON shape are unchanged.

## Decision summary

The current Web path already provides a useful protocol seam: `ServerLink` sends complete state JSON, tracks `x-gymmane-rev`, uses `x-gymmane-base-rev` for optimistic concurrency, polls revisions and retries transient failures. Native platforms currently stop at local persistence and use ZIP/Syncthing for cross-device exchange.

The recommended design is to extract the transport and queue behavior behind a platform-independent Dart synchronization client, while preserving the current state JSON and ZIP import/export formats. Android and Web should both save locally first, enqueue an authenticated state operation, retry when online, and surface a conflict instead of silently replacing local data. The first implementation should continue using the existing filesystem-backed Dart server; PostgreSQL, Redis and new backend frameworks are out of scope.

## Existing architecture

### Local persistence

`Store` persists the complete state under the `gymmane_v1` SharedPreferences key. On Web, a person-specific SharedPreferences prefix is used when the server route supplies `meta[name="gymmane-person"]`. The app initializes local storage, then `ServerLink.connect()` attempts to load remote state. If remote state is unavailable, the local state remains usable.

### Web server link

`ServerLink` is a singleton ChangeNotifier. The Web transport uses `package:web`, `fetch`, same-origin credentials, the document base URI and page-visibility callbacks. It:

- reads `/api/state` on connect;
- stores the remote revision and raw JSON;
- polls `/api/rev` every 20 seconds;
- pushes a full state with `PUT /api/state` and `x-gymmane-base-rev`;
- retries failures with 2–30 second backoff;
- on `409`, pulls server state and invokes `onRemote(conflict: true)`;
- maps remote media to `/api/media/<name>`;
- signs out through `/logout`.

The stub transport used by native builds deliberately reports unavailable, so native clients never use this HTTP path today.

### Existing phone synchronization

The native app exports/imports ZIP snapshots through a shared folder. `PhoneSync` on the server and `packages/sync` merge keyed lists, choose a newer scalar side, preserve local-only live-session fields and reconstruct media references. This remains an import/export compatibility path, not the proposed normal online path.

## Actual Web-to-backend evidence

Phase 7.1 ran the existing Web release against the local Dart server at `127.0.0.1:18080` using synthetic state. Health and authenticated info returned `200`; a synthetic workout PUT returned revision `1`; `state.json` contained the workout; restart recovered it; a stale base revision returned `409`; and separate Ana/Pablo credentials were isolated. This validates the existing Web protocol at the HTTP boundary. Browser automation and Android runtime validation were not available, so end-to-end UI interaction and native transport remain unverified.

## Proposed architecture

Introduce a platform-independent synchronization layer with three separable responsibilities:

1. `SyncTransport`: HTTP request/response, authentication, timeouts and media operations.
2. `SyncQueue`: durable outbox of state/media operations, retry/backoff, connectivity wake-up and idempotency.
3. `SyncCoordinator`: local-first state snapshots, revision tracking, remote pulls, conflict records and UI status.

The existing `ServerLink` becomes a Web adapter around the same coordinator rather than a separate implementation. Native builds provide an HTTP transport instead of the current unavailable stub. `Store.save()` remains local-first; synchronization is an asynchronous side effect.

### Local-first write behavior

1. Mutate app state and persist locally immediately.
2. Append a durable outbox entry containing account, device ID, local sequence, base revision, state hash and payload (or a compact operation batch in a later milestone).
3. Attempt upload when authenticated and online.
4. Mark the entry acknowledged only after the server returns the new revision.
5. Retry transient network/5xx failures with bounded exponential backoff and jitter.
6. Keep the local state available when the network is absent.

### Conflict behavior

The first compatible version keeps the complete-state server contract. On `409`, the client must not silently discard the local snapshot. It should retain a conflict record containing local payload, remote payload, base revision and timestamps, then offer:

- reload remote;
- keep local and retry against the newly observed revision;
- export both snapshots for manual recovery.

Automatic field-level merge can reuse `packages/sync` only for explicitly mergeable collections. It must not merge live workout state or destructive settings without a defined policy.

## Sequence diagrams

### Online local-first save

```mermaid
sequenceDiagram
  participant UI as Flutter UI
  participant Store as Local Store
  participant Q as Durable Sync Queue
  participant API as Dart Backend
  UI->>Store: mutate workout
  Store-->>UI: immediate local state
  Store->>Q: enqueue state(baseRev, deviceSeq)
  Q->>API: PUT /api/state + auth + base revision
  API-->>Q: 200 {rev}
  Q->>Store: mark acknowledged / update rev
```

### Offline then reconnect

```mermaid
sequenceDiagram
  participant UI as Flutter UI
  participant Store as Local Store
  participant Q as Durable Queue
  participant Net as Connectivity
  participant API as Dart Backend
  UI->>Store: save locally
  Store->>Q: durable pending entry
  Q-->>API: request fails / no route
  Net-->>Q: connectivity or app-visible event
  Q->>API: retry with idempotency key
  API-->>Q: 200 revision
  Q->>Store: acknowledge
```

### Conflict without silent overwrite

```mermaid
sequenceDiagram
  participant A as Device A
  participant B as Device B
  participant API as Dart Backend
  A->>API: PUT baseRev 4
  API-->>A: 200 rev 5
  B->>API: PUT baseRev 4
  API-->>B: 409 currentRev 5
  B->>B: retain local + remote conflict record
  B->>API: GET state/rev
  B-->>B: user chooses reload, keep-local, or export
```

### Media upload

```mermaid
sequenceDiagram
  participant Store as Local Media Store
  participant Q as Media Queue
  participant API as Dart Backend
  Store->>Q: local media + content hash
  Q->>API: PUT /api/media/{name} + auth + hash
  API-->>Q: acknowledged media metadata
  Q->>Q: mark complete after state references are uploaded
```

## Required API changes

These are proposed additions, not implemented in this phase. Existing routes remain supported:

1. `POST /api/auth/session` or an equivalent native-safe login exchange returning a short-lived access token and refresh token. Do not store the password in the queue.
2. `POST /api/auth/refresh` and `POST /api/auth/revoke` for rotation and device recovery.
3. `GET /api/sync/capabilities` returning protocol version, max payload, media limits and server instance ID.
4. `PUT /api/state` accepts `x-aion-device-id`, `x-aion-client-seq`, `x-aion-idempotency-key`, and returns revision plus server timestamp. Existing base-revision headers remain valid.
5. `409` response includes a stable conflict envelope: current revision, server state hash, optional server state URL and conflict ID.
6. `GET /api/state?since=<rev>` may be added later for efficient pulls; full GET remains the fallback.
7. Media endpoints return content hash, size and revision metadata; uploads support resumable or streamed bodies in a later milestone.
8. `GET /api/devices`, `POST /api/devices`, and revoke operations are required before multi-device account management.

The current filesystem backend can implement these incrementally without changing the Flutter state schema. Token storage, revocation and idempotency require server-side metadata not currently present.

## Required Flutter changes

Proposed files/classes, pending approval:

- Extract `lib/services/server/transport.dart` from the current conditional Web/stub transport contract.
- Add a native HTTP transport using the existing Dart/Flutter networking facilities already allowed by the project; do not add a dependency unless the current platform abstractions cannot satisfy TLS and streaming requirements.
- Refactor `ServerLink` into `SyncCoordinator` plus a compatibility facade retaining current call sites.
- Add a durable outbox store beside `Store` with schema version, device ID, sequence, operation type, retry metadata and encrypted credential reference.
- Add a conflict model and UI status surface; preserve current import/export screens.
- Add lifecycle/connectivity triggers for app resume, network restoration and bounded periodic retry.
- Keep `MediaStore` API unchanged initially; route queued media through a new sync adapter rather than modifying MediaStore in this design phase.

## Authentication and security requirements

Before native HTTP synchronization:

- Require HTTPS for non-localhost connections; certificate validation must remain enabled.
- Replace the shared password-as-Basic model for native clients with short-lived per-device tokens and revocation.
- Store refresh/access credentials in Android Keystore-backed secure storage and the platform Web credential mechanism; never in SharedPreferences or the state JSON.
- Bind tokens to account and device ID, rotate refresh tokens, and support logout/revocation.
- Add CSRF/origin protection for cookie-authenticated Web writes; native token endpoints should not rely on browser cookies.
- Add server-side rate limiting shared across instances, request size limits, audit events and session/device visibility.
- Require idempotency keys for retries to prevent duplicate writes and media effects.
- Validate media size, MIME/content, quotas and ownership; keep uploaded content non-executable.
- Use a server-side conflict envelope and never auto-discard a pending local snapshot.

## Initial sync and device recovery

On first device authorization:

1. Authenticate and obtain account/device metadata.
2. Fetch server state and server revision.
3. If local state is empty, adopt server state.
4. If local state exists, create a local backup and present an explicit adopt/merge choice.
5. Download referenced media with hash verification.
6. Persist the sync cursor and only then enable normal outbox uploads.

If a device is lost, revoke its token. If local storage is damaged, restore the latest local backup, pull server state, and replay only explicit pending entries.

## Migration strategy

### Milestone 0: compatibility tests

Freeze current state JSON, revision headers, ZIP fixtures, media naming and Web behavior. Add contract tests before implementation.

### Milestone 1: shared coordinator on Web

Move current Web behavior behind the platform-independent coordinator without changing endpoints. Preserve `ServerLink` as a facade and prove no behavior change.

### Milestone 2: native read-only transport

Add authenticated native info/state pull and media read. Keep ZIP/Syncthing import/export available and unchanged.

### Milestone 3: native local-first writes

Add durable outbox, retry, idempotency and conflict UI. Enable state writes only after security and recovery tests pass.

### Milestone 4: media queue and recovery

Upload media with hashes, quota enforcement and resumable strategy. Add device revoke and restore flows.

### Milestone 5: optional server storage evolution

Only if scale requires it, place PostgreSQL/object storage behind the same HTTP/state adapter. Do not change Flutter protocol surfaces during the migration.

## Test strategy

- Unit-test queue ordering, crash/restart recovery, deduplication and bounded retry.
- Contract-test current and proposed API envelopes against the Dart server.
- Test stale revisions with two devices and verify conflict records are retained.
- Test offline workout save, process kill, reconnect and replay.
- Test first-device adoption, non-empty local state, lost-device revocation and restore.
- Test media hash mismatch, duplicate upload, retry and unauthorized cross-account access.
- Run Flutter Web, Android and PWA integration tests on localhost/HTTPS fixtures.
- Keep existing server, sync, MCP, import/export, MediaStore and timeline tests unchanged.

## Risks and blockers

- The current native transport is intentionally a permanent stub; native sync requires a real HTTP/TLS transport and secure credential storage.
- Whole-document state writes create large payloads and coarse conflicts; operation-level sync is a future optimization, not a prerequisite for the first compatible release.
- Current server writes are not serialized across concurrent writers; this must be fixed before reliable multi-device writes.
- Current authentication has optional passwords, Basic auth, no token revocation and no built-in TLS.
- Browser automation and Android runtime validation were unavailable in Phase 7.1.
- PWA LAN installation requires HTTPS and correct reverse-proxy handling of route prefixes.
- Existing ZIP deletion semantics and merge rules must remain available for manual import/export compatibility.

## Remaining approval and release gates

The existing architecture is being implemented incrementally without changing the state schema, transport routes, or major storage boundary. Native write synchronization remains gated on durable native storage, explicit idempotency/unknown-outcome handling, process-restart tests, and Android validation. PostgreSQL, Redis, NestJS, object storage, AION Identity and n8n remain deferred until concrete scale or hosted-identity requirements exist.
