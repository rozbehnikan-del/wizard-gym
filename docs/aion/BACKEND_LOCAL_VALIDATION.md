# AION GYM Local Backend Validation

Validation date: 2026-12-12
Branch: `aion-gym/phase-4` at `316ab60`
Scope: existing Dart server and existing Flutter Web release; synthetic data only.

## Startup requirements

The server requires Dart SDK `^3.11.0`, the server package dependencies, and a Flutter Web output directory. The tested local command used the pinned Dart executable from Flutter 3.41.2:

```powershell
$env:GYMMANE_HOST = '127.0.0.1'
$env:GYMMANE_PORT = '18080'
$env:GYMMANE_DATA = '<temporary-directory>'
$env:GYMMANE_WEB = '<repo>\build\web'
$env:GYMMANE_PASSWORD = 'test-pass-7'
$env:GYMMANE_PEOPLE = 'Ana:ana-pass-1,Pablo:pablo-pass-2'
$env:GYMMANE_SYNC = 'off'
$env:GYMMANE_KEEP_DAYS = '3'
dart run server/bin/server.dart
```

The server started successfully as version `1.1.0` on `http://127.0.0.1:18080`, bound only to localhost. The Flutter Web release directory was served by the same process. The temporary data directory was created under the OS temp directory and was not added to Git.

## Runtime evidence

| Check | Result |
| --- | --- |
| `GET /api/health` | `200`, `{ "ok": true }` |
| Authenticated `GET /ana/api/info` | `200`, `rev: 1`, `auth: true`, person `Ana`, sync disabled |
| Authenticated `GET /ana/api/state` before write | `204` in the empty initial state; after write returned the synthetic state |
| Flutter Web `GET /ana/` | `200`, served `index.html` from `build/web` |
| Synthetic state PUT | `200`, revision `1` |
| Filesystem persistence | `state.json` contained the synthetic profile and `synthetic-1` workout |
| Restart recovery | After stopping and restarting the process against the same temp directory, authenticated state GET returned the same synthetic profile/workout |
| Revision conflict | A stale `x-gymmane-base-rev: 0` write returned `409` after revision `1` |
| Wrong-person credentials | Pablo credentials against `/ana/api/state` returned `401` |
| Pablo isolation | Pablo credentials against `/pablo/api/state` returned `204`; no Ana state was visible |

The local backend remained running at the end of validation in the interactive process session. It is not publicly exposed. Stop it with Ctrl+C in that session.

## Synthetic state used

```json
{
  "profile": {"name": "Synthetic Ana"},
  "sessions": [
    {"id": "synthetic-1", "n": "Test Workout", "d": "2026-12-12T10:00:00.000Z", "dur": 1800, "ex": []}
  ]
}
```

No production, user, credential, or generated data was committed.

## Client synchronization findings

The Flutter Web client detects the server through `ServerLink.connect()`, reads `api/state`, tracks the `x-gymmane-rev` response header, polls `api/rev` every 20 seconds and pushes complete state JSON with `x-gymmane-base-rev`. A `409` causes a pull and conflict callback rather than an automatic merge in the client. Remote media uses the existing `/api/media/<name>` routes. Phone/Android synchronization remains filesystem ZIP exchange through Syncthing; it does not directly connect to this HTTP server.

This means the Web client can use the local server without a client rewrite when the page is served by the server and the route prefix is correct. The Android/native client cannot use this backend as a direct HTTP sync target under the current architecture; it requires the existing shared-folder synchronization path.

## Platform blockers and limitations

- **Android direct server use:** not supported by the current product design; the phone app is intentionally offline and uses Syncthing/ZIP backups.
- **PWA:** Web/PWA operation works when served from the backend, but installation requires HTTPS or localhost. The local validation used localhost; LAN PWA installation still needs HTTPS.
- **Production exposure:** no built-in TLS; use a VPN or HTTPS reverse proxy. Do not expose port 18080/8080 directly to the internet.
- **Client conflict behavior:** stale Web writes receive `409` and the client pulls remote state; conflict resolution remains the existing whole-document behavior.
- **Multi-user administration:** tested isolation is route/password/filesystem based; there is no account-management or role API.
- **Synthetic validation scope:** no real account data, external Syncthing device, Android runtime, browser automation, or public deployment was used.

## Tests run

Using the pinned Dart executable:

- `server/test/server_test.dart`: 15 passed.
- `packages/sync/test/merge_test.dart`: 4 passed.
- `mcp/test/mcp_test.dart`: 6 passed.

No source code, dependencies, MediaStore, timeline tests, or unrelated local modifications were changed.
