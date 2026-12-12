# AION GYM master roadmap

Updated: 2026-12-12
Current branch: `aion-gym/phase-4`
Starting checkpoint: `24865ad` — Phase 7.4.2A.1 authentication remediation and validation

This roadmap is the authoritative milestone sequence. See [project status](PROJECT_STATUS.md) for the latest verified checkpoint, local environment, test evidence, and active blockers. Work remains local unless a remote push or public deployment is explicitly approved.

## Principles and release gates

1. Keep the existing GymMane license, attribution, Android application ID, state format, ZIP/Syncthing flow, Web/PWA origin behavior, and local-first training experience compatible.
2. Never claim a test, device check, restore, or deployment that was not actually run.
3. Keep passwords/tokens out of state, preferences, exports, logs, and MCP data.
4. Do not enable automatic native state uploads until conflict retention, durable pending writes, idempotency, and restart recovery prevent data loss.
5. Keep filesystem hosting single-process. Introduce PostgreSQL only when verified requirements justify its operational cost and a migration/backup plan is approved.
6. Require explicit approval for destructive data changes, major architectural changes outside the accepted designs, paid services, remote pushes, and public deployment.

## Milestones

| Sequence | Milestone | Status | Exit criteria |
| --- | --- | --- | --- |
| 1 | Phase 7.4.2A.1 — authentication remediation and validation | **Complete locally** | Stable session IDs; strict session restoration; serialized refresh/replay revocation; safe logout; trusted-proxy HTTPS enforcement; backend route/store tests, analysis, synthetic runtime lifecycle and persistence-failure checks pass. |
| 2 | Phase 7.4.2B — native Android authentication | **Core implemented locally; Android validation blocked** | Native HTTPS transport; Keystore-backed refresh credential; access-token memory lifecycle; single-flight refresh; explicit sign-out/account switch; read-only connectivity verified on Android. No uploads. |
| 3 | Phase 7.4.3A — conflict retention and offline state synchronization | **Web implementation complete locally; browser validation pending** | Fix Web `409` overwrite; persist local state before network writes; preserve both snapshots in person-scoped storage; explicit keep-local/use-remote/export decision; pending state survives restart/retry; test storage failure. Validate browser/PWA quotas and recovery before release. |
| 4 | Phase 7.4.3B — native synchronization | **Pending; gated on 2 and 3** | Local-first durable outbox, revision/idempotency protocol, bounded retry, connectivity/app-resume handling, multi-device and unknown-write-outcome tests. ZIP/Syncthing remains supported. |
| 5 | Phase 7.4.4 — media synchronization | **Pending** | Durable media queue; ownership and size validation; content hashes; retry/resume strategy; state references published only after verified media; deletion policy and recovery tests. |
| 6 | Phase 7.4.5 — device recovery and account lifecycle | **Pending** | Session/device list and revoke flows; backup/restore drills; account switching with namespace isolation; explicit local-data retention and migration; lost-device recovery exercises. |
| 7 | Phase 7.5 — account management | **Pending; architecture decision required** | Define account creation, password changes/reset, ownership/admin roles, recovery, rate limiting, data export/deletion and person-space migration before implementing hosted identity. |
| 8 | Phase 7.6 — PostgreSQL evaluation/integration | **Conditional / not justified by current evidence** | Adopt only for a documented need such as multi-process concurrency, hosted multi-tenant operations, or transactional audit/query requirements. Preserve API, revisions, filesystem/ZIP compatibility, migrations, backup and rollback. |
| 9 | Phase 7.7 — Coolify deployment preparation | **Pending** | Private-network-only backend, trusted proxy addresses, TLS, strong secret configuration, durable volume, resource/body limits, health checks, observability and restore drill. Preparation only; public deployment requires approval. |
| 10 | Phase 8 — AI Coach and MCP integration | **Pending; privacy and product scope required** | Keep current MCP read-only/local by default; define user consent, data minimization, authorization, retention and advisory-only AI output. No automatic workout changes or paid AI services without approval. |
| 11 | Phase 9 — UI/UX refinement | **In progress in existing Phase 5 work** | Continue the feature-parity inventory and 62-frame design review; validate accessibility, localization, RTL, responsive sizes, keyboard/touch flows and regressions without changing workout behavior unnecessarily. |
| 12 | Phase 10 — Android, Web and PWA release preparation | **Pending** | Android upgrade/signing validation; Web/PWA secure-origin install, storage continuity and offline behavior; browser/device QA; complete platform parity checklist, licensing review, release notes and rollback plan. No public release without approval. |

## Dependency order

- Authentication backend remediation precedes native client authentication.
- Native read-only authentication precedes any native writes.
- Durable conflict handling and outbox recovery precede state uploads.
- State synchronization precedes media synchronization; state references must not outlive missing media.
- Account lifecycle and device recovery precede hosted multi-user operation.
- PostgreSQL is optional and must follow measured need, not precede it.
- Coolify preparation requires the single-process/filesystem constraints to be either explicitly accepted or addressed.
- AI/MCP exposure requires privacy/consent and per-user authorization decisions.
- Platform release QA follows functional/security gates and must preserve upgrade compatibility.

## Current release blockers

- Web 409 handling now retains the local and remote snapshots and presents explicit resolution choices; focused restart/recovery tests pass. Browser/PWA quota and reload integration tests remain outstanding, and native writes remain gated.
- Native Flutter authentication/storage/transport is not implemented. Backend token tests are not Android device validation.
- The filesystem session/state stores are process-local/single-server. Multi-replica Coolify or PostgreSQL deployment is not validated.
- No public deployment, hosted AI service, or paid service is authorized by this roadmap.

## Per-milestone record

## 2026-12-12 update

- Resumed from `24865ad`; the synthetic authentication lifecycle and focused persistence rollback validation were completed against that checkpoint.
- Implemented the Web pending snapshot/outbox and conflict recovery path. See [sync transport](SYNC_TRANSPORT.md) and [sync architecture](SYNC_ARCHITECTURE.md) for exact behavior and remaining constraints.
- Full Flutter tests passed (1,344 passed, 3 skipped); the server suite passed (27 tests). Full Flutter analysis passes with informational deprecation notices excluded; the default run reports existing info-level deprecations and no errors or warnings.
- Do not enable native state uploads until browser storage behavior is validated and the native outbox/idempotency/restart gates are satisfied.

Each milestone updates [project status](PROJECT_STATUS.md), the directly related architecture/security documentation, tests, and a local commit. Add new dated entries here as work is completed; retain prior evidence and mark unverified work as pending.
