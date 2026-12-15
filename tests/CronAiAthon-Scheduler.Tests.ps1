# VersionTag: 2607.B7.V53.0
# SupportPS5.1: null
# SupportsPS7.6: null
# SupportPS5.1TestedDate: null
# SupportsPS7.6TestedDate: null
<#
.SYNOPSIS  CronAiAthon-Scheduler module Pester tests.
.DESCRIPTION
    Tests for CronAiAthon-Scheduler.psm1: task scheduling, cron cycle orchestration,
    and timer-based job management.
    Requires Pester v5+.
#>
#Requires -Version 5.1
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

BeforeAll {
    $modulePath = Join-Path $PSScriptRoot '..\modules\CronAiAthon-Scheduler.psm1'
    Import-Module $modulePath -Force
}

Describe 'CronAiAthon-Scheduler Module' {
    It 'Imports successfully' {
        Get-Module 'CronAiAthon-Scheduler' | Should -Not -BeNullOrEmpty
    }
    It 'Exports required scheduler functions' {
        $exports = (Get-Module 'CronAiAthon-Scheduler').ExportedFunctions.Keys
        @($exports).Count | Should -BeGreaterOrEqual 15
        foreach ($name in @(
            'Initialize-CronSchedule',
            'Get-CronSchedule',
            'Save-CronSchedule',
            'Invoke-CronJob',
            'Invoke-AllCronJobs',
            'Get-CronJobHistory',
            'Get-CronJobSummary',
            'Set-CronFrequency'
        )) {
            $exports | Should -Contain $name
        }
    }
}

Describe 'Get-CronSchedule' {
    It 'Returns schedule data without error' {
        $wsPath = Join-Path $TestDrive 'ws-scheduler'
        { Get-CronSchedule -WorkspacePath $wsPath } | Should -Not -Throw
        $schedule = Get-CronSchedule -WorkspacePath $wsPath
        $schedule | Should -Not -BeNullOrEmpty
        $schedule.meta.schema | Should -Be 'CronAiAthon-Schedule/1.0'
    }
}

Describe 'Cron task duration estimates' {
    BeforeEach {
        $script:etaWorkspace = Join-Path $TestDrive ('eta-' + [guid]::NewGuid().ToString('N'))
        $script:etaLogDir = Join-Path $script:etaWorkspace 'logs'
        New-Item -ItemType Directory -Path $script:etaLogDir -Force | Out-Null
        $script:etaHistoryPath = Join-Path $script:etaLogDir 'cron-aiathon-history.json'
    }

    It 'Waits for two successful runs before showing an estimate' {
        $history = @(
            [ordered]@{ taskId = 'TASK-ETA'; success = $true; durationSeconds = 30 }
            [ordered]@{ taskId = 'TASK-ETA'; success = $false; durationSeconds = 90 }
        )
        $history | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:etaHistoryPath -Encoding UTF8

        Get-CronTaskEstimatedDuration -WorkspacePath $script:etaWorkspace -TaskId 'TASK-ETA' |
            Should -BeNullOrEmpty
    }

    It 'Returns only the timed job result and records its duration in history' {
        $schedule = Initialize-CronSchedule -WorkspacePath $script:etaWorkspace
        $schedule.tasks = @(
            [ordered]@{
                id = 'TASK-ETA'
                name = 'Unsupported test task'
                enabled = $true
                type = 'UnsupportedTestType'
                frequency = 60
                lastRun = $null
                lastResult = $null
            }
        )
        Save-CronSchedule -WorkspacePath $script:etaWorkspace -Schedule $schedule

        $loggerWasPresent = $null -ne (Get-Command Write-CronLog -ErrorAction SilentlyContinue)
        if (-not $loggerWasPresent) {
            Set-Item -Path Function:\global:Write-CronLog -Value {
                param([string]$Message, [string]$Severity, [string]$Source)
                Write-Verbose $Message
                return [ordered]@{ eventLog = $true; syslogFile = $null; syslogForward = $null }
            }
        }
        try {
            $result = Invoke-CronJob -WorkspacePath $script:etaWorkspace -TaskId 'TASK-ETA'
            $history = @(Get-CronJobHistory -WorkspacePath $script:etaWorkspace -Last 1)

            @($result).Count | Should -Be 1
            $result.taskId | Should -Be 'TASK-ETA'
            $result.durationSeconds | Should -BeGreaterOrEqual 0
            @($history).Count | Should -Be 1
            $history[0].durationSeconds | Should -Be $result.durationSeconds
        } finally {
            if (-not $loggerWasPresent) {
                Remove-Item -Path Function:\global:Write-CronLog -ErrorAction SilentlyContinue
            }
        }
    }

    It 'Averages at most the latest six successful runs for the task' {
        $history = @([ordered]@{ taskId = 'TASK-ETA'; success = $true; durationSeconds = 999 })
        foreach ($duration in @(60, 120, 180, 240, 300, 360)) {
            $history += [ordered]@{ taskId = 'TASK-ETA'; success = $true; durationSeconds = $duration }
        }
        $history += [ordered]@{ taskId = 'TASK-ETA'; success = $false; durationSeconds = 9000 }
        $history += [ordered]@{ taskId = 'TASK-OTHER'; success = $true; durationSeconds = 6000 }
        $history | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:etaHistoryPath -Encoding UTF8

        Get-CronTaskEstimatedDuration -WorkspacePath $script:etaWorkspace -TaskId 'TASK-ETA' |
            Should -Be 210
    }

    It 'Adds the rounded ETA to the task name and supports legacy timestamps' {
        $startTime = [datetime]::UtcNow.AddSeconds(-140)
        $history = @(
            [ordered]@{
                taskId = 'TASK-ETA'
                success = $true
                startTime = $startTime.ToString('o')
                endTime = $startTime.AddSeconds(100).ToString('o')
            },
            [ordered]@{
                taskId = 'TASK-ETA'
                success = $true
                startTime = $startTime.ToString('o')
                endTime = $startTime.AddSeconds(140).ToString('o')
            }
        )
        $history | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:etaHistoryPath -Encoding UTF8

        $task = [PSCustomObject]@{ id = 'TASK-ETA'; name = 'Pipeline Processing' }
        Format-CronTaskName -Task $task -WorkspacePath $script:etaWorkspace |
            Should -Be 'Pipeline Processing (~2min)'
    }
}


<# Outline:
    Stub: describe module/script purpose here.
#>

<# Problems:
    Stub: list known issues here.
#>

<# ToDo:
    Stub: list pending work here.
#>







