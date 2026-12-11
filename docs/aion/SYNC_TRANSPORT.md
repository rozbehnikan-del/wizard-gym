# AION GYM Shared Synchronization Transport

Status: Phase 7.4.1 implementation
Baseline: `708313d`

## Architecture

`sync_transport.dart` now defines the canonical `TransportReply`, `TransportFailure`, and `SyncTransport` contracts. `transport.dart` re-exports the model and keeps `Reply` as a compatibility typedef, avoiding duplicate response models.

`ServerLink` continues to own the existing Web synchronization lifecycle. It still uses document-relative URLs, browser-managed same-origin cookies, person-specific routes, revision polling, retry behavior, remote callbacks, and media routes. The shared model is deliberately small and does not introduce an offline queue, conflict merger, or media redesign.

## Failure behavior

Responses distinguish platform unavailable, network failure, timeout, cancellation (reserved for future platform adapters), unauthorized, forbidden, revision conflict, malformed response, request rejection, and server failure. `TransportReply.ok` requires both a 2xx status and `TransportFailure.none`.

Revision headers are normalized to lowercase. Missing, malformed, or negative revisions are never substituted with zero. A valid HTTP 204 initial state remains valid because it intentionally has no state body or revision payload.

`ServerLink` rejects successful state responses without a valid non-negative revision and rejects malformed pulled revision headers. A `409` remains a conflict callback; it is never retried against a newer revision automatically.

## Web implementation

The Web adapter continues to use `package:web`, `fetch`, `credentials: same-origin`, and the document base URI. Requests have a 20-second timeout. HTTP failures are classified without exposing cookies or response secrets to application code. Browser cancellation remains limited by the current `fetch` wrapper; a future adapter may add `AbortController` support without changing the shared result model.

## Native implementation

The native conditional transport remains explicitly unavailable. No native credentials are persisted, no Basic authentication is added for production native clients, and no secure-storage dependency is introduced. Existing native offline persistence and ZIP/Syncthing behavior are unchanged.

## Backend compatibility

No backend changes were required. The transport preserves:

- `/api/health`
- `/api/info`
- `/api/rev`
- `/api/state` GET/PUT
- `x-gymmane-rev`
- `x-gymmane-base-rev`
- `401`, `403`, `409`, `204`, and normal 2xx contracts
- person-relative paths such as `/ana/api/state`

Hosted HTTPS, trusted-proxy, CSRF, and revision enforcement remain backend responsibilities. The transport does not bypass them.

## Conflict limitation

The existing `ServerLink` behavior on `409` pulls the remote state and invokes `onRemote(conflict: true)`. It clears the pending write rather than merging it. This preserves existing behavior and avoids silent stale-state overwrite, but it can discard an unsynchronized local snapshot at the application layer. That is a confirmed blocker for multi-device synchronization and must be addressed by the approved conflict-resolution milestone, not this transport milestone.

## Tests

Added `test/server_transport_test.dart` for canonical response classification, failure non-success behavior, and revision parsing. Existing Flutter, server, sync, and MCP suites remain required release gates. Native transport remains covered by its unavailable contract; interactive browser synchronization requires an available browser session.

## Phase 7.4.2 requirements

Before enabling native HTTP synchronization, the backend needs an additive native authentication contract: short-lived device-scoped access tokens, refresh rotation, revocation, and device lifecycle operations. Flutter then needs platform secure credential storage. Neither is implemented here.
