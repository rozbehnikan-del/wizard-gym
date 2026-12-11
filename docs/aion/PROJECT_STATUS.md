# AION GYM project status

Updated: 2026-12-12
Branch: `aion-gym/phase-4`
Repository checkpoint before this work: `8286e70`

## Current milestone: Phase 7.4.2A.1

Status: **implemented, locally validated, and committed on the current branch.**

The backend native-auth contract is now hardened and covered by tests:

- Refresh rotation keeps a stable session ID while retaining prior token hashes for replay detection; replay revokes the entire family.
- Session listing collapses token generations to one device session. Logout accepts either a valid Bearer session or a refresh token and revokes that family.
- Session files are validated as an all-or-nothing snapshot. Malformed, duplicate, or cross-space records fail startup explicitly rather than partially restoring.
- Failed filesystem persistence rolls back the in-memory session mutation.
- Device display names are bounded to 100 characters.
- Hosted HTTPS detection trusts `X-Forwarded-Proto` only when the immediate peer is explicitly configured. A test confirmed an untrusted forwarded HTTPS header is rejected and a configured proxy is accepted.
- Existing cookie/Basic/Web behavior and ZIP/Syncthing paths were not intentionally changed.

### Verified checks

Using Dart 3.14.2 / Flutter 3.50.2 and `PUB_CACHE=G:\dev-cache\pub`:

- `dart test` in `server/`: **27 tests passed**, including native token lifecycle, restart, concurrency, replay, malformed persistence, persistence rollback, Bearer routes, device logout, person-space isolation, no-store responses, and trusted-proxy HTTPS checks.
- `dart analyze` in `server/`: **no issues found**.
- `dart test` in `packages/sync/`: **4 tests passed**.
- `dart test` in `mcp/`: **6 tests passed**.

The root Flutter test suite, Android runtime, interactive browser/PWA, and deployment were not run as part of this backend milestone.

## Starting checkpoint and repository context

The latest committed change at task start was `8286e70` (Phase 7.4.2A). The previously documented backend integration validation was based on `316ab60`; it predates the native token implementation. This task did not treat the newer auth commit as verified until the checks above passed.

The worktree initially contained unrelated local changes in `analysis_options.yaml`, `lib/l10n/app_localizations.dart`, `pubspec.lock`, and untracked `.dart_local/`. They were preserved and excluded from this milestone. Build outputs, `.dart_tool`, and cache files are not project deliverables.

## Next actions

1. Implement native Android authentication and read-only connectivity; do not add uploads.
2. Address the documented Web conflict/data-loss path before any native state-write capability.
3. Continue by the dependency sequence and gates in [master roadmap](MASTER_ROADMAP.md).

## Not yet validated

- Native Android secure-storage lifecycle and device login/logout.
- Web browser interaction and PWA install/reload behavior.
- Durable outbox/conflict recovery across process death and multiple writers.
- Media synchronization, account recovery, PostgreSQL, and Coolify operations.
- AI Coach or remote MCP behavior, privacy/consent, and platform release readiness.

The prior visual implementation status is retained in [implementation status](IMPLEMENTATION_STATUS.md).
