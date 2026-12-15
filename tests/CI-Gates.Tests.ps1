# VersionTag: 2607.B7.V53.0
BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    $script:Engine = (Get-Process -Id $PID).Path
    $script:Fixture = Join-Path ([System.IO.Path]::GetTempPath()) ("ci-gates-{0}" -f [guid]::NewGuid().ToString('N'))
    $script:Tests = Join-Path $script:Fixture 'tests'
    $null = New-Item -ItemType Directory -Path $script:Tests -Force
    Copy-Item -LiteralPath (Join-Path $script:Repo 'tests/Run-AllTests.ps1') -Destination $script:Tests
}

AfterAll {
    Remove-Item -LiteralPath $script:Fixture -Recurse -Force
}

Describe 'Pester CI result gate' {
    It 'rejects missing tests, zero tests and container errors, and accepts a passing test' {
        $runner = Join-Path $script:Tests 'Run-AllTests.ps1'
        $fixtureTest = Join-Path $script:Tests 'Fixture.Tests.ps1'
        & $script:Engine -NoProfile -File $runner *> $null
        $LASTEXITCODE | Should -Not -Be 0
        "Describe 'empty' { }" | Set-Content -LiteralPath $fixtureTest -Encoding UTF8
        & $script:Engine -NoProfile -File $runner *> $null
        $LASTEXITCODE | Should -Not -Be 0
        @("BeforeAll { throw 'fixture container failure' }", "Describe 'broken' { It 'test' { 1 | Should -Be 1 } }") | Set-Content -LiteralPath $fixtureTest -Encoding UTF8
        & $script:Engine -NoProfile -File $runner *> $null
        $LASTEXITCODE | Should -Not -Be 0
        "Describe 'passing' { It 'test' { 1 | Should -Be 1 } }" | Set-Content -LiteralPath $fixtureTest -Encoding UTF8
        & $script:Engine -NoProfile -File $runner *> $null
        $LASTEXITCODE | Should -Be 0
    }

    Describe 'Read-only and final error-handling scans' {
        It 'reports original line numbers without edits and scans again after the last fix' {
            $root = Join-Path $script:Fixture 'compliance'
            $tests = Join-Path $root 'tests'
            $scripts = Join-Path $root 'scripts'
            $null = New-Item -ItemType Directory -Path $tests, $scripts -Force
            Copy-Item -LiteralPath (Join-Path $script:Repo 'tests/Test-ErrorHandlingCompliance.ps1') -Destination $tests
            $remediation = @(
                'param($Path, $FileFilter, $Pattern)'
                "if (`$Pattern -eq 'WriteWarning') { Set-Content -LiteralPath (Join-Path `$Path 'sample.ps1') -Value '# fixed' -Encoding UTF8 }"
            )
            $remediation | Set-Content -LiteralPath (Join-Path $scripts 'Invoke-ErrorHandlingRemediation.ps1') -Encoding UTF8
            $sample = Join-Path $root 'sample.ps1'
            @('# fixture', "Write-Warning 'fixture'") | Set-Content -LiteralPath $sample -Encoding UTF8
            $loop = Join-Path $script:Repo 'scripts/Invoke-ErrorHandlingContinuousLoop.ps1'
            $before = Get-FileHash -LiteralPath $sample
            $readOnly = & $loop -WorkspacePath $root -NoFix
            (Get-FileHash -LiteralPath $sample).Hash | Should -Be $before.Hash
            $readOnly.history[0]['targetViolations'] | Should -BeGreaterThan 0
            $report = Get-Content -LiteralPath $readOnly.history[0]['complianceReport'] -Raw -Encoding UTF8 | ConvertFrom-Json
            @($report.violations | Where-Object { $_.File -eq $sample -and $_.Line -eq 2 -and $_.Pattern -eq 'SEC11-WriteWarning' }).Count | Should -Be 1
            $fixed = & $loop -WorkspacePath $root -MaxIterations 1
            @($fixed.history).Count | Should -Be 2
            $fixed.history[0]['complianceReport'] | Should -Not -Be $fixed.history[-1]['complianceReport']
            $originalReport = Get-Content -LiteralPath $fixed.history[0]['complianceReport'] -Raw -Encoding UTF8 | ConvertFrom-Json
            @($originalReport.violations | Where-Object { $_.File -eq $sample -and $_.Line -eq 2 }).Count | Should -Be 1
            $finalReport = Get-Content -LiteralPath $fixed.history[-1]['complianceReport'] -Raw -Encoding UTF8 | ConvertFrom-Json
            @($finalReport.violations | Where-Object { $_.File -eq $sample }).Count | Should -Be 0
        }
    }

    Describe 'Interop stage reporting' {
        It 'stages DeanB input and reports relaxed, failed, and blocked stages' {
            $root = Join-Path $script:Fixture 'interop'
            $scripts = Join-Path $root 'scripts'
            $null = New-Item -ItemType Directory -Path $scripts, (Join-Path $root 'modules') -Force
            $inventory = "param(`$WorkspacePath, [switch]`$NoFix); [pscustomobject]@{ gate='inventory'; issueCount=0; bugsCreated=0; created=@() }"
            $inventory | Set-Content -LiteralPath (Join-Path $scripts 'Invoke-PipelineIssueInventory.ps1') -Encoding UTF8
            $bouncer = "param(`$WorkspacePath, `$TargetPath, `$Phase, [switch]`$AllowDetour); [pscustomobject]@{ gate='bouncer'; detourAllowed=`$true; validationMode='RELAXED_WITH_NOTICE'; reason='fixture' }"
            $gate = Join-Path $scripts 'Invoke-TheGateBouncer.ps1'
            $bouncer | Set-Content -LiteralPath $gate -Encoding UTF8
            $dean = Join-Path $scripts 'Invoke-DeanBPipelineGate.ps1'
            "param(`$WorkspacePath, `$FindingsPath, `$Iteration, `$BatchSize, [switch]`$NoFix); if (-not (Test-Path -LiteralPath `$FindingsPath)) { throw 'missing input' }; [pscustomobject]@{ createdFixItems=0 }" | Set-Content -LiteralPath $dean -Encoding UTF8
            $iteration = Join-Path $script:Repo 'scripts/Invoke-InteropDriftIteration.ps1'
            $result = & $iteration -WorkspacePath $root -Iteration 1 -NoFix -NoPipelineDry -NoSinScan
            @($result.failedStages).Count | Should -Be 0
            Test-Path -LiteralPath (Join-Path $root 'temp/deanb-findings-iter1.json') | Should -BeTrue
            $report = Get-Content -LiteralPath $result.reportPath -Raw -Encoding UTF8 | ConvertFrom-Json
            @($report.stages | Where-Object { $_.status -eq 'RELAXED_DETOUR' }).Count | Should -Be 2
            "param(`$WorkspacePath, `$FindingsPath, `$Iteration, `$BatchSize, [switch]`$NoFix); throw 'fixture DeanB failure'" | Set-Content -LiteralPath $dean -Encoding UTF8
            $result = & $iteration -WorkspacePath $root -Iteration 2 -NoFix -NoPipelineDry -NoSinScan
            $result.failedStages | Should -Contain 'Digital Effluence and nauance blender'
            "param(`$WorkspacePath, `$TargetPath, `$Phase, [switch]`$AllowDetour); [pscustomobject]@{ gate='bouncer'; detourAllowed=`$false; reason='fixture denied' }" | Set-Content -LiteralPath $gate -Encoding UTF8
            $result = & $iteration -WorkspacePath $root -Iteration 3 -NoFix -NoPipelineDry -NoSinScan
            $result.failedStages | Should -Contain 'TheGateBouncer-pre'
            $result.failedStages | Should -Contain 'TheGateBouncer-post'
        }
    }
}
