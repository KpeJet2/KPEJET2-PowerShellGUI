# VersionTag: 2607.B7.V53.0
#Requires -Version 5.1
<#
.SYNOPSIS
    Report advisory pipeline item contract findings without changing source files.
#>
[CmdletBinding()]
param(
    [string]$WorkspacePath = (Split-Path $PSScriptRoot -Parent)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'modules') 'CronAiAthon-Pipeline.psm1') -Force

$findings = [System.Collections.Generic.List[object]]::new()
$counts = @{}
$checked = 0
$invalid = 0

function Add-ContractFinding {
    param([string]$Source, [string]$Code, [string]$Field, [string]$Message)
    $findings.Add([pscustomobject]@{ source = $Source; code = $Code; field = $Field; message = $Message })
    $key = if ($Field) { "$Code`:$Field" } else { $Code }
    if (-not $counts.ContainsKey($key)) { $counts[$key] = 0 }
    $counts[$key]++
}

function Add-ContractItem {
    param([AllowNull()]$Item, [string]$Source)
    $script:checked++
    $result = Test-PipelineItemSchema -Item $Item
    if (-not $result.valid) { $script:invalid++ }
    foreach ($issue in @($result.issues)) {
        Add-ContractFinding -Source $Source -Code $issue.code -Field $issue.field -Message $issue.message
    }
}

function Read-ContractJson {
    param([string]$Path)
    $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
        return ,(ConvertFrom-Json -InputObject $json -DateKind String -ErrorAction Stop)
    }
    return ,(ConvertFrom-Json -InputObject $json -ErrorAction Stop)
}

$registryPath = Join-Path (Join-Path $WorkspacePath 'config') 'cron-aiathon-pipeline.json'
try {
    $registry = Read-ContractJson -Path $registryPath
} catch {
    throw "Cannot read pipeline registry '$registryPath': $($_.Exception.Message)"
}
foreach ($listName in @('featureRequests', 'bugs', 'items2ADD', 'bugs2FIX', 'todos')) {
    $property = $registry.PSObject.Properties[$listName]
    if ($null -eq $property -or $property.Value -isnot [array]) {
        Add-ContractFinding -Source 'config/cron-aiathon-pipeline.json' -Code 'invalid-list' -Field $listName -Message 'Registry list is missing or not an array.'
        continue
    }
    for ($i = 0; $i -lt @($property.Value).Count; $i++) {
        Add-ContractItem -Item $property.Value[$i] -Source "config/cron-aiathon-pipeline.json#${listName}[$i]"
    }
}

$queueRoot = Join-Path (Join-Path $WorkspacePath 'todo') 'QUEUES-ToDo'
if (-not (Test-Path -LiteralPath $queueRoot -PathType Container)) {
    throw "Cannot read pipeline queue directory '$queueRoot'."
}
foreach ($file in @(Get-ChildItem -LiteralPath $queueRoot -Filter '*.json' -File -Recurse | Sort-Object FullName)) {
    $relative = $file.FullName.Substring($queueRoot.Length).TrimStart([char[]]@('/','\')) -replace '\\', '/'
    $source = "todo/QUEUES-ToDo/$relative"
    try {
        $item = Read-ContractJson -Path $file.FullName
    } catch {
        Add-ContractFinding -Source $source -Code 'invalid-json' -Field '' -Message $_.Exception.Message
        continue
    }
    Add-ContractItem -Item $item -Source $source
}

$orderedCounts = [ordered]@{}
foreach ($key in @($counts.Keys | Sort-Object)) { $orderedCounts[$key] = $counts[$key] }
[pscustomobject]@{
    contract = 'CronAiAthon-Pipeline/item-1'
    mode = 'report-only'
    itemsChecked = $checked
    invalidItems = $invalid
    findingsCount = $findings.Count
    counts = $orderedCounts
    findings = @($findings.ToArray())
}
