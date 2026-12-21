<!-- VersionTag: 2608.B1.V54.7 -->
# Pipeline Review 2026-12-21: Action Planning Order

`feature:pipeline` `feature:integration` `feature:self-review` `phase:discover` `phase:design`

## 1. Summary

- **Review reference:** `PIPELINE-REVIEW-20261221`
- **Scope:** CI workflows (`.github/workflows/*.yml`), the CronAiAthon modules (Pipeline, Scheduler, BugTracker, ErrorLinker, EventLog, PipelineFlowGraph), 25 pipeline orchestration and todo scripts, pipeline tests, and the live pipeline data (`config/cron-aiathon-pipeline.json`, `todo/QUEUES-ToDo/**`, `todo/_index.json`).
- **Findings logged:** 42 assessment records (14 HIGH, 18 MEDIUM, 10 LOW; 37 Bug candidates, 5 Items2ADD), plus one umbrella planning item, `ToDo-20261221143302-de0b61dd`. These are not approved fixes; reproduce each finding against the current code before changing it. The titles, counts and proposed fixes below describe the original review, not confirmed current behavior.
- **Where they are logged:** Each item is in the registry list for its type and has a mirrored queue file at `todo/QUEUES-ToDo/<prefix>/<id>.json`. Items use status `OPEN`, `outlinePhase: assessment`, `source: Subagent` and `suggestedBy: GitHub-Copilot`. Each one carries an `actionPlanning` object with wave, recommended order, dependencies, the items it blocks, integration domain, heterogeneity axis, effort, risk, evidence (`file:line`), suggested fix and verification.
- **Method:** Static code review plus Python analysis of registry and queue data. PowerShell was not available on the review host, so no script was executed. Each reported issue was re-checked against the cited lines. One reported issue was rejected as a false positive: `Invoke-PipelineItemRecycle` does call `ShouldProcess` at `:913`. Claims that `Join-Path` children with backslashes fail on Linux were downgraded to a lint item (PRV-42), because the PowerShell filesystem provider normalises separators.

## 2. Loading the items in the planning phase

```powershell
Import-Module ./modules/CronAiAthon-Pipeline.psm1 -Force
$review = @(Get-PipelineItems -WorkspacePath . | Where-Object {
    $_.PSObject.Properties['actionPlanning'] -and $_.actionPlanning.reviewRef -eq 'PIPELINE-REVIEW-20261221'
}) | Sort-Object { [int]$_.actionPlanning.order }
$review | Select-Object @{n='Order';e={$_.actionPlanning.order}}, @{n='Seq';e={$_.actionPlanning.seq}}, id, priority, @{n='Wave';e={$_.actionPlanning.wave}}, title
```

The derived artifacts were not refreshed when these records were logged. Treat refresh as data-changing work under PRV-24, after its prerequisites and the safeguards in section 8.

### Tracking and disposition

[Tracker #84](https://github.com/KpeJet2/KPEJET2-PowerShellGUI/issues/84) remains open until every finding has a recorded disposition, not merely until this plan is merged. Record the owner, decision and current-code reproduction or other verification evidence in the linked sub-issue for each finding. A finding may be rejected or deferred with evidence; do not assume the proposed fix is approved.

As of 2026-12-21, the existing Wave 0 sub-issues are [PRV-03 #85](https://github.com/KpeJet2/KPEJET2-PowerShellGUI/issues/85), [PRV-01 #87](https://github.com/KpeJet2/KPEJET2-PowerShellGUI/issues/87), [PRV-02 #88](https://github.com/KpeJet2/KPEJET2-PowerShellGUI/issues/88), [PRV-05 #89](https://github.com/KpeJet2/KPEJET2-PowerShellGUI/issues/89) and [PRV-04 #90](https://github.com/KpeJet2/KPEJET2-PowerShellGUI/issues/90). The other 37 findings still need linked sub-issues; their ordered assessment records are listed below. Do not treat an unlinked record as a recorded disposition.

## 3. Ordering principles

1. **Security first.** CI script injection and scan gaps (PRV-03, PRV-04) come before everything else, following the instruction precedence.
2. **Contracts and tests before conversions.** Define the item schema (PRV-01) and add contract tests for the untested functions (PRV-05) before changing writers.
3. **One writer before data repair.** The locked, atomic registry writer (PRV-02) and routing every writer through the module API (PRV-15) must land before the one-time data migrations in Wave 3. Otherwise the divergence comes back.
4. **Measure before enforcing (heterogeneity).** Add the PS5.1 and Linux CI lanes (PRV-30) as advisory first, fix the OS, engine and encoding issues, then make the lanes blocking.
5. **Ratchet last.** Advisory gates become blocking (PRV-37) only after the baselines are clean.

## 4. Target modular integration layers

Fixes are assigned so that each layer depends only on the layers above it:

| Layer | Responsibility | Issues |
|---|---|---|
| L0 Contract | Item JSON Schema, vocabularies, size caps, legacy alias map | PRV-01, PRV-12, PRV-41 |
| L1 Persistence | Locked, atomic and deterministic registry and queue writes; one encoding policy | PRV-02, PRV-06, PRV-29 |
| L2 Domain API | State machine, counters, compaction, ShouldProcess semantics | PRV-07, PRV-08, PRV-09, PRV-10, PRV-11 |
| L3 Adapters | Scripts, scheduler and error linker as thin wrappers over L2; queue-aware enumeration | PRV-14, PRV-15, PRV-19, PRV-20, PRV-21, PRV-22, PRV-23, PRV-27 |
| L4 Data | One-time backed-up migrations and backlog hygiene | PRV-13, PRV-16, PRV-17, PRV-18, PRV-24 |
| L5 Gates & feedback | CI lanes, ratchets, CI-to-pipeline ingestion, cross-run drift | PRV-03, PRV-04, PRV-05, PRV-30, PRV-31, PRV-32, PRV-33, PRV-34, PRV-37, PRV-38, PRV-39, PRV-40 |
| Cross-cutting | Portability, error visibility and observability | PRV-25, PRV-26, PRV-28, PRV-35, PRV-36, PRV-42 |

## 5. Recommended implementation order

### Wave 0: Safety rails & contracts (5 items)

Close CI security holes and define the schema, single-writer persistence layer and contract tests that every later change builds on.

| # | Seq | Item ID | Type | Priority | Title | Depends on | Effort / Risk |
|---|---|---|---|---|---|---|---|
| 1 | PRV-03 | `Bug-20261221143302-48b4606f` | Bug | HIGH | security.yml secret-scan step interpolates PR-controlled file names into PowerShell source (script injection) | - | S / LOW |
| 2 | PRV-01 * | `Items2ADD-20261221143302-b9a118b1` | Items2ADD | HIGH | Define canonical pipeline item JSON Schema and single-writer contract (CronAiAthon-Pipeline/1.2) | - | M / LOW |
| 3 | PRV-02 | `Bug-20261221143302-a5c1b560` | Bug | HIGH | Registry read-modify-write is non-atomic and unlocked across all writers (lost updates / truncation of 9.1 MB registry) | - | M / MEDIUM |
| 4 | PRV-05 * | `Items2ADD-20261221143302-0db1abc3` | Items2ADD | HIGH | Add contract tests for the 17 untested pipeline functions (queue-path layer, compaction, batch cycle, rollup) | PRV-01 | M / LOW |
| 5 | PRV-04 | `Bug-20261221143302-f211b07e` | Bug | MEDIUM | Secret scan on push diffs only HEAD~1; earlier commits of a multi-commit push are never scanned | PRV-03 | S / LOW |

### Wave 1: Core module correctness (7 items)

Fix CronAiAthon-Pipeline.psm1 defects on top of the W0 writer and tests so the domain API is trustworthy.

| # | Seq | Item ID | Type | Priority | Title | Depends on | Effort / Risk |
|---|---|---|---|---|---|---|---|
| 6 | PRV-06 | `Bug-20261221143302-1c2d39d8` | Bug | HIGH | Update-PipelineItemStatus writes the queue file before committing the registry and rewrites the registry even when the item is not found | PRV-02, PRV-05 | S / MEDIUM |
| 7 | PRV-07 | `Bug-20261221143302-dea0c21a` | Bug | HIGH | Invoke-PipelineRegistryCompact reads nonexistent registry.items, so compaction never runs (registry is 9.1 MB) | PRV-02, PRV-05 | S / MEDIUM |
| 8 | PRV-08 | `Bug-20261221143302-606fff0e` | Bug | MEDIUM | Invoke-PipelineBatchCycle lastChecked stamp never matches (registry.items), would -Compress the registry and swallows errors; custom -WhatIf switch | PRV-02, PRV-05 | S / LOW |
| 9 | PRV-09 | `Bug-20261221143302-90ea29fb` | Bug | MEDIUM | Completion counters and meta.byStatus drift from data (totalItemsDone=2 vs 1,293 DONE/CLOSED; totalItemsCreated=1,603 vs 1,743) | PRV-02, PRV-05 | S / LOW |
| 10 | PRV-10 | `Bug-20261221143302-b4c97312` | Bug | MEDIUM | Status state machine inconsistencies: unknown status bypasses validation; recycle allows DONE->PENDING_APPROVAL that Test-StatusTransition forbids; writers emit 'IN-PROGRESS' | PRV-01 | S / MEDIUM |
| 11 | PRV-11 | `Bug-20261221143302-560cbf7c` | Bug | MEDIUM | Six mutating pipeline functions declare SupportsShouldProcess but never call ShouldProcess; New-PipelineItem returns $null under -WhatIf | PRV-05 | S / LOW |
| 12 | PRV-12 | `Bug-20261221143302-2814d8be` | Bug | MEDIUM | Add-PipelineItem has no default branch for non-canonical types and no duplicate-id, priority or category normalisation | PRV-01 | S / LOW |

### Wave 2: Integration convergence (10 items)

Route scripts, scheduler and error linker through the module API; make enumeration queue-aware; remove duplicated logic.

| # | Seq | Item ID | Type | Priority | Title | Depends on | Effort / Risk |
|---|---|---|---|---|---|---|---|
| 13 | PRV-14 * | `Bug-20261221143302-ea20e555` | Bug | HIGH | Scripts enumerate only the todo/*.json root and miss todo/QUEUES-ToDo/** (silent zero-item runs, missed duplicates) | PRV-05 | M / LOW |
| 14 | PRV-15 * | `Bug-20261221143302-88fde852` | Bug | HIGH | Scripts write pipeline item JSON directly, bypassing Add-PipelineItem/Update-PipelineItemStatus (registry <-> queue divergence) | PRV-01, PRV-02, PRV-14 | M / MEDIUM |
| 15 | PRV-27 | `Bug-20261221143302-067d62d6` | Bug | HIGH | Run-FullPipeline launches every Launch-*.bat in the repo with -Wait by default, including interactive GUI and game launchers | - | S / LOW |
| 16 | PRV-19 | `Bug-20261221143302-e1ffcee4` | Bug | MEDIUM | Scheduler and ErrorLinker create items that break the item contract, and report success when nothing was saved | PRV-01 | S / LOW |
| 17 | PRV-20 | `Bug-20261221143302-bc882cce` | Bug | MEDIUM | Scheduler declares maxConcurrentJobs=1 but never enforces it (no lock in Invoke-CronJob) | PRV-02 | S / MEDIUM |
| 18 | PRV-21 | `Bug-20261221143302-0e81e86e` | Bug | MEDIUM | Scheduler history: a read or parse failure resets history to empty, and the next write overwrites the file (data loss) | - | S / LOW |
| 19 | PRV-22 | `Bug-20261221143302-c61aed3a` | Bug | MEDIUM | Pipeline responsibilities are duplicated across scripts (bundle rebuild, integrity check, status normalisation, registry sync) | PRV-14, PRV-15 | M / MEDIUM |
| 20 | PRV-35 | `Bug-20261221143302-73434a2d` | Bug | MEDIUM | Pipeline gate code suppresses errors silently (P002/P003 violations) | - | S / LOW |
| 21 | PRV-23 | `Bug-20261221143302-1b8b50c6` | Bug | LOW | Queue migration moves non-item artifacts into queues, and CI uploads a path that no script writes | - | S / LOW |
| 22 | PRV-36 | `Bug-20261221143302-595fb92a` | Bug | LOW | Invoke-PipelineMultiPass always records the AI-action finish status as 'success' | - | S / LOW |

### Wave 3: Data reconciliation & backlog hygiene (5 items)

One-time, backed-up migrations: reconcile registry/queue, normalise heterogeneous schemas, shrink oversized items, triage stale WIP, refresh artifacts.

| # | Seq | Item ID | Type | Priority | Title | Depends on | Effort / Risk |
|---|---|---|---|---|---|---|---|
| 23 | PRV-13 | `Bug-20261221143302-22206339` | Bug | HIGH | 33 items embed full XHTML documents in title/description/notes (5.4 MB of the 9.1 MB registry); no field-length cap when items are created | PRV-01, PRV-07 | M / MEDIUM |
| 24 | PRV-16 * | `Bug-20261221143302-56a6a0ea` | Bug | HIGH | Registry and queue files have diverged: 271 disk-only items, 157 registry-only items, 46 file name != id | PRV-02, PRV-15 | M / HIGH |
| 25 | PRV-17 * | `Bug-20261221143302-2df916f1` | Bug | HIGH | All 357 IN_PROGRESS items are stale (219-249 days) and 78 OPEN items are older than 14 days, so the WIP signal is unusable for action planning | PRV-10, PRV-16 | M / MEDIUM |
| 26 | PRV-18 | `Bug-20261221143302-8942f2a2` | Bug | MEDIUM | Stored items mix schemas: mixed-case priority, off-taxonomy categories, null affectedFiles and legacy field names; TodoManager validates only the legacy schema | PRV-01, PRV-12 | M / MEDIUM |
| 27 | PRV-24 | `Bug-20261221143302-caac3e26` | Bug | MEDIUM | Derived artifacts are stale: todo/_index.json was generated 2026-08-16 (1,737 items), but the registry has 1,743 items and was modified 2026-11-26 | PRV-09, PRV-16 | S / LOW |

### Wave 4: Heterogeneity hardening & CI lanes (8 items)

Make behaviour identical across Windows/Linux, PS5.1/PS7 and encodings; add the missing engine/OS CI lanes.

| # | Seq | Item ID | Type | Priority | Title | Depends on | Effort / Risk |
|---|---|---|---|---|---|---|---|
| 28 | PRV-25 | `Bug-20261221143302-8a592d2d` | Bug | MEDIUM | String path filters with Windows separators never match on Linux, so archived and excluded trees leak into scans and bundles | - | S / LOW |
| 29 | PRV-30 | `Items2ADD-20261221143302-9a343715` | Items2ADD | HIGH | Add a PS5.1 Pester lane and a Linux (ubuntu) lane for pipeline modules; the Dual-Engine Test Gate is currently unmet | PRV-25 | M / LOW |
| 30 | PRV-26 | `Bug-20261221143302-bf62135a` | Bug | MEDIUM | Invoke-TodoBacklogPlanner exclusion and area filters are double-escaped and never match on any OS; the script assigns to the automatic $matches variable | PRV-14, PRV-25 | S / LOW |
| 31 | PRV-31 | `Bug-20261221143302-0941e875` | Bug | MEDIUM | refine-smoke-matrix runs -StagedOnly on a fresh checkout, so the staged set is empty and zero files are scanned on both engines | - | S / LOW |
| 32 | PRV-32 | `Bug-20261221143302-5a347c3b` | Bug | MEDIUM | BugTracker Invoke-ParseCheck claims PS5.1 and PS7 parse coverage but parses with the current engine only | PRV-30 | S / LOW |
| 33 | PRV-28 | `Bug-20261221143302-b92f693b` | Bug | LOW | Windows-only pipeline components lack OS guards (Register-CronTask, CronAiAthon-EventLog source registration) | - | S / LOW |
| 34 | PRV-29 | `Bug-20261221143302-2ad19cce` | Bug | LOW | Encoding varies: 58 of 904 queue files have a UTF-8 BOM, and writers differ by engine (PS5.1 -Encoding UTF8 adds a BOM, PS7 does not, Sync writes explicitly without one) | PRV-02 | S / LOW |
| 35 | PRV-42 | `Items2ADD-20261221143302-4bd31d26` | Items2ADD | LOW | Lint backslash-embedded Join-Path children (380 occurrences in 140 files) to protect .NET API consumers | PRV-25 | S / LOW |

### Wave 5: Feedback loop & governance (7 items)

Feed CI findings back into the pipeline, restore cross-run drift baselines and ratchet advisory gates.

| # | Seq | Item ID | Type | Priority | Title | Depends on | Effort / Risk |
|---|---|---|---|---|---|---|---|
| 36 | PRV-33 | `Bug-20261221143302-2b9c3f29` | Bug | HIGH | SIN bugs auto-created in CI are written on an ephemeral runner and discarded, so CI findings never reach the pipeline | PRV-02, PRV-15 | M / MEDIUM |
| 37 | PRV-34 | `Bug-20261221143302-6657d0d7` | Bug | MEDIUM | Nightly convergence 'drift vs last run' only compares passes within the same run; no baseline from a prior run is restored | - | S / LOW |
| 38 | PRV-39 | `Bug-20261221143302-acd5d66a` | Bug | LOW | SASC integrity preflight fails open when its module or function is missing | - | S / LOW |
| 39 | PRV-40 | `Items2ADD-20261221143302-40135969` | Items2ADD | LOW | Pin third-party GitHub Actions to commit SHAs (dorny/test-reporter@v3.3.1, actions/github-script@v9) | - | S / LOW |
| 40 | PRV-37 | `Bug-20261221143302-c49f6a63` | Bug | LOW | Advisory CI gates have no ratchet or expiry, and the extended SIN baseline file is missing | - | S / LOW |
| 41 | PRV-38 | `Bug-20261221143302-904a47c4` | Bug | LOW | Bloat gate exclusion list never applies because $_ is shadowed in a nested Where-Object | - | S / LOW |
| 42 | PRV-41 | `Bug-20261221143302-1eea6576` | Bug | LOW | Pipeline module manifests and headers disagree on version and compatibility metadata | - | S / LOW |

`*` marks an item on the critical path.

## 6. Critical path

PRV-01 -> PRV-05 -> PRV-14 -> PRV-15 -> PRV-16 -> PRV-17

This is the longest dependency chain: schema, then contract tests, then queue-aware enumeration, then the single writer API, then registry/queue reconciliation, then stale-WIP triage. Until this chain is complete, the backlog cannot be trusted for planning. Most other items can run in parallel within their wave once their listed dependencies are done.

## 7. Heterogeneity matrix

| Axis | Issues |
|---|---|
| Item schema / vocabulary generations | PRV-01, PRV-07, PRV-08, PRV-10, PRV-12, PRV-13, PRV-14, PRV-15, PRV-16, PRV-18, PRV-19 |
| Operating system (Windows / Linux) | PRV-25, PRV-26, PRV-27, PRV-28, PRV-42 |
| Engine (PS5.1 / PS7) and concurrency | PRV-02, PRV-20, PRV-22, PRV-30, PRV-31, PRV-32, PRV-41 |
| File encoding (BOM / no BOM) | PRV-29 |
| Not heterogeneity-specific | PRV-03, PRV-04, PRV-05, PRV-06, PRV-09, PRV-11, PRV-17, PRV-21, PRV-23, PRV-24, PRV-33, PRV-34, PRV-35, PRV-36, PRV-37, PRV-38, PRV-39, PRV-40 |

## 8. Update rollout strategy

- **Schema versioning.** Bump `meta.schema` from `CronAiAthon-Pipeline/1.1` to `1.2` only after readers accept both versions through the PRV-01 alias map. Writers should emit only the canonical form.
- **Data migrations (Wave 3).** Run a dry run that produces an audit JSON first. Then take a timestamped backup (the `Sync-PipelineRegistryFromDisk.ps1` pattern), apply the change, and run it a second time to confirm it changes nothing.
- **Gates.** Each new check starts as report-only with a committed baseline, then moves to the ratchet used by `config/pipeline-refine-baseline-full.json`, and becomes blocking last.
- **Rollback.** Changes are small and reversible: one item per PR where practical. Registry backups make the data migrations reversible.
- **Evidence for each item.** Tests for the PS7.6 and PS5.1 lanes (Linux lane once PRV-30 lands), an AI-action log start/finish pair, and a changelog entry.

## 9. Reflection

- **Objective:** Identify pipeline findings for assessment, with enough metadata to sequence implementation.
- **Outcome:** 42 assessment records logged with dependency-ordered waves; the critical path and heterogeneity axes are explicit.
- **Defects prevented:** Claims were checked statically against code. One false positive was rejected, and Linux path-separator claims were downgraded after accounting for provider normalisation.
- **Possible gaps:** The review could not run anything because PowerShell was unavailable on the host. Runtime-only defects, such as Pester failures and timing races, need confirmation in the PRV-05 and PRV-30 lanes.
- **Next safeguards:** The schema test (PRV-01), the registry/queue integrity CI check (PRV-16) and the index-freshness check (PRV-24) would have caught most of the data drift found here.
