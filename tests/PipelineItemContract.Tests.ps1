# VersionTag: 2607.B7.V53.0
#Requires -Modules Pester

BeforeAll {
    $root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path (Join-Path $root 'modules') 'CronAiAthon-Pipeline.psm1') -Force
    $reportScript = Join-Path (Join-Path $root 'scripts') 'Get-PipelineItemContractReport.ps1'
}

Describe 'Advisory pipeline item contract' {
    BeforeEach {
        $item = @{
            id = 'Bug-123'; type = 'Bug'; title = 'Example'; status = 'OPEN'
            priority = 'HIGH'; category = 'general'
            created = '2026-01-01T00:00:00Z'; modified = '2026-01-01T00:00:00Z'
            affectedFiles = @('scripts/example.ps1')
        }
    }

    It 'accepts modern constructor records' {
        $result = Test-PipelineItemSchema (New-PipelineItem -Type Bug -Title 'Example')
        $result.valid | Should -BeTrue
    }

    It 'reads legacy aliases without modifying the original' {
        $item.todo_id = $item.id
        $item.Remove('id')
        $item.created_at = $item.created
        $item.Remove('created')
        $item.affects = $item.affectedFiles
        $item.Remove('affectedFiles')
        $before = ConvertTo-Json -InputObject $item -Depth 10 -Compress
        $result = Test-PipelineItemSchema $item
        $result.valid | Should -BeTrue
        $result.item.id | Should -Be 'Bug-123'
        $result.item.affectedFiles[0] | Should -Be 'scripts/example.ps1'
        (ConvertTo-Json -InputObject $item -Depth 10 -Compress) | Should -BeExactly $before
    }

    It 'accepts scheduler aliases and status and priority casing' {
        $item.createdAt = $item.created
        $item.Remove('created')
        $item.lastUpdated = $item.modified
        $item.Remove('modified')
        $item.status = 'Open'
        $item.priority = 'High'
        $result = Test-PipelineItemSchema $item
        $result.valid | Should -BeTrue
        $result.item.status | Should -Be 'OPEN'
    }

    It 'accepts historical TodoItem and file_refs aliases' {
        $item.type = 'TodoItem'
        $item.file_refs = $item.affectedFiles
        $item.Remove('affectedFiles')
        $item.createdAt = '2026-01-01T01:00:00+01:00'
        $result = Test-PipelineItemSchema $item
        $result.valid | Should -BeTrue
        $result.item.type | Should -Be 'ToDo'
        $result.item.affectedFiles[0] | Should -Be 'scripts/example.ps1'
    }

    It 'reports missing fields in improvement records while accepting a single file string' {
        $item.Remove('type')
        $item.Remove('category')
        $item.affectedFiles = 'scripts/example.ps1'
        $item.status = 'PENDING_APPROVAL'
        $result = Test-PipelineItemSchema $item
        @($result.issues | Where-Object code -eq 'missing').Count | Should -Be 2
        @($result.item.affectedFiles).Count | Should -Be 1
        @($result.issues | Where-Object field -eq 'affectedFiles').Count | Should -Be 0
    }

    It 'reports conflicting aliases rather than silently accepting them' {
        $item.todo_id = 'different'
        $result = Test-PipelineItemSchema $item
        @($result.issues | Where-Object { $_.code -eq 'ambiguous-alias' -and $_.field -eq 'id' }).Count | Should -Be 1
        $item.todo_id | Should -Be 'different'
    }

    It 'reports invalid types, values, timestamps, lengths and file references' {
        $item.id = '../escape'
        $item.title = 'x' * 513
        $item.status = 'NOT_A_STATE'
        $item.priority = 12
        $item.created = '2026-02-31T12:00:00Z'
        $item.affectedFiles = @('../secret', '/absolute', 'C:\escape', 'https://example.com/a')
        $result = Test-PipelineItemSchema $item
        $result.valid | Should -BeFalse
        foreach ($field in @('id', 'title', 'status', 'priority', 'created')) {
            @($result.issues | Where-Object field -eq $field).Count | Should -BeGreaterThan 0
        }
        @($result.issues | Where-Object code -eq 'invalid-reference').Count | Should -Be 4
    }

    It 'reports arrays and null as invalid objects' {
        (Test-PipelineItemSchema -Item @()).valid | Should -BeFalse
        (Test-PipelineItemSchema -Item $null).valid | Should -BeFalse
    }

    It 'reports registry and queue findings without changing source files' {
        $workspace = Join-Path $TestDrive 'contract'
        $config = Join-Path $workspace 'config'
        $queue = Join-Path (Join-Path $workspace 'todo') 'QUEUES-ToDo'
        New-Item -ItemType Directory -Path $config, $queue -Force | Out-Null
        $registryFile = Join-Path $config 'cron-aiathon-pipeline.json'
        $queueFile = Join-Path $queue 'item.json'
        @{ featureRequests = @(); bugs = @($item); items2ADD = @(); bugs2FIX = @(); todos = @() } |
            ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $registryFile -Encoding UTF8
        $item.todo_id = 'different'
        $item | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $queueFile -Encoding UTF8
        $before = (Get-FileHash -LiteralPath $registryFile, $queueFile).Hash
        $report = & $reportScript -WorkspacePath $workspace
        $report.itemsChecked | Should -Be 2
        $report.invalidItems | Should -Be 1
        @($report.findings | Where-Object code -eq 'ambiguous-alias').Count | Should -Be 1
        ((Get-FileHash -LiteralPath $registryFile, $queueFile).Hash -join ',') | Should -Be ($before -join ',')
    }

    It 'reports malformed queue JSON and missing registry lists' {
        $workspace = Join-Path $TestDrive 'malformed'
        $config = Join-Path $workspace 'config'
        $queue = Join-Path (Join-Path $workspace 'todo') 'QUEUES-ToDo'
        New-Item -ItemType Directory -Path $config, $queue -Force | Out-Null
        '{"bugs":[]}' | Set-Content -LiteralPath (Join-Path $config 'cron-aiathon-pipeline.json') -Encoding UTF8
        '{' | Set-Content -LiteralPath (Join-Path $queue 'broken.json') -Encoding UTF8
        $report = & $reportScript -WorkspacePath $workspace
        @($report.findings | Where-Object code -eq 'invalid-list').Count | Should -Be 4
        @($report.findings | Where-Object code -eq 'invalid-json').Count | Should -Be 1
    }
}
