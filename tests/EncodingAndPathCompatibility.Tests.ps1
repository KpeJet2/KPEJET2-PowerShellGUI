# VersionTag: 2607.B7.V53.0
# SupportPS5.1: yes
# SupportsPS7.6: yes
#Requires -Modules Pester

BeforeAll {
    $script:RepoRoot = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:RepoRoot 'modules/PwShGUI-LegacyEncoding.psm1') -Force
    $script:Fixer = Join-Path $script:RepoRoot 'scripts/Fix-P006-EncodingViolations.ps1'
    $script:HostExe = (Get-Process -Id $PID).Path
    $script:Utf8 = New-Object System.Text.UTF8Encoding($false, $true)
}

Describe 'Lossless encoding repairs' {
    It 'adds only a BOM to a real Unicode source without changing its bytes' {
        $source = Join-Path $script:RepoRoot 'modules/PwShGUI-TrayServiceRoutes.psm1'
        $body = [System.IO.File]::ReadAllText($source, $script:Utf8)
        $original = $script:Utf8.GetBytes($body)
        $body | Should -Match '[^\x00-\x7F]'
        $folder = Join-Path $TestDrive 'sources'
        New-Item -ItemType Directory -Path $folder | Out-Null
        $copy = Join-Path $folder 'source.psm1'
        [System.IO.File]::WriteAllBytes($copy, $original)
        & $script:HostExe -NoProfile -File $script:Fixer -WorkspacePath $TestDrive -Directories sources
        $LASTEXITCODE | Should -Be 0
        $after = [System.IO.File]::ReadAllBytes($copy)
        [Convert]::ToBase64String($after) | Should -Be ([Convert]::ToBase64String([byte[]](0xEF,0xBB,0xBF) + $original))
    }

    It 'refuses invalid UTF-8 without changing bytes' {
        $folder = Join-Path $TestDrive 'invalid'
        New-Item -ItemType Directory -Path $folder | Out-Null
        $copy = Join-Path $folder 'source.ps1'
        $original = [byte[]](0x61,0xFF,0x62)
        [System.IO.File]::WriteAllBytes($copy, $original)
        & $script:HostExe -NoProfile -File $script:Fixer -WorkspacePath $TestDrive -Directories invalid
        $LASTEXITCODE | Should -Be 1
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($copy)) | Should -Be ([Convert]::ToBase64String($original))
        { Convert-LegacyEncoding -Path $copy -ErrorAction Stop } | Should -Throw
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($copy)) | Should -Be ([Convert]::ToBase64String($original))
    }

    It 'repairs a BOM-prefixed double-encoded source without corrupting its first character' {
        $original = "# VersionTag: test`r`n# $([char]0x2451)`r`n"
        $windows1252 = [System.Text.Encoding]::GetEncoding(1252)
        $mojibake = $windows1252.GetString($script:Utf8.GetBytes($original))
        $copy = Join-Path $TestDrive 'double.ps1'
        [System.IO.File]::WriteAllText($copy, $mojibake, (New-Object System.Text.UTF8Encoding($true)))
        Convert-LegacyEncoding -Path $copy | Out-Null
        [System.IO.File]::ReadAllText($copy, $script:Utf8) | Should -BeExactly $original
    }

    It 'refuses a mixed double-encoded and unrepresentable source without modifying it' {
        $copy = Join-Path $TestDrive 'mixed.ps1'
        $mojibake = [System.Text.Encoding]::GetEncoding(1252).GetString($script:Utf8.GetBytes([string][char]0x2451))
        [System.IO.File]::WriteAllText($copy, ($mojibake + [char]0x4E2D), (New-Object System.Text.UTF8Encoding($true)))
        $before = [System.IO.File]::ReadAllBytes($copy)
        { Convert-LegacyEncoding -Path $copy -ErrorAction Stop } | Should -Throw
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($copy)) | Should -Be ([Convert]::ToBase64String($before))
    }
}

Describe 'Windows PowerShell compatible paths' {
    It 'uses at most two positional arguments for the audited Join-Path calls' {
        foreach ($file in @('scripts/Invoke-WorkspaceIntegrityCheck.ps1', 'modules/PwShGUI-TrayHost.psm1', 'modules/PwShGUI-TrayServiceRoutes.psm1')) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:RepoRoot $file), [ref]$tokens, [ref]$errors)
            @($errors).Count | Should -Be 0
            $commands = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Join-Path' }, $true)
            foreach ($command in $commands) {
                if (-not @($command.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] }).Count) {
                    $command.CommandElements.Count | Should -BeLessOrEqual 3
                }
            }
        }
    }
}
