# VersionTag: 2607.B7.V53.0
# SupportPS5.1: YES(As of: 2026-04-21)
# SupportsPS7.6: YES(As of: 2026-04-21)
# SupportPS5.1TestedDate: 2026-04-21
# SupportsPS7.6TestedDate: 2026-04-21
# FileRole: Module
#Requires -Version 5.1
<#
.SYNOPSIS
    PwShGUI Tray Host Module -- background process host, custom tray icon,
    ApplicationContext lifecycle, and keyboard rehydration.
# TODO: HelpMenu | Show-TrayHostHelp | Actions: Start|Stop|Status|Minimize|Help | Spec: config/help-menu-registry.json

.DESCRIPTION
    Provides the "PShellCore" separated background processing layer:
    - Custom smiley tray icon (yellow face on crimson oval)
    - ApplicationContext-based lifecycle (form can hide/show without dying)
    - Background runspace pool for discrete thread execution
    - Spacebar keyboard monitor for CLI-based GUI rehydration
    - Verbose lifecycle logging

    Import after PwShGUICore:
        Import-Module (Join-Path $modulesDir 'PwShGUI-TrayHost.psm1') -Force

.NOTES
    Author   : The Establishment / FocalPoint-null-00
    Version  : 2604.B2.V31.0
    Created  : 28th March 2026
#>

# ========================== MODULE STATE ==========================
$script:_AppContext       = $null   # System.Windows.Forms.ApplicationContext
$script:_KeyboardTimer    = $null   # System.Windows.Forms.Timer - polls spacebar
$script:_TrayBitmapRef    = $null   # Keep GDI bitmap alive for icon handle
$script:_BackgroundPool   = $null   # RunspacePool for PShellCore tasks
$script:_BackgroundTasks  = [System.Collections.Generic.List[hashtable]]::new()
$script:_VerboseLifecycle = $true   # verbose lifecycle logging
$script:_HostForm         = $null   # reference to the main form
$script:_RestoreAction    = $null   # scriptblock to restore from tray

# ========================== TRAY ICON ==========================
function New-SmileyTrayIcon {
    <#
    .SYNOPSIS  Create a 32x32 smiley face icon (yellow on crimson oval) for the system tray.
    .OUTPUTS   [System.Drawing.Icon]
    #>
    [OutputType([System.Drawing.Icon])]
    [CmdletBinding(SupportsShouldProcess)]
    param()
    if (-not $PSCmdlet.ShouldProcess('New-SmileyTrayIcon', 'Create')) { return }


    Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue
    $bmp = New-Object System.Drawing.Bitmap(32, 32)
    $g   = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)

    # -- Crimson oval background --
    $crimson = New-Object System.Drawing.SolidBrush(
        [System.Drawing.Color]::FromArgb(220, 20, 60))
    $g.FillEllipse($crimson, 0, 0, 31, 31)
    $crimson.Dispose()

    # -- Yellow smiley face --
    $yellow = New-Object System.Drawing.SolidBrush(
        [System.Drawing.Color]::FromArgb(255, 220, 50))
    $g.FillEllipse($yellow, 4, 4, 23, 23)
    $yellow.Dispose()

    # -- Eyes (dark) --
    $eyes = New-Object System.Drawing.SolidBrush(
        [System.Drawing.Color]::FromArgb(50, 25, 10))
    $g.FillEllipse($eyes, 10, 10, 4, 5)
    $g.FillEllipse($eyes, 18, 10, 4, 5)
    $eyes.Dispose()

    # -- Smile arc --
    $pen = New-Object System.Drawing.Pen(
        [System.Drawing.Color]::FromArgb(50, 25, 10), 2)
    $g.DrawArc($pen, 9, 12, 14, 10, 15, 150)
    $pen.Dispose()

    $g.Dispose()

    # Keep bitmap reference alive (prevents handle invalidation via GC)
    $script:_TrayBitmapRef = $bmp
    $hIcon = $bmp.GetHicon()
    return [System.Drawing.Icon]::FromHandle($hIcon)
}

# ========================== APPLICATION CONTEXT ==========================
function Initialize-TrayAppContext {
    <#
    .SYNOPSIS  Create the ApplicationContext that keeps the message loop alive
               independently of form visibility.
    .PARAMETER Form  The main WinForms form.
    .PARAMETER RestoreAction  ScriptBlock to restore the form from tray.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.Form]$Form,

        [scriptblock]$RestoreAction
    )

    $script:_HostForm     = $Form
    $script:_RestoreAction = $RestoreAction
    $script:_AppContext   = New-Object System.Windows.Forms.ApplicationContext

    if ($script:_VerboseLifecycle -and (Get-Command Write-AppLog -ErrorAction SilentlyContinue)) {
        Write-AppLog "[TrayHost] ApplicationContext initialised -- form lifecycle decoupled from message loop" "Debug"
    }
    return $script:_AppContext
}

function Start-TrayApplicationLoop {
    <#
    .SYNOPSIS  Run the WinForms message loop via ApplicationContext.
               Blocks until Stop-TrayHost is called.
    .PARAMETER StartMinimized  If true, minimize form to tray immediately.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$StartMinimized
    )
    if (-not $PSCmdlet.ShouldProcess('Start-TrayApplicationLoop', 'Execute')) { return }


    if (-not $script:_AppContext) {
        throw "Initialize-TrayAppContext must be called before Start-TrayApplicationLoop"
    }

    $logAvail = Get-Command Write-AppLog -ErrorAction SilentlyContinue

    if ($StartMinimized -and $script:_HostForm) {
        $script:_HostForm.WindowState   = [System.Windows.Forms.FormWindowState]::Minimized
        $script:_HostForm.ShowInTaskbar = $false
        if ($logAvail) { Write-AppLog "[TrayHost] Starting minimized to system tray" "Debug" }
    }

    # Show the form (non-modal)
    $script:_HostForm.Show()

    if ($logAvail) { Write-AppLog "[TrayHost] Application message loop starting" "Debug" }

    # Block on the message loop (returns after ExitThread)
    [System.Windows.Forms.Application]::Run($script:_AppContext)

    if ($logAvail) { Write-AppLog "[TrayHost] Application message loop ended" "Debug" }
}

function Stop-TrayHost {
    <#
    .SYNOPSIS  Signal the ApplicationContext to exit, ending the message loop.
    .PARAMETER Force  Suppress -WhatIf/-Confirm prompts and force shutdown even
                      when no tray context is currently active (no-op safe).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$Force
    )
    if (-not $Force -and -not $PSCmdlet.ShouldProcess('Stop-TrayHost', 'Halt')) { return }


    $logAvail = Get-Command Write-AppLog -ErrorAction SilentlyContinue

    # Stop keyboard monitor
    if ($script:_KeyboardTimer) {
        $script:_KeyboardTimer.Stop()
        $script:_KeyboardTimer.Dispose()
        $script:_KeyboardTimer = $null
        if ($logAvail) { Write-AppLog "[TrayHost] Keyboard monitor stopped" "Debug" }
    }

    # Stop background pool
    Stop-BackgroundPool

    # Exit application loop
    if ($script:_AppContext) {
        try { [System.Windows.Forms.Application]::ExitThread() } catch { <# Intentional: non-fatal #> Write-Verbose -Message ($_.Exception.Message) -Verbose:$false }
        $script:_AppContext = $null
        if ($logAvail) { Write-AppLog "[TrayHost] ExitThread called -- message loop will end" "Debug" }
    }

    # Dispose form if not already
    if ($script:_HostForm -and -not $script:_HostForm.IsDisposed) {
        $script:_HostForm.Dispose()
        if ($logAvail) { Write-AppLog "[TrayHost] Form disposed" "Debug" }
    }

    # Dispose tray bitmap
    if ($script:_TrayBitmapRef) {
        try { $script:_TrayBitmapRef.Dispose() } catch { <# Intentional: non-fatal #> Write-Verbose -Message ($_.Exception.Message) -Verbose:$false }
        $script:_TrayBitmapRef = $null
    }
}

# ========================== KEYBOARD MONITOR ==========================
function Start-KeyboardMonitor {
    <#
    .SYNOPSIS  Start a WinForms Timer that polls console for spacebar press.
               When detected, restores the form from tray.
    .PARAMETER IntervalMs  Poll interval in milliseconds (default 300).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [int]$IntervalMs = 300
    )
    if (-not $PSCmdlet.ShouldProcess('Start-KeyboardMonitor', 'Execute')) { return }

    if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
        return
    }

    if ($script:_KeyboardTimer) { return }  # already running

    # Ensure WinForms assembly is loaded before resolving the Timer type.
    # (Module top-level only requests System.Drawing; standalone callers may
    # invoke Start-KeyboardMonitor without loading Forms first.)
    if (-not ([System.Management.Automation.PSTypeName]'System.Windows.Forms.Timer').Type) {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    }

    $script:_KeyboardTimer = New-Object System.Windows.Forms.Timer
    $script:_KeyboardTimer.Interval = $IntervalMs
    $script:_KeyboardTimer.Add_Tick({
        try {
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                if ($key.Key -eq 'Spacebar' -and $script:_HostForm -and
                    -not $script:_HostForm.IsDisposed -and
                    -not $script:_HostForm.Visible) {
                    if ($script:_RestoreAction) {
                        & $script:_RestoreAction
                    } else {
                        $script:_HostForm.Show()
                        $script:_HostForm.ShowInTaskbar = $true
                        $script:_HostForm.WindowState = [System.Windows.Forms.FormWindowState]::Normal
                        $script:_HostForm.Activate()
                    }
                    if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
                        Write-AppLog "[TrayHost] GUI rehydrated via SPACEBAR in calling shell" "Audit"
                    }
                    Write-Information '' -InformationAction Continue
                    Write-Information '***GUI-is-RESTORED-via-SPACEBAR***' -InformationAction Continue
                    Write-Information '' -InformationAction Continue
                }
            }
        } catch {
            <# Intentional: non-fatal #>
            # Console not available (e.g. ISE) -- silently skip
            Write-Verbose -Message ($_.Exception.Message) -Verbose:$false
        }
    })
    $script:_KeyboardTimer.Start()

    if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
        Write-AppLog "[TrayHost] Keyboard monitor started (poll=${IntervalMs}ms) -- press SPACEBAR in shell to restore GUI" "Debug"
    }
}

function Stop-KeyboardMonitor {
    <#
    .SYNOPSIS  Stop the spacebar keyboard monitor.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()
    if (-not $PSCmdlet.ShouldProcess('Stop-KeyboardMonitor', 'Halt')) { return }

    if ($script:_KeyboardTimer) {
        $script:_KeyboardTimer.Stop()
        $script:_KeyboardTimer.Dispose()
        $script:_KeyboardTimer = $null
    }
}

# ========================== BACKGROUND POOL (PShellCore) ==========================
function Initialize-BackgroundPool {
    <#
    .SYNOPSIS  Create the PShellCore runspace pool for background task execution.
    .PARAMETER MinThreads  Minimum runspace threads (default 1).
    .PARAMETER MaxThreads  Maximum runspace threads (default 4).
    #>
    [CmdletBinding()]
    param(
        [int]$MinThreads = 1,
        [int]$MaxThreads = 4
    )

    if ($script:_BackgroundPool) { return }

    $script:_BackgroundPool = [runspacefactory]::CreateRunspacePool($MinThreads, $MaxThreads)
    $script:_BackgroundPool.Open()

    if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
        Write-AppLog "[PShellCore] Background runspace pool initialised (threads: $MinThreads-$MaxThreads)" "Debug"
    }
}

function Invoke-BackgroundTask {
    <#
    .SYNOPSIS  Submit a scriptblock for execution in the PShellCore background pool.
    .PARAMETER ScriptBlock  The code to execute.
    .PARAMETER Parameters   Optional hashtable of parameters.
    .PARAMETER TaskName     Friendly name for logging.
    .OUTPUTS   [string] Task ID for tracking.
    #>
    [OutputType([System.String])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [hashtable]$Parameters,

        [string]$TaskName = 'BackgroundTask'
    )

    if (-not $script:_BackgroundPool) {
        Initialize-BackgroundPool
    }

    $ps = [powershell]::Create()
    $ps.RunspacePool = $script:_BackgroundPool
    [void]$ps.AddScript($ScriptBlock)
    if ($Parameters) {
        foreach ($kv in $Parameters.GetEnumerator()) {
            [void]$ps.AddParameter($kv.Key, $kv.Value)
        }
    }

    $handle = $ps.BeginInvoke()
    $taskId = "BG-$(Get-Date -Format 'HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0,6))"

    $script:_BackgroundTasks.Add(@{
        Id         = $taskId
        Name       = $TaskName
        PowerShell = $ps
        Handle     = $handle
        StartedAt  = (Get-Date)
    })

    if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
        Write-AppLog "[PShellCore] Background task submitted: $TaskName ($taskId)" "Debug"
    }

    return $taskId
}

function Get-CompletedBackgroundTasks {
    <#
    .SYNOPSIS  Collect results from completed background tasks.
    .OUTPUTS   Array of hashtables with Id, Name, Result, Errors, Duration.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification='Returns a collection or aggregate; plural noun is semantically clearer than singular for these collection/list/settings/metrics APIs. Renaming would require alias bridges across many call sites.')]
    [OutputType([System.Object[]])]
    [CmdletBinding()]
    param()

    $completed = @()
    $remaining = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($task in $script:_BackgroundTasks) {
        if ($task.Handle.IsCompleted) {
            $result  = $null
            $errors  = @()
            try {
                $result = $task.PowerShell.EndInvoke($task.Handle)
                if ($task.PowerShell.Streams.Error.Count -gt 0) {
                    $errors = @($task.PowerShell.Streams.Error | ForEach-Object { $_.ToString() })
                }
            } catch {
                $errors = @($_.ToString())
            }
            $task.PowerShell.Dispose()
            $duration = ((Get-Date) - $task.StartedAt).TotalSeconds
            $completed += @{
                Id       = $task.Id
                Name     = $task.Name
                Result   = $result
                Errors   = $errors
                Duration = [math]::Round($duration, 2)
            }
        } else {
            $remaining.Add($task)
        }
    }

    $script:_BackgroundTasks = $remaining
    return ,$completed
}

function Stop-BackgroundPool {
    <#
    .SYNOPSIS  Dispose all active background tasks and close the runspace pool.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()
    if (-not $PSCmdlet.ShouldProcess('Stop-BackgroundPool', 'Halt')) { return }


    foreach ($task in $script:_BackgroundTasks) {
        try {
            if (-not $task.Handle.IsCompleted) {
                $task.PowerShell.Stop()
            }
            $task.PowerShell.Dispose()
        } catch { <# Intentional: non-fatal #> Write-Verbose -Message ($_.Exception.Message) -Verbose:$false }
    }
    $script:_BackgroundTasks.Clear()

    if ($script:_BackgroundPool) {
        try { $script:_BackgroundPool.Close() } catch { <# Intentional: non-fatal #> Write-Verbose -Message ($_.Exception.Message) -Verbose:$false }
        try { $script:_BackgroundPool.Dispose() } catch { <# Intentional: non-fatal #> Write-Verbose -Message ($_.Exception.Message) -Verbose:$false }
        $script:_BackgroundPool = $null
        if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
            Write-AppLog "[PShellCore] Background runspace pool closed" "Debug"
        }
    }
}

# ========================== VERBOSE LOGGING ==========================
function Set-VerboseLifecycle {
    <#
    .SYNOPSIS  Enable or disable verbose lifecycle logging.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([bool]$Enabled = $true)
    if (-not $PSCmdlet.ShouldProcess('Set-VerboseLifecycle', 'Modify')) { return }

    $script:_VerboseLifecycle = $Enabled
}

function Get-TrayHostStatus {
    <#
    .SYNOPSIS  Return current TrayHost state for diagnostics.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param()
    return [pscustomobject]@{
        Running            = ($null -ne $script:_AppContext)
        AppContextActive   = ($null -ne $script:_AppContext)
        KeyboardMonitor    = ($null -ne $script:_KeyboardTimer)
        BackgroundPool     = ($null -ne $script:_BackgroundPool)
        ActiveTasks        = $script:_BackgroundTasks.Count
        FormVisible        = if ($script:_HostForm) { $script:_HostForm.Visible } else { $false }
        FormDisposed       = if ($script:_HostForm) { $script:_HostForm.IsDisposed } else { $true }
        VerboseLifecycle   = $script:_VerboseLifecycle
    }
}

function Restore-TrayHostForm {
    <#
    .SYNOPSIS  Restore the TrayHost-managed form from the system tray.
    .OUTPUTS   [bool] True when restore succeeded.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()
    if (-not $PSCmdlet.ShouldProcess('Restore-TrayHostForm', 'Restore')) { return $false }

    if ($null -eq $script:_HostForm -or $script:_HostForm.IsDisposed) {
        if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
            Write-AppLog '[TrayHost] Restore-TrayHostForm failed: host form is null or disposed' 'Warning'
        }
        return $false
    }

    try {
        $script:_HostForm.Show()
        $script:_HostForm.ShowInTaskbar = $true
        $script:_HostForm.WindowState = [System.Windows.Forms.FormWindowState]::Normal
        $script:_HostForm.Activate()
        if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
            Write-AppLog '[TrayHost] Restore-TrayHostForm succeeded' 'Debug'
        }
        return $true
    } catch {
        if (Get-Command Write-AppLog -ErrorAction SilentlyContinue) {
            Write-AppLog "[TrayHost] Restore-TrayHostForm exception: $($_.Exception.Message)" 'Warning'
        }
        return $false
    }
}

# ========================== EXPORTS ==========================

<# Outline:
    Stub: describe module/script purpose here.
#>

<# Problems:
    Stub: list known issues here.
#>
function Get-TrayServiceConfig {
    <#
    .SYNOPSIS
    Load the tray service configuration from config/tray-service-config.json.
    #>
    [CmdletBinding()]
    param(
        [string]$WorkspacePath = (Split-Path $PSScriptRoot -Parent),
        [switch]$AsHashtable
    )

    $configPath = Join-Path (Join-Path $WorkspacePath 'config') 'tray-service-config.json'
    if (-not (Test-Path -LiteralPath $configPath)) {
        return $null
    }

    try {
        $content = Get-Content -LiteralPath $configPath -Raw -ErrorAction Stop
        $config = ConvertFrom-Json -InputObject $content -ErrorAction Stop
        return $config
    } catch {
        Write-Verbose "Failed to load tray config: $_"
        return $null
    }
}

function Get-VerbFolderShortcuts {
    <#
    .SYNOPSIS
    Scan for verb-based script folders (RUN, INVOKE, LAUNCH, START) and return matching files.
    
    .PARAMETER FolderType
    One of: RUN, INVOKE, LAUNCH, START
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('RUN', 'INVOKE', 'LAUNCH', 'START')] [string]$FolderType,
        [string]$ScriptsRoot = (Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts')
    )

    $pattern = "$FolderType*.ps1"
    $items = [System.Collections.ArrayList]@()

    if (-not (Test-Path -LiteralPath $ScriptsRoot)) {
        return @($items)
    }

    try {
        $files = @(Get-ChildItem -LiteralPath $ScriptsRoot -Filter $pattern -File -ErrorAction SilentlyContinue)
        foreach ($file in $files) {
            [void]$items.Add([PSCustomObject]@{
                Name = $file.BaseName
                Path = $file.FullName
                Relative = $file.Name
                Modified = $file.LastWriteTime
            })
        }
    } catch {
        Write-Verbose "Error scanning verb folder $FolderType : $_"
    }

    return @($items | Sort-Object -Property Name)
}

function Get-DocumentShortcuts {
    <#
    .SYNOPSIS
    Scan for document files (XHTML, Markdown) in configured search roots.
    
    .PARAMETER DocumentType
    One of: XHTML, Markdown
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('XHTML', 'Markdown')] [string]$DocumentType,
        [string[]]$SearchRoots,
        [string]$WorkspacePath = (Split-Path $PSScriptRoot -Parent)
    )

    if ($null -eq $SearchRoots -or @($SearchRoots).Count -eq 0) {
        $SearchRoots = switch ($DocumentType) {
            'XHTML' { @(
                (Join-Path (Join-Path $WorkspacePath 'scripts') 'XHTML-Checker'),
                (Join-Path $WorkspacePath '~README.md')
            )}
            'Markdown' { @((Join-Path $WorkspacePath '~README.md')) }
        }
    }

    $pattern = switch ($DocumentType) {
        'XHTML' { '*.xhtml', '*.html', '*.htm', '*.mha' }
        'Markdown' { '*.md' }
    }

    $items = [System.Collections.ArrayList]@()

    foreach ($root in $SearchRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }

        try {
            foreach ($pat in $pattern) {
                $files = @(Get-ChildItem -LiteralPath $root -Filter $pat -File -Recurse -ErrorAction SilentlyContinue)
                foreach ($file in $files) {
                    [void]$items.Add([PSCustomObject]@{
                        Name = $file.Name
                        Path = $file.FullName
                        Relative = (Resolve-Path -LiteralPath $file.FullName -Relative)
                        Modified = $file.LastWriteTime
                    })
                }
            }
        } catch {
            Write-Verbose "Error scanning document root $root : $_"
        }
    }

    return @($items | Sort-Object -Property Name -Unique)
}

function Get-SystemToolsConfig {
    <#
    .SYNOPSIS
    Extract system tools configuration from tray config and return as array.
    #>
    [CmdletBinding()]
    param(
        [string]$WorkspacePath = (Split-Path $PSScriptRoot -Parent)
    )

    $config = Get-TrayServiceConfig -WorkspacePath $WorkspacePath
    if ($null -eq $config -or -not $config.systemToolsFlyout.enabled) {
        return @()
    }

    return @($config.systemToolsFlyout.items | Sort-Object -Property order)
}

<# ToDo:
    Stub: list pending work here.
#>
Export-ModuleMember -Function @(
    'New-SmileyTrayIcon'
    'Initialize-TrayAppContext'
    'Start-TrayApplicationLoop'
    'Stop-TrayHost'
    'Start-KeyboardMonitor'
    'Stop-KeyboardMonitor'
    'Initialize-BackgroundPool'
    'Invoke-BackgroundTask'
    'Get-CompletedBackgroundTasks'
    'Stop-BackgroundPool'
    'Get-TrayServiceConfig'
    'Get-VerbFolderShortcuts'
    'Get-DocumentShortcuts'
    'Get-SystemToolsConfig'
    'Set-VerboseLifecycle'
    'Get-TrayHostStatus'
    'Restore-TrayHostForm'
)










