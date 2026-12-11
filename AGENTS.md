# AION GYM project instructions

## Project boundaries

- Flutter/Dart app: `lib/`, root `pubspec.yaml`, Android and Web/PWA surfaces.
- Self-hosted Dart backend: `server/`.
- Shared backup merge library: `packages/sync/`.
- Read-only local MCP server: `mcp/`.
- Wear OS companion: `wear/`.
- Current AION technical roadmap and status: `docs/aion/MASTER_ROADMAP.md` and `docs/aion/PROJECT_STATUS.md`.
- Read the directly related architecture documents before changing a protocol or storage boundary.

## Preserve compatibility and ownership

- Keep local workout use available offline. Do not silently discard local state, pending uploads, conflicts, media, or recovery material.
- Preserve the existing state JSON shape, revision headers, ZIP backup format, media naming, Syncthing exchange, account/person-space isolation, Android application ID, and Web storage namespace unless a documented migration explicitly requires otherwise.
- Native automatic uploads must remain disabled until a durable outbox, conflict retention/resolution, idempotent retry behavior, and restart/recovery tests are complete.
- Keep credentials out of SharedPreferences, fitness state, exports, logs, analytics, and MCP-readable data. Native refresh credentials belong in OS-backed secure storage; do not add a credential dependency or change the auth architecture without recording the decision and required approval.
- Preserve `LICENSE`, `ADDITIONAL_TERMS.md`, `CREDITS.md`, upstream GymMane/InlitX attribution, and third-party asset/package notices. Do not replace original exercise media or remove attribution as part of AION branding.
- Do not rewrite unrelated local changes. Inspect `git status` before editing, stage only milestone-owned files, and never push or deploy without explicit approval.

## Implementation and validation

- Make small, focused changes and add tests for each new behavior or fixed defect.
- Use the already populated writable Pub cache when available; on this workstation it is `G:\dev-cache\pub`. Do not commit cache, build, `.dart_tool`, or `.dart_local` files.
- Run relevant checks from the package directory:
  - `flutter test` and `flutter analyze` for Flutter changes.
  - `dart test` and `dart analyze` from `server/`, `packages/sync/`, or `mcp/` for the corresponding Dart package.
- Record only validation commands that actually completed and their observed results. Separate known pre-existing failures from failures introduced by the current change.
- Format only files intentionally changed; avoid reformatting unrelated legacy files.
- Update the relevant architecture docs plus the master roadmap and project status after every milestone. Keep proposals, implemented behavior, known limitations, and validation evidence distinct.
- Commit each independently verified milestone locally with a focused message. Do not amend existing commits or publish branches without approval.

## Security and operations

- Hosted server access requires HTTPS through a configured trusted proxy; never trust forwarded scheme/host metadata from an untrusted peer.
- Keep authentication failures generic and do not log passwords, tokens, or workout payloads.
- The filesystem backend is single-process. Do not imply multi-process or horizontally scaled safety without implementing and validating shared coordination/storage.
- PostgreSQL, object storage, Redis, hosted identity, paid services, and public deployment are not defaults. Record concrete requirements and obtain approval before major architectural or paid-service changes.
- Keep MCP read-only and local unless a separately approved authenticated gateway and per-user authorization model are implemented.
