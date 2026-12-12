# AION GYM project status

Updated: 2026-12-12
Branch: `aion-gym/phase-4`
Starting checkpoint for conflict-retention work: `24865ad`
Latest verified milestone: `b006aed`

## Current milestone: Phase 7.4.3A — Web conflict retention and local-first state

Status: **implemented locally and full-suite tested; browser/PWA integration validation pending.**

The Web synchronization path now saves each full state snapshot locally before sending it. A one-entry outbox retains the pending snapshot's base revision across reloads. On HTTP `409`, the client keeps the local snapshot and remote snapshot/revision, does not apply the remote state, and offers explicit actions:

- Keep this device's snapshot and retry against the latest server revision.
- Use the latest server snapshot.
- Export both snapshots as JSON before deciding.

The conflict metadata references the local snapshot in the existing person-scoped state key rather than duplicating it. Startup restores pending/conflict state before network writes. A response-lost retry reconciles exact state equality before clearing the queue. Corrupt outbox metadata fails closed without sending and leaves the saved local state untouched. Persistence errors are reported and block a new remote write.

The queue is intentionally a single coalescing complete-state snapshot. No native state upload was enabled. Browser storage quota/reload behavior, Android lifecycle, server-side idempotency, multi-process backend write coordination, and large-state recovery remain release gates.

### Verified checks for this milestone

- `flutter test test\server_link_test.dart`: **7 tests passed** (409 retention, restart restore, pending retry, keep-local/use-server resolution, corrupt metadata safety, persistence-failure blocking, and app-refused remote-update retention).
- `flutter analyze lib\services\server\server_link.dart lib\services\local_store.dart test\server_link_test.dart`: **no issues found**.
- Focused analysis including `lib\app\app_shell.dart`: only the existing `material.dart` deprecation info remained; no errors or new warnings.
- Full `flutter test`: **1,344 passed, 3 skipped**.
- `flutter analyze --no-fatal-infos`: completed successfully. The default full analysis reports 166 info-level deprecation notices and no errors or warnings.
- `flutter gen-l10n`: completed. The six conflict messages are translated in all shipped ARBs; existing untranslated-message and ICU plural warnings remain elsewhere.
- The server suite was rerun: **27 tests passed**; `dart analyze` in `server/`: **no issues found**.
- Production Web assets were built successfully; the isolated local server passed `/api/health`. Interactive browser/PWA quota/reload/dialog integration could not be completed because browser tool calls were interrupted, so this remains pending rather than claimed.

## Completed authentication milestone: Phase 7.4.2A.1

Backend native-auth remediation remains committed at `24865ad`. Current-work validation additionally exercised a synthetic server lifecycle:

- Native login returned no-store token responses; Bearer `/api/info` access succeeded.
- A revisioned synthetic state write succeeded.
- Refresh retained a stable session ID; refresh state and tokens survived server restart.
- Replaying a consumed refresh token returned 401 and revoked the token family.
- Refresh-token logout returned 204 and revoked its associated access token.
- The focused filesystem persistence-failure rollback test passed.

Previously completed package checks at the checkpoint: `dart test` in `server/` (27 tests), server `dart analyze` (no issues), `packages/sync/` tests (4), and `mcp/` tests (6). No Android device, browser, PWA, or hosted deployment validation is claimed.

## Starting checkpoint and repository context

The current work resumed from commit `24865ad`. Pre-existing unrelated worktree changes in `analysis_options.yaml`, `lib/l10n/app_localizations.dart`, `pubspec.lock`, and untracked `.dart_local/` have been preserved and are excluded from this milestone. Localization generation also modified generated locale Dart files to add the new conflict-message getters; only those directly required localization outputs belong to this milestone.

## Next actions and remaining release blockers

1. Native Android Keystore-backed credential storage and read-only auth session code are implemented locally and unit-tested; Android APK compilation is blocked by unavailable repository/toolchain dependencies (Flutter now requires Gradle/AGP versions not present/cached).
2. Validate native Android login/refresh/logout and account switching on a device.
3. Validate real Web/PWA storage, reload, offline, quota failure and explicit conflict choices with browser integration.
4. Before any native writes, define durable native outbox and server idempotency behavior, then test unknown write outcomes, process restart, multi-device conflicts, and recovery.
5. Continue with the dependency gates in [master roadmap](MASTER_ROADMAP.md).

Other unvalidated areas: media synchronization, account recovery, PostgreSQL, Coolify operations, AI Coach/MCP privacy and consent, and platform release readiness. The prior visual implementation status is retained in [implementation status](IMPLEMENTATION_STATUS.md).
