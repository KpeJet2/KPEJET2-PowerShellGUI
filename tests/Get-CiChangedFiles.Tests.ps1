# VersionTag: 2605.B5.V46.1
Describe 'Get-CiChangedFiles' {
    BeforeAll {
        $script:Tool = Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/Get-CiChangedFiles.ps1'
        $script:Repo = Join-Path ([System.IO.Path]::GetTempPath()) ("ccf-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:Repo | Out-Null
        function script:G { & git -C $script:Repo @args 2>&1 | Out-Null }
        G init -q -b main
        G config user.email t@t.t; G config user.name t
        Set-Content (Join-Path $script:Repo 'base.txt') 'b'
        G add -A; G commit -q -m base
        $script:Base = (& git -C $script:Repo rev-parse HEAD).Trim()
        Set-Content (Join-Path $script:Repo 'first.txt') '1'
        G add -A; G commit -q -m c1
        Set-Content (Join-Path $script:Repo 'second.txt') '2'
        G add -A; G commit -q -m c2
    }
    AfterAll { Remove-Item -Recurse -Force $script:Repo -ErrorAction SilentlyContinue }

    It 'returns the full push range including the first commit' {
        $r = @(& $script:Tool -EventName push -Before $script:Base -After HEAD -RepoRoot $script:Repo)
        $r | Should -Contain 'first.txt'
        $r | Should -Contain 'second.txt'
    }
    It 'handles a new branch (all-zero before)' {
        $r = @(& $script:Tool -EventName push -Before ('0' * 40) -After HEAD -RepoRoot $script:Repo)
        $r | Should -Contain 'base.txt'
        $r | Should -Contain 'first.txt'
    }
    It 'throws when the base revision is missing' {
        { & $script:Tool -EventName push -Before ('a' * 40) -After HEAD -RepoRoot $script:Repo } | Should -Throw
    }
}
