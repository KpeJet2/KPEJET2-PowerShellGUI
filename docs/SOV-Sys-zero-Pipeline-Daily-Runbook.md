# VersionTag: 2606.B5.V51.4
# SOV-Sys-zero Pipeline Daily Runbook

## 1. Purpose

This runbook operationalizes the workspace instruction model into a daily, repeatable pipeline workflow for building, refining, validating, releasing, and improving code.

Use this document for:

- daily engineering execution
- bug-prevention-first changes
- secure integration work
- cross-tool orchestration
- data structure visualization and reporting
- iterative improvement across release generations

## 2. Scope and Runtime Policy

- Primary engineering target: PowerShell 7.6+ where available.
- Required fallback compatibility: PowerShell 5.1-safe behavior for shared workspace paths.
- Every production-facing change must pass the quality gates defined here.

## 3. Required Feature and Phase Tags

Add these tags to change notes, release notes, and checkpoint logs.

Feature tags:

- feature:core
- feature:refine
- feature:security
- feature:stability
- feature:pipeline
- feature:integration
- feature:observability
- feature:viz
- feature:data
- feature:release
- feature:self-review

Phase tags:

- phase:discover
- phase:design
- phase:implement
- phase:verify
- phase:release
- phase:reflect

## 4. Daily Operational Flow

Follow this sequence for each workday and each non-trivial change.

### Step 0 - Open Daily Run

Checklist:

- [ ] Capture work item title and objective.
- [ ] Add feature and phase tags.
- [ ] Identify impacted files and components.
- [ ] Identify security and compatibility boundaries.

Deliverable:

- Daily run header entry in notes or changelog draft.

### Step 1 - Discover

Checklist:

- [ ] Clarify expected behavior and acceptance criteria.
- [ ] Confirm target data inputs/outputs and error paths.
- [ ] Identify integration dependencies and likely regression zones.

Deliverable:

- One short discovery summary with assumptions.

### Step 2 - Design

Checklist:

- [ ] Choose minimal-risk implementation path.
- [ ] Define validation plan before editing.
- [ ] Define rollback or fallback behavior.
- [ ] Confirm PS7.6 primary and PS5.1 fallback handling.

Deliverable:

- Design notes with test and gate plan.

### Step 3 - Implement

Checklist:

- [ ] Keep changes small, scoped, and reversible.
- [ ] Preserve public behavior unless explicitly changing it.
- [ ] Add or update logging where behavior changes.
- [ ] Keep error handling explicit and actionable.
- [ ] Keep security controls and input validation in place.

Deliverable:

- Code and documentation updates for the scoped change.

### Step 4 - Verify

Checklist:

- [ ] Run smoke checks in PS7.6+.
- [ ] Run fallback smoke checks in PS5.1.
- [ ] Run tests for touched modules/components.
- [ ] Validate success paths and failure paths.
- [ ] Confirm no new regressions in integrated flows.

Deliverable:

- Verification record with pass/fail evidence.

### Step 5 - Release Readiness

Checklist:

- [ ] Confirm version and manifest consistency.
- [ ] Confirm changelog/release notes are updated.
- [ ] Confirm integration compatibility notes are included.
- [ ] Confirm unresolved risks are explicitly documented.

Deliverable:

- Release-ready package of notes and artifacts.

### Step 6 - Reflect and Improve

Checklist:

- [ ] Record objective vs outcome.
- [ ] Record defects prevented by gates.
- [ ] Record defects escaped and root cause.
- [ ] Record one concrete safeguard for the next cycle.

Deliverable:

- Reflection entry linked to the release/change.

## 5. Quality Gate Board (Mandatory)

A change is release-ready only if all gates pass, or an explicit waiver is documented.

1. Build/Execution Gate

- Scripts and modules load without fatal errors.
- Commands run in target runtime paths.

1. Correctness Gate

- No known logic breakages in happy and failure paths.
- Bug fixes include reproducible verification.

1. Security Gate

- No hardcoded credentials/secrets.
- No unsafe dynamic execution.
- External inputs validated before path/process/network usage.

1. Reliability Gate

- Null and empty guards are present where required.
- Encoding is explicit on write operations.
- Errors are logged with useful context.

1. Observability Gate

- Major operations produce structured logs.
- Failure logs include operation, target, and reason.

1. Integration Gate

- Cross-module and cross-tool compatibility validated.
- Tool outputs mapped to report/manifest artifacts.

## 6. SIN and Integrity Controls

Apply SIN governance during implementation and review.

Checklist:

- [ ] No blocking SIN rule violations introduced.
- [ ] No stale TODO/FIXME/HACK in finalized paths.
- [ ] Any exception has rationale, scope, and expiration date.
- [ ] Integrity checks for manifests/reports are preserved.

## 7. Tool Integration Run Pattern

Use this pattern when composing multiple tools in one workflow.

1. Define contract for each tool:

- input schema
- execution model (sync/async)
- output schema
- artifact destination
- failure fallback behavior

1. Execution policy:

- parallelize independent read-only operations
- serialize state-changing writes
- keep deterministic order for dependent actions

1. Artifact policy:

- persist machine-readable outputs in JSON or CSV where possible
- include concise human summary in Markdown or XHTML

## 8. Data Structure Visualization and Reporting

For significant data pipelines, publish all four report views.

1. Structure Snapshot

- Key entities and fields
- Required vs optional fields

1. Flow View

- source -> transform -> output map
- Validation checkpoints and mutation points

1. Health Metrics

- input/output counts
- error/retry/drop counts
- timing/throughput where available

1. Release Delta View

- compare current output shape to previous release
- flag schema or behavior compatibility impacts

Recommended artifact locations:

- logs/
- reports/
- Report/
- docs/

## 9. Daily Checklist Card Template

Copy this section into your daily note for each non-trivial work item.

Work Item:

- Title:
- Owner:
- Date:
- Feature tags:
- Phase tags:

Execution:

- [ ] Discover complete
- [ ] Design complete
- [ ] Implement complete
- [ ] Verify complete
- [ ] Release notes complete
- [ ] Reflection complete

Gate status:

- Build/Execution: PASS | FAIL | WAIVED
- Correctness: PASS | FAIL | WAIVED
- Security: PASS | FAIL | WAIVED
- Reliability: PASS | FAIL | WAIVED
- Observability: PASS | FAIL | WAIVED
- Integration: PASS | FAIL | WAIVED

Evidence:

- PS7.6+ smoke result:
- PS5.1 fallback result:
- Tests run:
- Artifacts generated:

Risk and Exceptions:

- Open risks:
- Exception rationale (if any):
- Exception expiration (if any):

## 10. Reflection Template

Use this at the end of each work item and release generation.

- Objective:
- Outcome:
- Defects prevented:
- Defects escaped:
- Root cause summary:
- Next safeguard to add:
- Next iteration focus:

## 11. Hotfix Lane

For urgent production fixes, still enforce minimum controls.

Minimum required before merge:

- [ ] Reproduction and scope identified
- [ ] Security gate passed
- [ ] Reliability gate passed
- [ ] Targeted verification passed in at least one engine and fallback risk documented
- [ ] Post-release reflection entry added within one cycle

## 12. Definition of Done

A change is done when:

- all required steps are complete
- all mandatory gates are PASS or approved WAIVED
- release and reflection artifacts exist
- integration and reporting outputs are updated where relevant

## 13. Advisory pipeline item contract

`feature:pipeline` `feature:data` `feature:observability`

The canonical item shape is described by `config/schemas/pipeline-item.schema.json`.
Required fields are `id`, `type`, `title`, `status`, `priority`, `category`,
`created`, and `modified`. IDs are 1-128 ASCII letters, digits, dot, underscore
or hyphen, beginning with a letter or digit. Titles are 1-512 characters;
categories are 1-128; descriptions are optional and at most 65,536. Required
text cannot be whitespace. The schema lists the allowed types, statuses, and
priorities. `created` and `modified` are ISO 8601 date-times with an explicit
timezone. Optional `affectedFiles` is an array of at most 128 workspace-relative
references, each 1-1,024 characters, with no absolute path, URI, control
character or `..` path segment. References are identifiers, not proof that a
file exists; do not resolve or open them without separate path safety checks.
Other properties remain allowed.

The intended owner of registry and mirrored item writes is
`modules/CronAiAthon-Pipeline.psm1`: `Add-PipelineItem` for creation and the
module's lifecycle commands, including `Update-PipelineItemStatus`, for updates.
This is the target ownership contract, not a claim that existing scripts
already comply. The current write format and other writers are unchanged;
centralizing and locking all writes is follow-up work.

`Test-PipelineItemSchema` reads a copy and returns `valid`, a normalized
contract-field `item`, and structured `issues`. It accepts `todo_id` for `id`;
`detail` for `description`; `created_at` or `createdAt` for `created`;
`modified_at`, `modifiedAt`, or `lastUpdated` for `modified`; and `affects`
or `file_refs` for `affectedFiles`. A legacy single file string becomes a
one-element array; `TodoItem` becomes `ToDo`. Type and state aliases use the
existing module normalizers; priority is case-insensitive. Aliases are checked
in the order listed after the canonical name. Conflicting values are reported
as `ambiguous-alias`, not silently treated as valid; equivalent timezone-aware
timestamps represent the same instant. No missing field is inferred from a
file name or defaulted. `notes` is not a description alias because it can
contain independent information. Improvement records without a type, category,
or timestamp are reported, even though their other legacy fields are readable.
Unknown extension fields are preserved in source but omitted from the
normalized projection. Never persist that projection as a replacement record.

Run the read-only inventory from the repository root:

```powershell
$report = & ./scripts/Get-PipelineItemContractReport.ps1
$report | Select-Object contract, mode, itemsChecked, invalidItems, findingsCount, counts
$report.findings | Where-Object code -eq 'ambiguous-alias'
```

The report covers the five registry lists and every JSON file in
`todo/QUEUES-ToDo` recursively. Registry and queue mirrors are counted
separately. Malformed JSON and non-item artifacts are reported, not discarded.
`invalidItems` counts inspected objects with findings; malformed JSON and
invalid registry lists are findings but are not counted as inspected items.
The checked-in `config/pipeline-item-contract-baseline.json` is a snapshot of
the cited source revision, not an enforcement threshold. Compare counts and
inspect individual findings before any future ratchet; no CI gate or automatic
rewrite is enabled. Re-run after data changes rather than assuming counts are
stable. PS 7.6 is the primary runtime; the implementation avoids PS7-only
syntax and uses a PS5.1 JSON parsing fallback. PS5.1 runtime verification remains
necessary on a Windows host.

Reflection: the goal was a shared read-only contract before migration. Historical
absolute file references and incomplete improvement records remain visible
rather than being silently repaired. Focused compatibility and non-mutation
tests guard the reader; later ownership and migration work must address the
remaining baseline before enforcement.



