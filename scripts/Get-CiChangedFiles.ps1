# VersionTag: 2605.B5.V46.1
#Requires -Version 5.1
<#
.SYNOPSIS
    Collects the files changed by a CI event (push range, PR, or manual run).
.DESCRIPTION
    push: diffs the event's before..after revisions (full push range).
          New branch (all-zero before) diffs against the merge-base with origin/<DefaultBranch>,
          or the empty tree when no such base exists.
    pull_request: diffs origin/<BaseRef>...HEAD (kept separate from push logic).
    other: diffs HEAD~1..HEAD.
    A failed diff or missing base revision throws; it is never treated as an empty scan.
#>
[CmdletBinding()]
param(
    [string]$EventName = $env:GITHUB_EVENT_NAME,
    [string]$Before,
    [string]$After = 'HEAD',
    [string]$BaseRef = $env:GITHUB_BASE_REF,
    [string]$DefaultBranch = 'main',
    [string]$RepoRoot = '.'
)

function Invoke-GitLines {
    param([string[]]$GitArgs)
    $out = & git -C $RepoRoot @GitArgs 2>&1
    $code = $LASTEXITCODE
    $global:LASTEXITCODE = 0
    return [pscustomobject]@{ Code = $code; Lines = @($out | ForEach-Object { "$_" }) }
}

function Test-Revision {
    param([string]$Rev)
    (Invoke-GitLines @('rev-parse', '--verify', '--quiet', "$Rev^{commit}")).Code -eq 0
}

$zero = '^0+$'
$diffArgs = $null

switch ($EventName) {
    'push' {
        if (-not $After) { $After = 'HEAD' }
        if (-not (Test-Revision $After)) { throw "Push head revision '$After' is not available." }
        if ([string]::IsNullOrWhiteSpace($Before) -or $Before -match $zero) {
            $mb = $null
            if (Test-Revision "origin/$DefaultBranch") {
                $r = Invoke-GitLines @('merge-base', "origin/$DefaultBranch", $After)
                if ($r.Code -eq 0 -and $r.Lines.Count -gt 0) { $mb = $r.Lines[0] }
            }
            if ($mb) { $diffArgs = @('diff', '--name-only', $mb, $After) }
            else {
                $diffArgs = @('ls-tree', '-r', '--name-only', $After)
            }
        }
        else {
            if (-not (Test-Revision $Before)) { throw "Push base revision '$Before' is not available in history (force-push or shallow clone)." }
            $diffArgs = @('diff', '--name-only', $Before, $After)
        }
    }
    'pull_request' {
        if (-not $BaseRef) { throw 'pull_request event requires BaseRef.' }
        if (-not (Test-Revision "origin/$BaseRef")) { throw "PR base 'origin/$BaseRef' is not available." }
        $diffArgs = @('diff', '--name-only', "origin/$BaseRef...$After")
    }
    default {
        if (-not (Test-Revision "$After~1")) { throw "Parent of '$After' is not available." }
        $diffArgs = @('diff', '--name-only', "$After~1", $After)
    }
}

$res = Invoke-GitLines $diffArgs
if ($res.Code -ne 0) { throw "git $($diffArgs -join ' ') failed: $($res.Lines -join '; ')" }
@($res.Lines | Where-Object { $_ })
