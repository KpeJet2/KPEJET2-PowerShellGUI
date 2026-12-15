# VersionTag: 2607.B7.V53.0
# SupportPS5.1: yes
# SupportsPS7.6: yes
# feature:pipeline feature:stability phase:verify
<#
.SYNOPSIS
    Entry point for the Full Pester Suite CI job.
.DESCRIPTION
    Discovers and invokes all *.Tests.ps1 files in the tests/ directory via Pester v5.
    Returns a result object whose .summary property contains total, passed, and failed counts.
    Writes JUnit XML output to testResults.xml in the workspace root.
.PARAMETER RequirePester
    When $true, errors and exits if Pester 5+ is not available.
.PARAMETER Suite
    'Full' (default) runs every *.Tests.ps1. 'Core' runs a curated fast subset of the most
    important contract/unit tests (no workspace-wide scans or smoke suites) for quick PR cycles.
.PARAMETER PesterOnly
    When present, restricts execution to Pester test files only (*.Tests.ps1).
.OUTPUTS
    [PSCustomObject] with a .summary property: { total, passed, failed, skipped }
#>
[CmdletBinding()]
param(
    [bool]   $RequirePester            = $false,
    [switch] $PesterOnly,
    [ValidateSet('Full','Core')]
    [string] $Suite = 'Full'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── Pester availability check ────────────────────────────────────────────────
$pesterMod = Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -ge [version]'5.0' } | Sort-Object Version -Descending | Select-Object -First 1
if (-not $pesterMod) {
    if ($RequirePester) {
        Write-Error 'Pester 5+ is required but not available. Run: Install-Module Pester -RequiredVersion 5.7.1 -Force -SkipPublisherCheck -Scope CurrentUser'
        exit 1
    }
    Write-Warning 'Pester 5+ not found; attempting to install…'
    Install-Module Pester -RequiredVersion 5.7.1 -Force -SkipPublisherCheck -Scope CurrentUser
}

Import-Module Pester -MinimumVersion '5.0' -Force

# ── Discover test files ───────────────────────────────────────────────────────
$testsRoot   = $PSScriptRoot
$repoRoot    = Split-Path $testsRoot -Parent
$xmlOutput   = Join-Path $repoRoot 'testResults.xml'

$testFiles = @(Get-ChildItem -Path $testsRoot -Filter '*.Tests.ps1' -File |
    Sort-Object Name)

if ($Suite -eq 'Core') {
    $coreNames = @(
        'SyntaxGuard','PwShGUICore','PwShGUI-IntegrityCore','PwShGUI-KillSwitch','PwShGUI-VersionManager',
        'PwShGUI-PSVersionStandards','PwShGUI-AutoCorrectGate','PwShGUI-EventLogAdapter','PwShGUI-ConvoVault',
        'SINGovernance','VersionTag-Canonical','Invoke-SINPatternScanner','CI-Gates','Invoke-PreCommitValidation',
        'Invoke-StuckInPipeGate','Invoke-DeanBPipelineGate','Invoke-TheGateBouncer','Invoke-PipelineIntegration',
        'CronAiAthon-Pipeline','CronAiAthon-Scheduler','CronAiAthon-BugTracker','CronAiAthon-EventLog',
        'CronAiAthon-ErrorLinker','Start-LocalWebEngine','CertHubAndApprovalsSurface','AVPN-Tracker',
        'PKIChainManager','SASC-Adapters','AssistedSASC'
    ) | ForEach-Object { "$_.Tests.ps1" }
    $testFiles = @($testFiles | Where-Object { $coreNames -contains $_.Name })
    Write-Host "Suite=Core: $($testFiles.Count) of $($coreNames.Count) curated files present."
}

if ($testFiles.Count -eq 0) {
    throw 'No *.Tests.ps1 files found under tests/.'
}

Write-Host "Discovered $($testFiles.Count) test file(s) under '$testsRoot'."

# ── Configure Pester ──────────────────────────────────────────────────────────
$pesterConfig = New-PesterConfiguration
$pesterConfig.Run.Path              = $testFiles.FullName
$pesterConfig.Run.Exit              = $false   # we handle exit ourselves
$pesterConfig.Run.PassThru          = $true
$pesterConfig.Output.Verbosity      = 'Normal'
$pesterConfig.TestResult.Enabled    = $true
$pesterConfig.TestResult.OutputPath = $xmlOutput
$pesterConfig.TestResult.OutputFormat = 'JUnitXml'

# ── Run ───────────────────────────────────────────────────────────────────────
$run = Invoke-Pester -Configuration $pesterConfig
if ($null -eq $run) { throw 'Pester returned no result.' }

# ── Build summary result ──────────────────────────────────────────────────────
$total   = [int]$run.TotalCount
$passed  = [int]$run.PassedCount
$failed  = [int]$run.FailedCount
$skipped = [int]$run.SkippedCount

$result = [PSCustomObject]@{
    summary = [PSCustomObject]@{
        total   = $total
        passed  = $passed
        failed  = $failed
        skipped = $skipped
    }
    xmlOutput = $xmlOutput
    run       = $run
}

Write-Host "Results: total=$total  passed=$passed  failed=$failed  skipped=$skipped"
if ($total -le 0 -or $run.Result -ne 'Passed' -or [int]$run.FailedContainersCount -gt 0 -or [int]$run.FailedBlocksCount -gt 0) {
    throw "Pester did not pass: result=$($run.Result), total=$total, failed=$failed, failed containers=$($run.FailedContainersCount), failed blocks=$($run.FailedBlocksCount)."
}

return $result
