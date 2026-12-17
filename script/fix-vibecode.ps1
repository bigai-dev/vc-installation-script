# =============================================================================
#  VIBE CODING ACADEMY - OFFICIAL SETUP
#  (c) 2026 Vibe Coding Academy. All Rights Reserved.
#  For authorised Vibe Coding Academy participants only.
#  Unauthorised redistribution, resale, rebranding, reproduction,
#  or use in third-party training is prohibited.
#  Origin ID: VCA-2026-09-A7F3C8
# =============================================================================
<#
.SYNOPSIS
    Vibe Code Workshop - install and verify every tool the workshop needs.

.DESCRIPTION
    Diagnoses, installs, and repairs every CLI the workshop uses on Windows:
    Python 3.14, Node.js LTS, Git, GitHub CLI (gh), Supabase CLI, Vercel CLI,
    and Claude Code.

    For each tool the script:
      - Looks for an existing install (filters out the Microsoft Store stub)
      - Installs via winget (or Chocolatey if winget is unavailable) if missing;
        Supabase CLI is Supabase's own download (npm as the backup), Vercel CLI
        comes from npm, Claude Code from winget/Chocolatey
      - Adds the right folder to User PATH if needed (no setx - uses .NET API)
      - Verifies the tool runs in the same PowerShell window

    It also:
      - Backs up User and Machine PATH before changes (rollback safety)
      - Cleans broken/duplicate User PATH entries
      - Reminds you to set git user.name / user.email if unset (no prompt)
      - Upgrades Node.js if it's too old for the workshop tools
      - Writes a full session log to %TEMP%
      - Signs the student in to GitHub, Supabase and Vercel (browser sign-ins)
      - Checks every tool again the way Claude runs it (a fresh window, Git Bash)
      - Prints a final OK/Failed table per tool and saves a short result list
        (vca-setup-result.txt) next to this script

    Which Windows account it runs as matters. Everything personal (PATH, the
    PowerShell script setting, npm tools, Supabase, the sign-ins) must land in
    the STUDENT's own account, so this script is started normally - NOT with
    "Run as administrator". It opens one extra Administrator window by itself
    (one Yes pop-up) only for the tools that install for the whole PC: Python,
    Node.js, Git and GitHub CLI. On PCs where that pop-up asks for another
    account's password or a PIN, the Administrator window is a different
    account - which is why nothing personal is done there.

    Keep this file plain ASCII: Windows PowerShell 5.1 reads scripts without a
    byte-order mark in the system code page, so emoji or accented letters can
    be garbled (or even break the script) on e.g. Chinese-language Windows.

.USAGE
    Easiest: double-click run-fixer.bat (do NOT pick "Run as administrator").

    From a normal PowerShell window:
      powershell -ExecutionPolicy Bypass -File .\fix-vibecode.ps1                # full install + repair
      powershell -ExecutionPolicy Bypass -File .\fix-vibecode.ps1 -DiagnoseOnly  # read-only - show what would change

.PARAMETER DiagnoseOnly
    Don't change anything, just show what's wrong.

.PARAMETER SkipClaudeCode
    Don't install Claude Code (only fix the rest).

.PARAMETER NoSignIn
    Don't start the GitHub / Supabase / Vercel sign-ins (still reports whether
    each one is signed in).

.PARAMETER ResultDir
    Folder for vca-setup-result.txt and vca-setup-details.txt. Default: the
    folder this script is in.

.PARAMETER AnyAccount
    Skip the "this window is another Windows account" safety stop.

.PARAMETER MachineToolsOnly
    Used by the script itself for its Administrator window: install only the
    whole-PC tools listed in -MachineTools, then exit. -DesktopUserSid tells
    that window which account the student is signed in as.
#>

[CmdletBinding()]
param(
    [switch]$DiagnoseOnly,
    [switch]$SkipClaudeCode,
    [switch]$NoSignIn,
    [string]$ResultDir,
    [switch]$AnyAccount,
    [switch]$MachineToolsOnly,
    [string]$MachineTools,
    [string]$DesktopUserSid
)

$ErrorActionPreference = "Continue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$script:StartTime = Get-Date

# A fingerprint of this file, taken before anything else. The window that is
# later given Windows permission checks its own copy against it, so a file that
# was changed after this point is never run with permission.
$script:SelfHash = $null
try { $script:SelfHash = (Get-FileHash -LiteralPath $PSCommandPath -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
# Windows PowerShell by its full path: anything started WITH permission is
# named exactly, never looked up by name (a look-alike could sit earlier on PATH).
$script:WindowsPowerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

# Force the console into UTF-8 so winget/npm output (which is UTF-8) renders
# correctly on systems with a non-Latin OEM code page (e.g. CP936 Chinese).
# Without this, output appears as garbled characters (mojibake).
try {
    $null = & chcp.com 65001
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
    [Console]::InputEncoding  = [System.Text.UTF8Encoding]::new()
    $OutputEncoding           = [System.Text.UTF8Encoding]::new()
} catch {
    Write-Host "Could not switch console to UTF-8: $($_.Exception.Message)" -ForegroundColor Yellow
}

# Where the result files go: next to this script unless -ResultDir says otherwise.
# (No trailing backslash: it would swallow the closing quote when this path is
# handed to the Administrator window.)
if (-not $ResultDir) { $ResultDir = $PSScriptRoot }
if (-not $ResultDir) { $ResultDir = $env:USERPROFILE }
$ResultDir = $ResultDir.TrimEnd('\')

# --- Session log (only in fix mode; transcript adds noise to diagnose output) ---
# The Administrator window may be another Windows account, whose temp folder
# the student can't open - so its log goes next to the result files instead.
$script:LogPath = $null
if (-not $DiagnoseOnly) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:LogPath = Join-Path $env:TEMP "fix-vibecode-$stamp.log"
    if ($MachineToolsOnly) {
        # This window has Windows permission, and $ResultDir is a folder the
        # student's account can change. So the log gets a name nobody can guess
        # in advance, must not exist yet, and is never written through a link -
        # that way it cannot be pointed at some other file on the PC. If any of
        # that fails, this window simply keeps no log.
        $script:LogPath = $null
        try {
            $dirItem   = Get-Item -LiteralPath $ResultDir -Force -ErrorAction Stop
            $isLink    = [bool]($dirItem.Attributes -band [IO.FileAttributes]::ReparsePoint)
            $candidate = Join-Path $ResultDir ("vca-setup-admin-$stamp-" + [Guid]::NewGuid().ToString('N').Substring(0, 12) + '.log')
            if ($dirItem.PSIsContainer -and -not $isLink -and -not (Test-Path -LiteralPath $candidate)) { $script:LogPath = $candidate }
        } catch { }
    }
    if ($script:LogPath) {
        try {
            Start-Transcript -Path $script:LogPath -Force | Out-Null
        } catch {
            Write-Host "Could not start transcript: $($_.Exception.Message)" -ForegroundColor Yellow
            $script:LogPath = $null
        }
    }
}

# ---------- Results tracking (final report renders from here) ----------
$script:results = [ordered]@{}

function Set-Result {
    param(
        [Parameter(Mandatory)][string]$Tool,
        [Parameter(Mandatory)][ValidateSet('Installed','AlreadyInstalled','PathFixed','Failed','Skipped')][string]$Status,
        [string]$Version,
        [string]$Path,
        [string]$Notes
    )
    $script:results[$Tool] = [PSCustomObject]@{
        Tool    = $Tool
        Status  = $Status
        Version = $Version
        Path    = $Path
        Notes   = $Notes
    }
}

# ---------- Output helpers ----------
function Say($msg, $color = "White") { Write-Host $msg -ForegroundColor $color }
# Every stage is numbered ("step 3 of 15"), so anyone glancing at the window
# can see it is moving and how far along it is (students thought a quiet
# window had frozen, Dec 2026). The number goes AFTER the name, so anything
# that looks for "==> Checking ..." still finds it. The second (permission)
# window is short and is not numbered.
$script:StepNo = 0
$script:StepTotal = 0
if (-not $MachineToolsOnly) {
    # A check-only run has 11 stages; a full run adds the two "does it work in
    # a new window" checks and the sign-ins, and Claude Code unless skipped.
    $script:StepTotal = 11
    if (-not $DiagnoseOnly) {
        $script:StepTotal = 14
        if (-not $SkipClaudeCode) { $script:StepTotal = 15 }
    }
}
function Step($msg) {
    $script:StepNo++
    $label = ''
    if ($script:StepNo -le $script:StepTotal) { $label = "  (step $($script:StepNo) of $($script:StepTotal))" }
    Write-Host ""
    Write-Host "==> $msg$label" -ForegroundColor Cyan
}
function OK($msg)    { Write-Host "    [OK] $msg" -ForegroundColor Green }
function Warn($msg)  { Write-Host "    [!]  $msg" -ForegroundColor Yellow }
function Fail($msg)  { Write-Host "    [X]  $msg" -ForegroundColor Red }
function Info($msg)  { Write-Host "         $msg" -ForegroundColor Gray }

# ---------- Version helpers ----------
# Runs "<tool> --version" and returns just the version number (e.g. "26.13.0"),
# or $null when the tool runs but prints no version (an error message instead).
# Callers treat $null as "broken" and mark the tool Failed instead of green.
# A tool that crashes inside Node.js ends with "Node.js v26.13.1" - that is
# Node's version, not the tool's, so it doesn't count. And a tool that can't
# start can still mention a version in its error message (Vercel's starter
# does), so it must also exit cleanly.
function Get-ToolVersion([string]$Exe) {
    $global:LASTEXITCODE = 0
    try {
        $out = (& $Exe --version 2>&1 | ForEach-Object { "$_" } |
            Where-Object { $_ -notmatch '^\s*Node\.js v\d' }) -join "`n"
    } catch {
        return $null
    }
    if ($global:LASTEXITCODE -ne 0) { return $null }
    if ($out -match '(\d+\.\d+(\.\d+)?)') { return $Matches[1] }
    return $null
}

# When a tool doesn't run, show what it printed, so the log says why.
# npm's .ps1 starter can hide a crash message, so prefer the .cmd one next to it.
function Show-ToolOutput([string]$Exe) {
    $cmd = Get-Command $Exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd) {
        Info "'$Exe' is not on PATH."
        return
    }
    $run = $cmd.Source
    if ($run -like '*.ps1') {
        $sibling = [IO.Path]::ChangeExtension($run, '.cmd')
        if (Test-Path $sibling) { $run = $sibling }
    }
    try {
        # (Windows PowerShell turns each blank error line into "...RemoteException")
        $out = @(& $run --version 2>&1 | ForEach-Object { "$_" } |
            Where-Object { $_.Trim() -and $_ -ne 'System.Management.Automation.RemoteException' })
    } catch {
        $out = @("$($_.Exception.Message)")
    }
    if (-not $out) { $out = @('(nothing)') }
    Info "'$Exe --version' printed:"
    $out | Select-Object -First 8 | ForEach-Object { Info "  $_" }
}

# "26.13.0" -> 26 ; $null or garbage -> 0
function Get-MajorVersion([string]$Version) {
    if ($Version -match '^(\d+)\.') { return [int]$Matches[1] }
    return 0
}

# Oldest Node the workshop tools support: Vercel CLI needs 20+, Claude Code asks
# for 22+. 23 and 25 were short-lived releases that no longer get security fixes.
# Raise NodeMinMajor to 24 after April 2027, when Node 22 reaches end of life.
$script:NodeMinMajor = 22
function Test-NodeTooOld([int]$Major) {
    return ($Major -lt $script:NodeMinMajor -or $Major -eq 23 -or $Major -eq 25)
}

# Printed when Claude Code can't be installed or won't start. Anthropic's own
# installer, run by hand in a fresh window, is the most reliable fallback; the
# next run of this script then finds it and puts it on PATH.
function Show-ClaudeFixHint {
    Info "Fix: open a NEW PowerShell window and run Anthropic's installer:"
    Info "     irm https://claude.ai/install.ps1 | iex"
    Info "     then run this fixer again (it adds Claude Code to PATH)."
}

Write-Host ""
Say "=================================================================" Cyan
Say "  Vibe Code Workshop - 'xxx not recognized' fixer" Cyan
Say "=================================================================" Cyan
if ($MachineToolsOnly) {
    Say "  This extra window installs the tools that need Windows permission." Gray
    Say "  Leave it open - it closes by itself when it has finished." Gray
    Say "  (running from $PSScriptRoot)" DarkGray
} else {
    Say "  This installs and checks Python, Node.js, Git, GitHub CLI," Gray
    Say "  Supabase CLI, Vercel CLI and Claude Code, then signs you in." Gray
    Say "  Leave this window open until it says it has finished." Gray
}
Write-Host ""

# ---------- Which Windows account is this window running as? ----------
# "Run as administrator" does not always mean "the same person, with more
# rights". When Windows asks for another account's password, or (Windows 11
# "Administrator protection") for a face / fingerprint / PIN, the window runs
# as a DIFFERENT account. Anything personal done there - PATH, the PowerShell
# script setting, npm tools, sign-ins - lands in that other account, and the
# student's own windows (and Claude) never see it.
$script:Me         = [Security.Principal.WindowsIdentity]::GetCurrent()
$script:MySid      = $script:Me.User.Value
$script:IsElevated = ([Security.Principal.WindowsPrincipal]$script:Me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# The person signed in to Windows = whoever owns the desktop (explorer.exe) of
# this session. $null when there is no desktop (a cloud test machine).
function Get-DesktopUser {
    try {
        $sessionId = (Get-Process -Id $PID).SessionId
        $shell = Get-CimInstance Win32_Process -Filter "Name='explorer.exe' AND SessionId=$sessionId" -ErrorAction Stop | Select-Object -First 1
        if (-not $shell) { return $null }
        $sid   = (Invoke-CimMethod -InputObject $shell -MethodName GetOwnerSid -ErrorAction Stop).Sid
        $owner = Invoke-CimMethod -InputObject $shell -MethodName GetOwner -ErrorAction Stop
        if (-not $sid) { return $null }
        return [PSCustomObject]@{ Sid = $sid; Name = "$($owner.Domain)\$($owner.User)" }
    } catch {
        return $null
    }
}

# $true in the Administrator window when it is NOT the student's own account.
$script:OtherAccount = $false
if ($MachineToolsOnly) {
    $script:OtherAccount = [bool]($DesktopUserSid -and $DesktopUserSid -ne $script:MySid)
    if ($script:OtherAccount) {
        Info "This Administrator window is a different Windows account ($($script:Me.Name))."
        Info "It installs only tools for the whole PC; the rest happens in the first window."
    }
} elseif ($script:IsElevated -and -not $AnyAccount) {
    $desktopUser = Get-DesktopUser
    if ($desktopUser -and $desktopUser.Sid -ne $script:MySid) {
        Write-Host ""
        Fail "This window is running as a different Windows account than the one signed in."
        Info "  This window : $($script:Me.Name)"
        Info "  Signed in   : $($desktopUser.Name)"
        Info "The tools would be set up for the wrong account, and your own windows"
        Info "(and Claude) would not find them."
        Write-Host ""
        if ($DiagnoseOnly) {
            Warn "Diagnose only - carrying on, but everything below describes THAT account."
        } else {
            Say "  WHAT TO DO: close this window, then double-click run-fixer.bat" Yellow
            Say "  the normal way. Do NOT choose 'Run as administrator'." Yellow
            Write-Host ""
            # A note for whoever started this window (Claude reads it).
            try { [IO.File]::WriteAllText((Join-Path $ResultDir 'vca-setup-status.txt'), "wrong-account`r`n") } catch { }
            if ($script:LogPath) { try { Stop-Transcript | Out-Null } catch { } }
            exit 3
        }
    }
}

# ---------- Result files (what Claude and the workshop team read) ----------
# vca-setup-result.txt  : the short list the student sends to the team
# vca-setup-details.txt : versions, paths and notes, for whoever helps them
# vca-setup-status.txt  : "running" / "finished" - lets whoever started this
#                         window (Claude) see that it really opened
$script:ResultFile  = Join-Path $ResultDir 'vca-setup-result.txt'
$script:DetailsFile = Join-Path $ResultDir 'vca-setup-details.txt'
$script:StatusFile  = Join-Path $ResultDir 'vca-setup-status.txt'
function Write-TextFile([string]$Path, [string]$Text) {
    try {
        [IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
        return $true
    } catch {
        Warn "Could not write ${Path}: $($_.Exception.Message)"
        return $false
    }
}
if (-not $DiagnoseOnly -and -not $MachineToolsOnly) {
    # An old result must not be mistaken for this run's.
    Remove-Item $script:ResultFile, $script:DetailsFile -Force -ErrorAction SilentlyContinue
    Write-TextFile $script:StatusFile "running`r`nstarted: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`r`n" | Out-Null
}

# While Windows shows its "Do you want to allow this app to make changes?"
# pop-up, the first line of the status note says "permission". It goes back
# to "running" as soon as the student has answered, with how they answered
# underneath. So Claude can see it by itself - nobody has to type "done".
#   line 1:  permission            (the pop-up is on screen)
#   line 1:  running               (answered)
#   later:   permission: given     (or: not-given)
$script:PermissionNotes = ''
function Write-PermissionAsk {
    if ($DiagnoseOnly -or $MachineToolsOnly) { return }
    $text = "permission`r`nWindows is asking the student: 'Do you want to allow this app to make changes?' They click Yes.`r`n$($script:PermissionNotes)"
    Write-TextFile $script:StatusFile $text | Out-Null
}
# A long, quiet part (the second window installing): tell Claude, so Claude
# can tell the student in the chat - that is where the student is looking.
#   line 1:  long-wait      (while it runs)   then   running
#   later:   what: ... / how-long: ...        then   long-wait: finished
function Write-LongWait([string]$What, [string]$HowLong) {
    if ($DiagnoseOnly -or $MachineToolsOnly) { return }
    $text = "long-wait`r`nwhat: $What`r`nhow-long: $HowLong`r`nA second window is installing these and closes by itself. No more pop-ups are expected and the student does not need to do anything.`r`n$($script:PermissionNotes)"
    Write-TextFile $script:StatusFile $text | Out-Null
}
function Write-LongWaitEnd {
    if ($DiagnoseOnly -or $MachineToolsOnly) { return }
    Write-TextFile $script:StatusFile "running`r`nlong-wait: finished`r`n$($script:PermissionNotes)" | Out-Null
}
function Write-PermissionAnswer([bool]$Given) {
    if ($DiagnoseOnly -or $MachineToolsOnly) { return }
    $state = if ($Given) { 'given' } else { 'not-given' }
    $script:PermissionNotes += "permission: $state`r`n"
    Write-TextFile $script:StatusFile "running`r`n$($script:PermissionNotes)" | Out-Null
}

# ---------- PATH helpers ----------
function Get-UserPath {
    $raw = [Environment]::GetEnvironmentVariable("Path","User")
    if (-not $raw) { return @() }
    return @($raw -split ';' | Where-Object { $_ -ne "" })
}
function Set-UserPath($entries) {
    # Use .NET API, NOT setx. setx truncates at 1024 chars and corrupts PATH.
    [Environment]::SetEnvironmentVariable("Path", ($entries -join ';'), "User")
}
function Add-UserPathEntry($folder) {
    if (-not (Test-Path $folder)) {
        Warn "Skip add to PATH (folder missing): $folder"
        return $false
    }
    $entries = Get-UserPath
    if ($entries -contains $folder) {
        Info "Already on User PATH: $folder"
        return $false
    }
    if ($DiagnoseOnly) {
        Warn "WOULD ADD to PATH: $folder  (run without -DiagnoseOnly to apply)"
        return $false
    }
    Set-UserPath ($entries + $folder)
    $env:Path = "$env:Path;$folder"
    OK "Added to PATH: $folder"
    return $true
}
function Refresh-Path {
    $env:Path = (
        [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
        [Environment]::GetEnvironmentVariable("Path","User")
    )
}

# Chocolatey by its full path. It installs itself under ProgramData, where only
# administrators can change files - so a look-alike choco.exe somewhere else on
# PATH is never the one that gets run with Windows permission.
function Get-ChocoExe {
    $exe = Join-Path $env:ProgramData 'chocolatey\bin\choco.exe'
    if (Test-Path -LiteralPath $exe -PathType Leaf) { return $exe }
    return $null
}

# ---------- Bootstrap Chocolatey (fallback when winget is missing) ----------
function Install-Chocolatey {
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        OK "Chocolatey already installed"
        return $true
    }
    Info "Installing Chocolatey package manager (~5 MB, much faster than bootstrapping winget)..."
    if (-not $script:IsElevated) {
        # Chocolatey needs Administrator, and this window runs as the student.
        # So only this one step runs in an Administrator window (one Yes pop-up).
        Info "Windows will ask for permission - click Yes."
        $bootstrap = "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; " +
                     "Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))"
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($bootstrap))
        Write-PermissionAsk
        try {
            $p = Start-Process -FilePath $script:WindowsPowerShell -Verb RunAs -PassThru -ErrorAction Stop `
                -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded)
            Write-PermissionAnswer $true
            $null = $p.Handle
            $p.WaitForExit()
        } catch {
            Write-PermissionAnswer $false
            Fail "Windows did not give permission to install Chocolatey: $($_.Exception.Message)"
            return $false
        }
        Refresh-Path
        if (Get-Command choco -ErrorAction SilentlyContinue) {
            OK "Chocolatey bootstrap succeeded"
            return $true
        }
        Fail "Chocolatey install finished but 'choco' is not on PATH"
        return $false
    }
    try {
        Set-ExecutionPolicy Bypass -Scope Process -Force
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
        Refresh-Path
        if (Get-Command choco -ErrorAction SilentlyContinue) {
            OK "Chocolatey bootstrap succeeded"
            return $true
        }
        Fail "Chocolatey install completed but 'choco' not on PATH"
        return $false
    } catch {
        Fail "Could not bootstrap Chocolatey: $($_.Exception.Message)"
        return $false
    }
}

# Wraps a package install across winget and choco so the per-tool functions
# don't need to branch. Sets $LASTEXITCODE; returns $true on success.
function Invoke-PackageInstall {
    param(
        [Parameter(Mandatory)][string]$WingetId,
        [Parameter(Mandatory)][string]$ChocoId,
        [string[]]$ChocoExtraArgs = @(),
        [string[]]$WingetExtraArgs = @()
    )
    if ($script:PackageManager -eq 'winget') {
        # --disable-interactivity suppresses the spinner that prints as garbled
        # / \ | - columns in classic Windows PowerShell when stdout is piped.
        # --source winget skips the Microsoft Store source, which can fail or
        # stall on some networks and isn't needed for any of these packages.
        & winget install -e --id $WingetId --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements @WingetExtraArgs | Out-Host
    } elseif ($script:PackageManager -eq 'choco') {
        # "upgrade" installs the package if it's missing AND upgrades it if an
        # older version is there ("install" would just skip it).
        $chocoArgs = @('upgrade', $ChocoId, '-y', '--no-progress') + $ChocoExtraArgs
        $chocoExe  = Get-ChocoExe
        if (-not $chocoExe) {
            Fail "Chocolatey is not in its usual place ($env:ProgramData\chocolatey), so it was not used."
            $global:LASTEXITCODE = 1
        } elseif ($script:IsElevated) {
            & $chocoExe @chocoArgs | Out-Host
        } else {
            # Chocolatey installs for the whole PC and needs Administrator; this
            # window runs as the student. Run just this install with permission.
            Info "Windows will ask for permission - click Yes."
            Write-PermissionAsk
            try {
                $p = Start-Process -FilePath $chocoExe -Verb RunAs -PassThru -ErrorAction Stop -ArgumentList $chocoArgs
                Write-PermissionAnswer $true
                $null = $p.Handle
                $p.WaitForExit()
                $global:LASTEXITCODE = $p.ExitCode
            } catch {
                Write-PermissionAnswer $false
                Fail "Windows did not give permission: $($_.Exception.Message)"
                $global:LASTEXITCODE = 1
            }
        }
    } else {
        Fail "No package manager (winget or Chocolatey) is available on this PC."
        $global:LASTEXITCODE = 1
        return $false
    }
    return ($LASTEXITCODE -eq 0)
}

# Enumerate every python.exe under the install roots winget AND choco use.
# Choco installs to C:\Python314\, winget to %LOCALAPPDATA%\Programs\Python\Python314\.
# Use a literal "...\python.exe" in the path (with a wildcard segment in between)
# rather than -Filter: with a wildcard *directory* path, -Filter checks the matched
# directory's NAME, not its contents, so it always returns nothing.
function Find-PythonInstalls {
    $found = @()
    $found += Get-ChildItem -Path "$env:LOCALAPPDATA\Programs\Python\*\python.exe" -ErrorAction SilentlyContinue
    $found += Get-ChildItem -Path "$env:ProgramFiles\Python*\python.exe" -ErrorAction SilentlyContinue
    $found += Get-ChildItem -Path "${env:ProgramFiles(x86)}\Python*\python.exe" -ErrorAction SilentlyContinue
    $found += Get-ChildItem -Path "C:\Python*\python.exe" -ErrorAction SilentlyContinue

    # Targeted alternates: Scoop, Anaconda/Miniconda, D:/E: drive installs.
    # Cheap Test-Path checks - safe when drives or folders don't exist.
    $found += Get-ChildItem -Path "$env:USERPROFILE\scoop\apps\python*\current\python.exe" -ErrorAction SilentlyContinue
    foreach ($conda in @("$env:USERPROFILE\anaconda3\python.exe", "$env:USERPROFILE\miniconda3\python.exe")) {
        if (Test-Path $conda) { $found += Get-Item $conda }
    }
    foreach ($drive in @('D:','E:')) {
        $found += Get-ChildItem -Path "$drive\Python*\python.exe" -ErrorAction SilentlyContinue
    }

    return @($found | Where-Object { $_.FullName -notmatch '\\WindowsApps\\' })
}

# Returns a python.exe's version as [version] (e.g. 3.14.10), or $null.
function Get-PythonVersion([string]$Exe) {
    $v = Get-ToolVersion $Exe
    if (-not $v) { return $null }
    try { return [version]$v } catch { return $null }
}

# Highest-version python.exe at or above $Minimum among the known install
# folders, as @{ Path; Version } - or $null if there is none.
function Find-BestPython([version]$Minimum = [version]'0.0') {
    $best = $null
    foreach ($c in (Find-PythonInstalls)) {
        $v = Get-PythonVersion $c.FullName
        if ($v -and $v -ge $Minimum -and (-not $best -or $best.Version -lt $v)) {
            $best = [PSCustomObject]@{ Path = $c.FullName; Version = $v }
        }
    }
    return $best
}

# Where Node.js installers put node.exe (used when it is installed but not on PATH).
$script:NodeCandidates = @(
    "$env:ProgramFiles\nodejs\node.exe",
    "${env:ProgramFiles(x86)}\nodejs\node.exe",
    "$env:LOCALAPPDATA\Programs\nodejs\node.exe",
    # Targeted alternates: Scoop and D:/E: drive installs.
    "$env:USERPROFILE\scoop\apps\nodejs\current\node.exe",
    "$env:USERPROFILE\scoop\apps\nodejs-lts\current\node.exe",
    "D:\nodejs\node.exe",
    "E:\nodejs\node.exe"
)

# Where the different installers put claude (used to fix PATH if needed):
$claudeCandidates = @(
    "$env:LOCALAPPDATA\Microsoft\WinGet\Links\claude.exe",
    "$env:ProgramFiles\WinGet\Links\claude.exe",
    "$env:ProgramData\chocolatey\bin\claude.exe",
    "$env:USERPROFILE\.local\bin\claude.exe",
    "$env:APPDATA\npm\claude.cmd"
)

# ---------- Tools for the whole PC go in an Administrator window ----------
# Python, Node.js, Git and GitHub CLI install for the whole PC, so they need
# Windows' permission. This window runs as the student (see "Which Windows
# account" above), so it opens ONE Administrator copy of this script for just
# those tools - one Yes pop-up, and none at all when nothing is missing.
# Claude Code rides along when that window is the student's own account
# (the way it has always been installed).
$script:MachineToolList = @()
if ($MachineToolsOnly) {
    $script:MachineToolList = @("$MachineTools" -split ',' | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ })
    if ($script:OtherAccount) {
        $script:MachineToolList = @($script:MachineToolList | Where-Object { $_ -ne 'claude' })
    }
}
# In the Administrator window: is this tool on its list? Otherwise: always yes.
function Test-ToolWanted([string]$Tool) {
    if (-not $MachineToolsOnly) { return $true }
    return ($script:MachineToolList -contains $Tool)
}

function Get-MissingMachineTools {
    Refresh-Path
    $missing = @()
    $py = Find-BestPython
    if (-not ($py -and $py.Version -ge [version]'3.14')) { $missing += 'python' }

    $nodeExe = $null
    $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    if ($nodeCmd) { $nodeExe = $nodeCmd.Source }
    else { $nodeExe = $script:NodeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1 }
    $nodeVer = if ($nodeExe) { Get-ToolVersion $nodeExe } else { $null }
    if (-not $nodeVer -or (Test-NodeTooOld (Get-MajorVersion $nodeVer))) { $missing += 'node' }

    foreach ($tool in @('git', 'gh')) {
        if (-not ((Get-Command $tool -ErrorAction SilentlyContinue) -and (Get-ToolVersion $tool))) { $missing += $tool }
    }
    if (-not $SkipClaudeCode) {
        $hasClaude = [bool](Get-Command claude -ErrorAction SilentlyContinue)
        if (-not $hasClaude) { $hasClaude = [bool]($claudeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1) }
        if (-not $hasClaude) { $missing += 'claude' }
    }
    return $missing
}

# On a student laptop this window has no Windows permission, so the second
# window is opened. Cloud test machines always have permission already, so the
# tests set VCA_TEST_PERMISSION_WINDOW=1 to make this window open it anyway.
$openPermissionWindow = (-not $script:IsElevated) -or ($env:VCA_TEST_PERMISSION_WINDOW -eq '1')
if (-not $DiagnoseOnly -and -not $MachineToolsOnly -and $openPermissionWindow) {
    $missingTools = @(Get-MissingMachineTools)
    $needPermission = @($missingTools | Where-Object { $_ -ne 'claude' })
    if ($needPermission.Count -gt 0) {
        $script:StepTotal++   # this stage only exists when something is missing
        Step "Installing the tools that need Windows permission"
        Info "To install: $($missingTools -join ', ')"
        Write-Host ""
        Say "    A Windows pop-up will ask: 'Do you want to allow this app to make changes?'" Yellow
        Say "    Click YES. A second window opens, installs these, and closes by itself." Yellow
        Say "    (If it asks for a password or PIN instead, enter the one for this PC.)" Yellow
        Write-Host ""
        # The second window runs with Windows permission, so it must not run a
        # file that this account could still change. It is handed a short fixed
        # command instead, which copies this script into a new folder under
        # Program Files (only administrators can change files there), checks the
        # copy against the fingerprint taken when this window started, runs the
        # copy, and removes it again.
        $lit = { param([string]$s) "'" + ("$s" -replace "'", "''") + "'" }
        $adminCommand = @'
$ErrorActionPreference = 'Stop'
$ps   = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$dir  = Join-Path $env:ProgramFiles ('vca-setup-' + [Guid]::NewGuid().ToString('N'))
$code = 1
try {
    New-Item -ItemType Directory -Path $dir | Out-Null
    $copy = Join-Path $dir 'fix-vibecode.ps1'
    Copy-Item -LiteralPath __SRC__ -Destination $copy
    if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne __HASH__) {
        throw 'The setup file was changed after it started, so nothing was installed in this window.'
    }
    & $ps -NoProfile -ExecutionPolicy Bypass -File $copy -MachineToolsOnly -MachineTools __TOOLS__ -DesktopUserSid __SID__ -ResultDir __DIR__
    $code = $LASTEXITCODE
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    Start-Sleep -Seconds 8
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
}
exit $code
'@
        $adminCommand = $adminCommand.Replace('__SRC__', (& $lit $PSCommandPath)).Replace('__HASH__', (& $lit $script:SelfHash)).Replace('__TOOLS__', (& $lit ($missingTools -join ','))).Replace('__SID__', (& $lit $script:MySid)).Replace('__DIR__', (& $lit $ResultDir))
        $encodedAdmin = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($adminCommand))
        $child = $null
        Write-PermissionAsk
        try {
            if (-not $script:SelfHash) { throw 'this setup file could not be read to check it' }
            $child = Start-Process -FilePath $script:WindowsPowerShell -Verb RunAs -PassThru -ErrorAction Stop `
                -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encodedAdmin)
            Write-PermissionAnswer $true
        } catch {
            Write-PermissionAnswer $false
            Warn "Windows permission was not given ($($_.Exception.Message))."
            Warn "Carrying on without it - Windows may ask again for each tool."
        }
        if ($child) {
            Info "Waiting for the second window to finish. This can take 5-15 minutes..."
            Info "A line appears here every minute, so you can see it is still going."
            Write-LongWait "the tools that need Windows permission ($($needPermission -join ', '))" '5-15 minutes'
            # This window must not carry on while that one is still installing.
            $waitStart = Get-Date
            try {
                $null = $child.Handle
                while (-not $child.WaitForExit(60000)) {
                    Info "Still installing in the second window - $([int]((Get-Date) - $waitStart).TotalMinutes) min so far. This is normal."
                }
            } catch {
                $ticks = 0
                while (Get-Process -Id $child.Id -ErrorAction SilentlyContinue) {
                    Start-Sleep -Seconds 3
                    $ticks++
                    if ($ticks % 20 -eq 0) { Info "Still installing in the second window - $([int]($ticks / 20)) min so far. This is normal." }
                }
            }
            Write-LongWaitEnd
            $childCode = $null
            try { $childCode = $child.ExitCode } catch { }
            if ($childCode -eq 0) { OK "The second window has finished." }
            else { Warn "The second window has closed (code '$childCode') - checking what it managed to install." }
        }
        Refresh-Path
    }
}

# ---------- Preflight: pick a package manager ----------
Step "Choosing a package manager (winget preferred, Chocolatey fallback)"
$script:PackageManager = $null

$wingetCmd = Get-Command winget -ErrorAction SilentlyContinue
if ($wingetCmd) {
    try {
        $wv = (& winget --version) 2>&1
        OK "winget $wv (using winget)"
        $script:PackageManager = 'winget'
    } catch {
        Warn "winget found but did not respond to --version: $_"
    }
}

if (-not $script:PackageManager) {
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        # Chocolatey is already here (e.g. from an earlier run) - just use it.
        Warn "winget is not available - using Chocolatey (already installed)."
        $script:PackageManager = 'choco'
    } elseif ($DiagnoseOnly) {
        Fail "winget not available, and Chocolatey bootstrap is skipped in -DiagnoseOnly mode."
        Info "Re-run without -DiagnoseOnly to install Chocolatey + the workshop tools."
        if ($script:LogPath) { try { Stop-Transcript | Out-Null } catch { } }
        exit 2
    } else {
        Warn "winget is not available - falling back to Chocolatey."
        if (Install-Chocolatey) {
            $script:PackageManager = 'choco'
            OK "Using Chocolatey"
        } elseif ($script:IsElevated) {
            Fail "No package manager available (winget missing, Chocolatey bootstrap failed)."
            Info "Install winget (App Installer from Microsoft Store) or run Chocolatey's installer manually:"
            Info "  https://chocolatey.org/install"
            if ($script:LogPath) { try { Stop-Transcript | Out-Null } catch { } }
            exit 2
        } else {
            # Carry on: whatever is already installed still gets set up, signed
            # in and checked. Anything missing is reported in the result list.
            Fail "No package manager available (winget missing, Chocolatey could not be installed)."
            Info "Carrying on with the tools that are already on this PC."
        }
    }
}

# The next three steps are personal to the student's account, so the
# Administrator window (which may be another account) skips them.
if (-not $MachineToolsOnly) {

    # ---------- Back up PATH ----------
    Step "Backing up your current PATH"
    $backupDir = "$env:USERPROFILE\path-backups"
    if ($DiagnoseOnly) {
        Info "Diagnose only - nothing will be changed, so no backup needed."
    } else {
        New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        [Environment]::GetEnvironmentVariable("Path","User")    | Out-File "$backupDir\user-path-$stamp.txt"    -Encoding UTF8
        [Environment]::GetEnvironmentVariable("Path","Machine") | Out-File "$backupDir\machine-path-$stamp.txt" -Encoding UTF8
        OK "Backed up to $backupDir"
    }

    # ---------- Clean broken/duplicate PATH entries ----------
    Step "Cleaning broken and duplicate PATH entries"
    $userEntries = Get-UserPath
    $cleaned = @()
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $brokenCount = 0
    $dupCount = 0

    foreach ($e in $userEntries) {
        $trimmed = $e.Trim()
        if ($trimmed -eq "") { continue }
        if (-not $seen.Add($trimmed)) { $dupCount++; continue }
        $expanded = [Environment]::ExpandEnvironmentVariables($trimmed)
        if ($trimmed -match '%[^%]+%' -or (Test-Path -LiteralPath $expanded)) {
            $cleaned += $trimmed
        } else {
            $brokenCount++
            Info "Broken entry removed: $trimmed"
        }
    }

    if (-not $DiagnoseOnly -and ($brokenCount -gt 0 -or $dupCount -gt 0)) {
        Set-UserPath $cleaned
        OK "Cleaned User PATH: removed $brokenCount broken, $dupCount duplicate"
    } elseif ($brokenCount -gt 0 -or $dupCount -gt 0) {
        Warn "Found $brokenCount broken and $dupCount duplicate entries (diagnose only)"
    } else {
        OK "User PATH looks clean"
    }

    $totalLen = ($cleaned -join ';').Length
    if ($totalLen -gt 1024) {
        Warn "User PATH is $totalLen chars (>1024). NEVER use setx to edit PATH."
    }

    # ---------- PowerShell execution policy (CurrentUser scope) ----------
    # Without this, npm/supabase/vercel/etc. fail in every new PowerShell session
    # with "running scripts is disabled" because they're installed as .ps1 shims.
    # The .bat wrapper sets Bypass for THIS process only; we need a persistent
    # setting for the student's future PowerShell windows (e.g. Claude Desktop's
    # terminal). This only helps when this window IS the student's account. RemoteSigned is the standard dev setting - local scripts run,
    # downloaded ones still need a signature.
    Step "Setting PowerShell execution policy for CurrentUser"
    if (-not $DiagnoseOnly) {
        $okPolicies = @('RemoteSigned', 'Unrestricted', 'Bypass')
        $setErr = $null
        try {
            Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force -ErrorAction Stop
        } catch {
            # Set-ExecutionPolicy can throw "Security error" even when the registry
            # write succeeds (e.g. in Windows Sandbox or under some lockdown configs).
            # Don't fail outright - check the actual policy below and decide from there.
            $setErr = $_.Exception.Message
        }

        $currentUserPolicy = Get-ExecutionPolicy -Scope CurrentUser
        $resolved = Get-ExecutionPolicy
        if ($currentUserPolicy -in $okPolicies -and $resolved -in $okPolicies) {
            OK "CurrentUser execution policy = $currentUserPolicy (effective: $resolved)"
        } elseif ($currentUserPolicy -in $okPolicies) {
            Warn "CurrentUser is '$currentUserPolicy' but effective policy is '$resolved' (Group Policy override)."
            Warn "npm/supabase/vercel may still fail in fresh shells. Contact your IT admin."
        } else {
            if ($setErr) {
                Fail "Could not set execution policy: $setErr"
            } else {
                Fail "Execution policy is '$currentUserPolicy', expected one of: $($okPolicies -join ', ')"
            }
            Warn "Students will hit 'running scripts is disabled' when using npm/supabase/vercel."
        }
    } else {
        $current = Get-ExecutionPolicy -Scope CurrentUser
        Info "CurrentUser policy is currently '$current'. Would set to RemoteSigned."
    }

}

# ---------- Find and fix Python ----------
Step "Checking Python"
Refresh-Path

function Install-Python {
    $pythonExe = $null

    # Enumerate ALL python.exe under common install roots (don't trust
    # Get-Command order) and pick the highest version.
    $best = Find-BestPython

    if ($best -and ($best.Version -ge [version]'3.14')) {
        $pythonExe = $best.Path
        OK "Python $($best.Version) found: $pythonExe"

        $pyDir = Split-Path $pythonExe -Parent
        $scriptsDir = Join-Path $pyDir "Scripts"
        $userEntries = Get-UserPath
        if ($userEntries -notcontains $pyDir) {
            # Prepend so this Python wins lookup order
            if (-not $DiagnoseOnly) {
                $filtered = $userEntries | Where-Object { $_ -ne $pyDir }
                Set-UserPath (@($pyDir, $scriptsDir) + $filtered)
                $env:Path = "$pyDir;$scriptsDir;$env:Path"
                OK "Prepended to User PATH: $pyDir"
                Set-Result -Tool 'python' -Status 'PathFixed' -Version "$($best.Version)" -Path $pythonExe
            } else {
                Warn "WOULD prepend Python to PATH (diagnose only)"
                Set-Result -Tool 'python' -Status 'Skipped' -Version "$($best.Version)" -Path $pythonExe -Notes "PATH fix pending"
            }
        } else {
            Set-Result -Tool 'python' -Status 'AlreadyInstalled' -Version "$($best.Version)" -Path $pythonExe
        }
        return
    }

    if ($best) {
        Warn "Found Python $($best.Version), but workshop requires 3.14+. Will install 3.14 alongside."
    } else {
        Warn "No Python install found."
    }

    if ($DiagnoseOnly) {
        Set-Result -Tool 'python' -Status 'Skipped' -Notes "Would install Python 3.14 via $($script:PackageManager)"
        return
    }

    Info "Installing Python 3.14 via $($script:PackageManager)..."
    # python314 (not python3) on Chocolatey: python3 now gives 3.15, and both
    # package managers should hand out the same version.
    # In an Administrator window that is another account, winget's usual
    # "just for me" Python would land in THAT account - ask for a whole-PC one.
    $pyScope = if ($script:OtherAccount) { @('--scope', 'machine') } else { @() }
    if (-not (Invoke-PackageInstall -WingetId 'Python.Python.3.14' -ChocoId 'python314' -WingetExtraArgs $pyScope)) {
        Fail "Install of Python failed via $($script:PackageManager) (exit code $LASTEXITCODE)"
        Set-Result -Tool 'python' -Status 'Failed' -Notes "$($script:PackageManager) exit $LASTEXITCODE"
        return
    }
    Refresh-Path

    # Re-find after install (re-enumerate roots so we catch both winget AND choco
    # paths). Accept 3.14 OR NEWER - not exactly 3.14 - so a newer Python is
    # never reported as "Failed".
    $newBest = Find-BestPython -Minimum ([version]'3.14')
    if ($newBest) {
        $pyDir = Split-Path $newBest.Path -Parent
        $scriptsDir = Join-Path $pyDir "Scripts"
        $userEntries = Get-UserPath
        $filtered = $userEntries | Where-Object { $_ -ne $pyDir -and $_ -ne $scriptsDir }
        Set-UserPath (@($pyDir, $scriptsDir) + $filtered)
        $env:Path = "$pyDir;$scriptsDir;$env:Path"
        OK "Python $($newBest.Version) installed and on PATH: $($newBest.Path)"
        Set-Result -Tool 'python' -Status 'Installed' -Version "$($newBest.Version)" -Path $newBest.Path
    } else {
        Fail "Python install reported success but python.exe not found in expected location"
        Set-Result -Tool 'python' -Status 'Failed' -Notes "Post-install search failed"
    }
}

if (Test-ToolWanted 'python') { Install-Python }

# ---------- Find and fix Node.js ----------
Step "Checking Node.js"
Refresh-Path

# The folder "npm install -g" puts commands in (supabase, vercel). On most PCs
# that's %APPDATA%\npm, but npm can be set up to use another folder - so ask
# npm, and make sure that folder is on PATH, or the tools install but can't be
# found.
function Get-NpmGlobalBin {
    $prefix = ''
    if (Get-Command npm.cmd -ErrorAction SilentlyContinue) {
        $prefix = "$(& npm.cmd prefix -g 2>$null | Select-Object -Last 1)".Trim()
    }
    if (-not $prefix) { $prefix = "$env:APPDATA\npm" }
    return $prefix.TrimEnd('\')
}
function Add-NpmGlobalToPath {
    $npmGlobal = Get-NpmGlobalBin
    $machine = @([Environment]::GetEnvironmentVariable('Path', 'Machine') -split ';' | ForEach-Object { $_.TrimEnd('\') })
    if ($machine -contains $npmGlobal) { return }
    if (-not (Test-Path $npmGlobal)) {
        if ($DiagnoseOnly) { return }
        New-Item -ItemType Directory -Path $npmGlobal -Force | Out-Null
    }
    Add-UserPathEntry $npmGlobal | Out-Null
}

function Install-Node {
    $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    $pathFixed = $false

    if (-not $nodeCmd) {
        Warn "node not on PATH. Searching for existing install..."
        $found = $script:NodeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($found) {
            $nodeDir = Split-Path $found -Parent
            if ($DiagnoseOnly) {
                Add-UserPathEntry $nodeDir | Out-Null
                $foundVer = Get-ToolVersion $found
                $foundShow = if ($foundVer) { "v$foundVer" } else { '' }
                Set-Result -Tool 'node' -Status 'Skipped' -Version $foundShow -Path $found -Notes "Found but not on PATH - would add $nodeDir"
                return
            }
            Add-UserPathEntry $nodeDir | Out-Null
            Refresh-Path
            $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
            if ($nodeCmd) {
                OK "Found existing Node at: $found (PATH fixed)"
                $pathFixed = $true
            }
        }
    }

    if ($nodeCmd) {
        # npm.cmd, not bare "npm": npm 11.x ships an npm.ps1 shim that mangles
        # args when invoked as `& npm` from another .ps1 ("Unknown command: pm").
        $nv   = Get-ToolVersion 'node'
        $npmv = Get-ToolVersion 'npm.cmd'
        $nvShow = if ($nv) { "v$nv" } else { '(no version)' }
        OK "node $nvShow,  npm $npmv  ($($nodeCmd.Source))"

        if (Test-NodeTooOld (Get-MajorVersion $nv)) {
            Warn "Node $nvShow is too old or out of support (need v$($script:NodeMinMajor)+, not 23/25)."
            if (-not $DiagnoseOnly) {
                Info "Upgrading to the current LTS via $($script:PackageManager)..."
                Invoke-PackageInstall -WingetId 'OpenJS.NodeJS.LTS' -ChocoId 'nodejs-lts' | Out-Null
                Refresh-Path
                $nv2 = Get-ToolVersion 'node'
                $node2 = Get-Command node -ErrorAction SilentlyContinue
                $node2Path = if ($node2) { $node2.Source } else { '' }
                if ($nv2 -and -not (Test-NodeTooOld (Get-MajorVersion $nv2))) {
                    OK "node upgraded: v$nv2"
                    Set-Result -Tool 'node' -Status 'Installed' -Version "v$nv2" -Path $node2Path
                } else {
                    $stillShow = if ($nv2) { "v$nv2" } else { 'not working' }
                    Fail "Node is still $stillShow after the upgrade ($node2Path)."
                    Set-Result -Tool 'node' -Status 'Failed' -Version $stillShow -Path $node2Path -Notes "Upgrade didn't take - uninstall Node.js in Settings > Apps, then re-run"
                }
            } else {
                Set-Result -Tool 'node' -Status 'Skipped' -Version $nvShow -Path $nodeCmd.Source -Notes "Would upgrade to the current LTS"
            }
        } elseif ($pathFixed) {
            Set-Result -Tool 'node' -Status 'PathFixed' -Version $nvShow -Path $nodeCmd.Source
        } else {
            Set-Result -Tool 'node' -Status 'AlreadyInstalled' -Version $nvShow -Path $nodeCmd.Source
        }

        # Always make sure npm's tools folder is on PATH (supabase/vercel land there)
        Add-NpmGlobalToPath
        return
    }

    if ($DiagnoseOnly) {
        Set-Result -Tool 'node' -Status 'Skipped' -Notes "Would install Node LTS via $($script:PackageManager)"
        return
    }

    Info "Installing Node.js LTS via $($script:PackageManager)..."
    if (-not (Invoke-PackageInstall -WingetId 'OpenJS.NodeJS.LTS' -ChocoId 'nodejs-lts')) {
        Fail "Install of Node failed via $($script:PackageManager) (exit code $LASTEXITCODE)"
        Set-Result -Tool 'node' -Status 'Failed' -Notes "$($script:PackageManager) exit $LASTEXITCODE"
        return
    }
    Refresh-Path
    $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    $nv = if ($nodeCmd) { Get-ToolVersion 'node' } else { $null }
    if ($nv) {
        OK "Node v$nv installed: $($nodeCmd.Source)"
        Set-Result -Tool 'node' -Status 'Installed' -Version "v$nv" -Path $nodeCmd.Source

        # npm's tools folder (supabase/vercel land there)
        Add-NpmGlobalToPath
    } else {
        Fail "Node install reported success but node.exe was not found or doesn't run"
        Set-Result -Tool 'node' -Status 'Failed' -Notes "Post-install check failed"
    }
}

if (Test-ToolWanted 'node') { Install-Node }

# ---------- Find and fix Git ----------
Step "Checking Git"
Refresh-Path

function Install-Git {
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    if ($gitCmd) {
        $gv = Get-ToolVersion 'git'
        if (-not $gv) {
            Fail "git is on PATH ($($gitCmd.Source)) but doesn't run."
            Set-Result -Tool 'git' -Status 'Failed' -Path $gitCmd.Source -Notes "git doesn't run - reinstall Git, then re-run"
            return
        }
        OK "git $gv  ($($gitCmd.Source))"
        Set-Result -Tool 'git' -Status 'AlreadyInstalled' -Version $gv -Path $gitCmd.Source
    } else {
        if ($DiagnoseOnly) {
            Warn "git not found. Would install via $($script:PackageManager)."
            Set-Result -Tool 'git' -Status 'Skipped' -Notes "Would install Git via $($script:PackageManager)"
            return
        }
        Info "Installing Git via $($script:PackageManager)..."
        if (-not (Invoke-PackageInstall -WingetId 'Git.Git' -ChocoId 'git')) {
            Fail "Install of Git failed via $($script:PackageManager) (exit code $LASTEXITCODE)"
            Set-Result -Tool 'git' -Status 'Failed' -Notes "$($script:PackageManager) exit $LASTEXITCODE"
            return
        }
        Refresh-Path
        $gitCmd = Get-Command git -ErrorAction SilentlyContinue
        $gv = if ($gitCmd) { Get-ToolVersion 'git' } else { $null }
        if ($gv) {
            OK "Git installed: $gv"
            Set-Result -Tool 'git' -Status 'Installed' -Version $gv -Path $gitCmd.Source
        } else {
            Fail "Git install reported success but git is not on PATH or doesn't run"
            Set-Result -Tool 'git' -Status 'Failed' -Notes "Post-install check failed"
            return
        }
    }

    # Check git user.name / user.email but don't prompt: students at install time
    # often don't have a GitHub account yet and shouldn't be forced to invent values
    # they'll later want to change. Surfaced as a "do this later" reminder instead.
    if (-not $DiagnoseOnly -and -not $MachineToolsOnly) {
        $existingName  = (& git config --global user.name 2>$null)
        $existingEmail = (& git config --global user.email 2>$null)
        if ([string]::IsNullOrWhiteSpace($existingName) -or [string]::IsNullOrWhiteSpace($existingEmail)) {
            Warn "git user.name / user.email not set - configure before your first commit (see end of run)."
        } else {
            OK "git user.name = $existingName"
            OK "git user.email = $existingEmail"
        }
    }
}

if (Test-ToolWanted 'git') { Install-Git }

# ---------- Find and install GitHub CLI ----------
Step "Checking GitHub CLI (gh)"
Refresh-Path

function Install-GitHubCLI {
    $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
    if ($ghCmd) {
        $ghv = Get-ToolVersion 'gh'
        if ($ghv) {
            OK "gh $ghv  ($($ghCmd.Source))"
            Set-Result -Tool 'gh' -Status 'AlreadyInstalled' -Version $ghv -Path $ghCmd.Source
        } else {
            Fail "gh is on PATH ($($ghCmd.Source)) but doesn't run."
            Set-Result -Tool 'gh' -Status 'Failed' -Path $ghCmd.Source -Notes "gh doesn't run - reinstall GitHub CLI, then re-run"
        }
        return
    }

    if ($DiagnoseOnly) {
        Warn "gh not found. Would install via $($script:PackageManager)."
        Set-Result -Tool 'gh' -Status 'Skipped' -Notes "Would install GitHub CLI via $($script:PackageManager)"
        return
    }

    Info "Installing GitHub CLI via $($script:PackageManager)..."
    if (-not (Invoke-PackageInstall -WingetId 'GitHub.cli' -ChocoId 'gh')) {
        Fail "Install of gh failed via $($script:PackageManager) (exit code $LASTEXITCODE)"
        Set-Result -Tool 'gh' -Status 'Failed' -Notes "$($script:PackageManager) exit $LASTEXITCODE"
        return
    }
    Refresh-Path
    $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
    $ghv = if ($ghCmd) { Get-ToolVersion 'gh' } else { $null }
    if ($ghv) {
        OK "GitHub CLI installed: $ghv"
        Set-Result -Tool 'gh' -Status 'Installed' -Version $ghv -Path $ghCmd.Source
    } else {
        Fail "gh install reported success but gh is not on PATH or doesn't run"
        Set-Result -Tool 'gh' -Status 'Failed' -Notes "Post-install check failed"
    }
}

if (Test-ToolWanted 'gh') { Install-GitHubCLI }

# ---------- Supabase CLI and Vercel CLI come from npm ----------
# Both install as a small starter plus a large program file made for this PC
# (about 150 MB, an "optional" npm package). If that file doesn't arrive - a
# download that drops on busy Wi-Fi, or antivirus removing it - npm still
# reports success and the command then fails (a student PC, Nov 2026). So
# check that the command really runs, and if not, remove it and install it
# once more.
function Install-NpmTool([string]$Package, [string]$Command) {
    for ($try = 1; $try -le 2; $try++) {
        if ($try -eq 1) {
            Info "Installing $Package via npm install -g $Package..."
        } else {
            Warn "$Command doesn't run yet - removing it and installing it once more..."
            & npm.cmd uninstall -g $Package | Out-Host
        }
        # No 2>&1: PS 5.1 wraps native stderr in ErrorRecord, making npm warnings look
        # like fatal PowerShell errors. Stderr still prints to console without it.
        & npm.cmd install -g $Package | Out-Host
        $code = $LASTEXITCODE
        Add-NpmGlobalToPath
        Refresh-Path
        if ($code -ne 0) {
            Fail "npm install -g $Package failed (exit code $code)"
        } elseif ((Get-Command $Command -ErrorAction SilentlyContinue) -and (Get-ToolVersion $Command)) {
            return $true
        } else {
            Fail "npm says $Package is installed, but '$Command' doesn't run."
            Show-ToolOutput $Command
        }
    }
    return $false
}

# ---------- Find and install Supabase CLI ----------
# (Personal to the student's account, so not in the Administrator window.)
if (-not $MachineToolsOnly) { Step "Checking Supabase CLI" }
Refresh-Path

# Supabase's own Windows download - the same file "scoop install supabase"
# uses - straight from Supabase's releases on GitHub, checked against the
# checksums Supabase publishes with it. The backup when npm's copy won't run.
$script:SupabaseDir = Join-Path $env:LOCALAPPDATA 'Programs\Supabase'
function Install-SupabaseDirect {
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } else { 'amd64' }
    $file = "supabase_windows_$arch.tar.gz"
    $base = 'https://github.com/supabase/cli/releases/latest/download'
    $tar  = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (-not (Test-Path $tar)) {
        Fail "Can't unpack Supabase's download: this Windows has no tar.exe (Windows 10 version 1803 or newer has it)."
        return $false
    }
    $work = Join-Path $env:TEMP ('supabase-download-' + [guid]::NewGuid().ToString('N'))
    $ProgressPreference = 'SilentlyContinue'   # PS 5.1 downloads crawl with the progress bar on
    try {
        New-Item -ItemType Directory -Path $work -Force | Out-Null
        $archive = Join-Path $work $file
        $sumsFile = Join-Path $work 'checksums.txt'
        Info "Downloading Supabase CLI straight from Supabase ($base/$file)..."
        Invoke-WebRequest -Uri "$base/$file" -OutFile $archive -UseBasicParsing
        Invoke-WebRequest -Uri "$base/checksums.txt" -OutFile $sumsFile -UseBasicParsing
        $hash = (Get-FileHash $archive -Algorithm SHA256).Hash
        if ((Get-Content $sumsFile -Raw) -notmatch "(?im)^$hash\s+\S*_windows_$arch\.tar\.gz\s*$") {
            Fail "Supabase's download doesn't match the checksum Supabase published - not installing it."
            return $false
        }
        & $tar -xzf $archive -C $work | Out-Host
        $exe = Get-ChildItem $work -Recurse -Filter 'supabase.exe' | Select-Object -First 1
        if (-not $exe) {
            Fail "Supabase's download didn't contain supabase.exe."
            return $false
        }
        New-Item -ItemType Directory -Path $script:SupabaseDir -Force | Out-Null
        Copy-Item $exe.FullName (Join-Path $script:SupabaseDir 'supabase.exe') -Force
    } catch {
        Fail "Could not download Supabase CLI: $($_.Exception.Message)"
        return $false
    } finally {
        Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    }
    Add-UserPathEntry $script:SupabaseDir | Out-Null
    Refresh-Path
    return [bool](Get-ToolVersion (Join-Path $script:SupabaseDir 'supabase.exe'))
}

function Install-SupabaseCLI {
    $sbCmd = Get-Command supabase -ErrorAction SilentlyContinue
    if (-not $sbCmd -and (Test-Path (Join-Path $script:SupabaseDir 'supabase.exe'))) {
        # Downloaded straight from Supabase by an earlier run - put it back on PATH.
        Add-UserPathEntry $script:SupabaseDir | Out-Null
        Refresh-Path
        $sbCmd = Get-Command supabase -ErrorAction SilentlyContinue
    }
    if ($sbCmd) {
        $sbv = Get-ToolVersion 'supabase'
        if ($sbv) {
            OK "supabase $sbv  ($($sbCmd.Source))"
            Set-Result -Tool 'supabase' -Status 'AlreadyInstalled' -Version $sbv -Path $sbCmd.Source
            return
        }
        Fail "supabase is on PATH ($($sbCmd.Source)) but doesn't run."
        Show-ToolOutput 'supabase'
        if ($DiagnoseOnly) {
            Set-Result -Tool 'supabase' -Status 'Failed' -Path $sbCmd.Source -Notes "Doesn't run - a full run reinstalls it"
            return
        }
        Info "Reinstalling it..."
    } elseif ($DiagnoseOnly) {
        Warn "supabase not found. Would download it straight from Supabase."
        Set-Result -Tool 'supabase' -Status 'Skipped' -Notes "Would install Supabase CLI (Supabase's own download)"
        return
    }

    # Supabase's own download comes first: one real supabase.exe in the
    # student's own folder. npm's copy is a small starter script plus a ~150 MB
    # program file that sometimes doesn't arrive, and in a PowerShell window
    # where "running scripts is disabled" the starter can't run at all (student
    # laptops, Dec 2026). npm stays as the backup.
    $hasNpm = [bool](Get-Command npm.cmd -ErrorAction SilentlyContinue)
    if ($sbCmd -and $hasNpm -and $sbCmd.Source -like "$(Get-NpmGlobalBin)\*") {
        # A broken npm copy would stay first on PATH and hide the working one.
        Info "Removing npm's copy of Supabase CLI..."
        & npm.cmd uninstall -g supabase | Out-Host
        Refresh-Path
    }
    $ok = Install-SupabaseDirect
    if ($ok) {
        # "supabase" must now find a copy that runs, not only the file itself.
        $ok = [bool]((Get-Command supabase -ErrorAction SilentlyContinue) -and (Get-ToolVersion 'supabase'))
    }
    if (-not $ok) {
        if ($hasNpm) {
            Warn "Supabase's own download didn't work - trying npm instead."
            $ok = Install-NpmTool -Package 'supabase' -Command 'supabase'
            if (-not $ok) {
                Info "Removing npm's copy of Supabase CLI..."
                & npm.cmd uninstall -g supabase | Out-Host
                Refresh-Path
            }
        } else {
            Warn "npm is not available either, so there is no second way to get Supabase CLI."
        }
    }

    $sbCmd = Get-Command supabase -ErrorAction SilentlyContinue
    $sbv = if ($ok -and $sbCmd) { Get-ToolVersion 'supabase' } else { $null }
    if ($sbv) {
        OK "Supabase CLI installed: $sbv  ($($sbCmd.Source))"
        Set-Result -Tool 'supabase' -Status 'Installed' -Version $sbv -Path $sbCmd.Source
    } else {
        Fail "Supabase CLI still doesn't run - see the messages above."
        Show-ToolOutput 'supabase'
        Set-Result -Tool 'supabase' -Status 'Failed' -Notes "Doesn't run after installing - see the messages above"
    }
}

# Supabase CLI v3 (Nov 2026) keeps its login in the Windows password vault
# (Credential Manager) through a helper it unpacks into the temp folder.
# Avast/AVG treat that like password theft and have removed Windows files
# (Version.dll) on student PCs, breaking Windows. SUPABASE_NO_KEYRING=1 is
# Supabase's own switch: the login goes to %USERPROFILE%\.supabase\access-token
# instead and the helper never loads. Set before Supabase runs at all.
function Set-SupabaseLoginStorage {
    if ([Environment]::GetEnvironmentVariable('SUPABASE_NO_KEYRING', 'User') -eq '1') {
        $env:SUPABASE_NO_KEYRING = '1'
        OK "Supabase login is saved in a file (antivirus-safe setting already on)"
        return
    }
    if ($DiagnoseOnly) {
        Warn "Supabase would save its login in the Windows password vault, which Avast/AVG can flag. Would switch it to a file (SUPABASE_NO_KEYRING=1)."
        return
    }
    try {
        [Environment]::SetEnvironmentVariable('SUPABASE_NO_KEYRING', '1', 'User')
        $env:SUPABASE_NO_KEYRING = '1'
        OK "Supabase login will be saved in a file, not the Windows password vault (SUPABASE_NO_KEYRING=1), so Avast/AVG don't flag it"
    } catch {
        Warn "Could not switch the Supabase login to a file: $($_.Exception.Message)"
    }
}

if (-not $MachineToolsOnly) {
    Set-SupabaseLoginStorage
    Install-SupabaseCLI
}

# ---------- Find and install Vercel CLI ----------
if (-not $MachineToolsOnly) { Step "Checking Vercel CLI" }
Refresh-Path

function Install-VercelCLI {
    $vcCmd = Get-Command vercel -ErrorAction SilentlyContinue
    if ($vcCmd) {
        $vcv = Get-ToolVersion 'vercel'
        if ($vcv) {
            OK "vercel $vcv  ($($vcCmd.Source))"
            Set-Result -Tool 'vercel' -Status 'AlreadyInstalled' -Version $vcv -Path $vcCmd.Source
            return
        }
        Fail "vercel is on PATH ($($vcCmd.Source)) but doesn't run."
        Show-ToolOutput 'vercel'
        if ($DiagnoseOnly) {
            Set-Result -Tool 'vercel' -Status 'Failed' -Path $vcCmd.Source -Notes "Doesn't run - a full run reinstalls it"
            return
        }
        Info "Reinstalling it..."
    } elseif ($DiagnoseOnly) {
        Warn "vercel not found. Would install via npm."
        Set-Result -Tool 'vercel' -Status 'Skipped' -Notes "Would install Vercel CLI via npm"
        return
    }

    if (-not (Get-Command npm.cmd -ErrorAction SilentlyContinue)) {
        Fail "npm not available - cannot install Vercel CLI. Make sure Node.js installed first."
        Set-Result -Tool 'vercel' -Status 'Failed' -Notes "npm not available"
        return
    }

    # When its program file is missing, Vercel's starter also downloads it by
    # itself the first time it runs, so the check after installing is a retry too.
    if (Install-NpmTool -Package 'vercel' -Command 'vercel') {
        $vcCmd = Get-Command vercel -ErrorAction SilentlyContinue
        $vcv = Get-ToolVersion 'vercel'
        OK "Vercel CLI installed: $vcv  ($($vcCmd.Source))"
        Set-Result -Tool 'vercel' -Status 'Installed' -Version $vcv -Path $vcCmd.Source
    } else {
        Fail "Vercel CLI still doesn't run - see the messages above."
        Set-Result -Tool 'vercel' -Status 'Failed' -Notes "Doesn't run after installing - see the messages above"
    }
}

if (-not $MachineToolsOnly) { Install-VercelCLI }

# ---------- Install Claude Code ----------
# Installed the way Anthropic recommends: winget (Anthropic.ClaudeCode), or on
# PCs without winget, Chocolatey (claude-code). npm is only a last resort -
# npm 12+ skips the setup step its Claude Code package needs. Anthropic's own
# install.ps1 is NOT run from inside this script: it ends with `exit`, which
# would close this whole script when run via Invoke-Expression.
if (-not $SkipClaudeCode -and -not $DiagnoseOnly -and (Test-ToolWanted 'claude')) {
    Step "Installing Claude Code"
    Refresh-Path

    $existing = Get-Command claude -ErrorAction SilentlyContinue
    if (-not $existing) {
        # Installed earlier (e.g. Anthropic's installer run by hand) but not on PATH?
        $known = $claudeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($known) {
            Add-UserPathEntry (Split-Path $known -Parent) | Out-Null
            Refresh-Path
            $existing = Get-Command claude -ErrorAction SilentlyContinue
        }
    }
    $cv = if ($existing) { Get-ToolVersion 'claude' } else { $null }

    if ($cv) {
        OK "Claude Code already installed: $cv  ($($existing.Source))"
        Set-Result -Tool 'claude' -Status 'AlreadyInstalled' -Version $cv -Path $existing.Source
    } else {
        if ($existing) {
            Warn "claude is on PATH ($($existing.Source)) but doesn't start - reinstalling it."
            # A broken npm copy would keep being found first, so remove it.
            if ($existing.Source -like "$env:APPDATA\npm\*" -and (Get-Command npm.cmd -ErrorAction SilentlyContinue)) {
                Info "Removing the broken npm copy of Claude Code..."
                & npm.cmd uninstall -g "@anthropic-ai/claude-code" | Out-Host
                Refresh-Path
            }
        }

        Info "Installing Claude Code via $($script:PackageManager)..."
        $installed = Invoke-PackageInstall -WingetId 'Anthropic.ClaudeCode' -ChocoId 'claude-code'
        if (-not $installed -and (Get-Command npm.cmd -ErrorAction SilentlyContinue)) {
            Warn "$($script:PackageManager) could not install Claude Code (exit code $LASTEXITCODE) - trying npm instead."
            & npm.cmd install -g "@anthropic-ai/claude-code" | Out-Host
            $installed = ($LASTEXITCODE -eq 0)
        }
        Refresh-Path

        $claudeCmd = Get-Command claude -ErrorAction SilentlyContinue
        if ($installed -and -not $claudeCmd) {
            # Not found yet - look where the installers put it and add that folder.
            $claudeFound = $claudeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
            if ($claudeFound) {
                Add-UserPathEntry (Split-Path $claudeFound -Parent) | Out-Null
                Refresh-Path
                $claudeCmd = Get-Command claude -ErrorAction SilentlyContinue
            }
        }

        $cv = if ($claudeCmd) { Get-ToolVersion 'claude' } else { $null }
        if ($cv) {
            OK "Claude Code installed: $cv  ($($claudeCmd.Source))"
            Set-Result -Tool 'claude' -Status 'Installed' -Version $cv -Path $claudeCmd.Source
        } elseif (-not $installed) {
            Fail "Could not install Claude Code."
            Show-ClaudeFixHint
            Set-Result -Tool 'claude' -Status 'Failed' -Notes "All install methods failed - see the fix printed above"
        } elseif ($claudeCmd) {
            Fail "Claude Code installed, but it doesn't start."
            Show-ClaudeFixHint
            Set-Result -Tool 'claude' -Status 'Failed' -Path $claudeCmd.Source -Notes "Installed, but doesn't start - see the fix printed above"
        } else {
            Fail "Claude Code install reported success, but claude was not found."
            Show-ClaudeFixHint
            Set-Result -Tool 'claude' -Status 'Failed' -Notes "Post-install search failed - see the fix printed above"
        }
    }
}

if (-not $script:results.Contains('claude')) {
    if ($SkipClaudeCode) {
        Set-Result -Tool 'claude' -Status 'Skipped' -Notes "Skipped via -SkipClaudeCode flag"
    } elseif ($DiagnoseOnly) {
        $existing = Get-Command claude -ErrorAction SilentlyContinue
        if ($existing) {
            $cv = Get-ToolVersion 'claude'
            if ($cv) {
                Set-Result -Tool 'claude' -Status 'AlreadyInstalled' -Version $cv -Path $existing.Source
            } else {
                Set-Result -Tool 'claude' -Status 'Failed' -Path $existing.Source -Notes "claude doesn't start - a normal run reinstalls it"
            }
        } else {
            Set-Result -Tool 'claude' -Status 'Skipped' -Notes "Would install via $($script:PackageManager)"
        }
    }
}

# The Administrator window's job ends here: the student's own window checks,
# signs in and reports.
if ($MachineToolsOnly) {
    Write-Host ""
    Say "  Done here. This window closes by itself; the first window carries on." Green
    if ($script:LogPath) { try { Stop-Transcript | Out-Null } catch { } }
    Start-Sleep -Seconds 3
    exit 0
}

# ---------- Final verification (renders $script:results) ----------
Step "Final verification"
Refresh-Path

# Re-verify every tool with --version one more time (catches PATH drift edge cases)
$reverify = @('python','node','npm','git','gh','supabase','vercel')
if (-not $SkipClaudeCode) { $reverify += 'claude' }

foreach ($tool in $reverify) {
    $cmd = Get-Command $tool -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -notmatch '\\WindowsApps\\') {
        $exe = if ($tool -eq 'npm') { 'npm.cmd' } else { $tool }
        $v = Get-ToolVersion $exe
        # Only update if we don't already have a richer entry
        if (-not $script:results.Contains($tool)) {
            if ($v) {
                Set-Result -Tool $tool -Status 'AlreadyInstalled' -Version $v -Path $cmd.Source
            } else {
                Set-Result -Tool $tool -Status 'Failed' -Path $cmd.Source -Notes "Found, but didn't report a version (broken install?)"
            }
        }
    } else {
        if (-not $script:results.Contains($tool)) {
            Set-Result -Tool $tool -Status 'Failed' -Notes "Not on PATH in this shell"
        }
    }
}

function Test-ToolOk([string]$Tool) {
    $r = $script:results[$Tool]
    return [bool]($r -and ($r.Status -in @('Installed', 'AlreadyInstalled', 'PathFixed')))
}

# ---------- Check again in a brand-new PowerShell window ----------
# This window was started with "-ExecutionPolicy Bypass", so every tool runs
# here even on a PC where "running scripts is disabled". A window the student
# opens later has no such pass - which is how a setup that said "all OK" still
# left students unable to run supabase or npm (Dec 2026). So try the
# script-started tools in a plain child PowerShell, without the pass.
# Returns 'ok', 'blocked' (the script setting stopped it) or 'failed'.
function Test-InPlainPowerShell([string]$Tool) {
    $savedPref = $env:PSExecutionPolicyPreference
    $env:PSExecutionPolicyPreference = $null
    $code = 98
    try {
        $global:LASTEXITCODE = 0
        $inner = "try { `$null = & $Tool --version 2>&1; exit `$LASTEXITCODE } catch [System.Management.Automation.PSSecurityException] { exit 97 } catch { exit 98 }"
        $null = '' | & powershell.exe -NoProfile -NonInteractive -Command $inner 2>&1
        $code = $LASTEXITCODE
    } catch {
        $code = 98
    } finally {
        $env:PSExecutionPolicyPreference = $savedPref
    }
    if ($code -eq 0)  { return 'ok' }
    if ($code -eq 97) { return 'blocked' }
    return 'failed'
}

# PowerShell picks npm's "<tool>.ps1" starter first, and that is the file the
# script setting blocks. The "<tool>.cmd" next to it does the same job and is
# never blocked - with the .ps1 gone, PowerShell uses the .cmd. Only possible
# in the student's own folders (npm's own starters in Program Files stay).
function Remove-BlockedStarter([string]$Tool) {
    $cmd = Get-Command $Tool -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd -or $cmd.Source -notlike '*.ps1') { return $false }
    $sibling = [IO.Path]::ChangeExtension($cmd.Source, '.cmd')
    if (-not (Test-Path $sibling)) { return $false }
    try {
        Remove-Item -LiteralPath $cmd.Source -Force -ErrorAction Stop
        Info "Removed the blocked starter $($cmd.Source) - PowerShell now uses $(Split-Path $sibling -Leaf)"
        return $true
    } catch {
        return $false
    }
}

$script:PolicyBlocked = @()
if (-not $DiagnoseOnly) {
    Step "Checking the tools in a brand-new PowerShell window"
    Refresh-Path
    foreach ($tool in @('npm', 'npx', 'supabase', 'vercel', 'claude')) {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { continue }
        $state = Test-InPlainPowerShell $tool
        if ($state -eq 'blocked') {
            Warn "'$tool' is blocked in PowerShell on this PC (running scripts is disabled)."
            if (Remove-BlockedStarter $tool) { $state = Test-InPlainPowerShell $tool }
        }
        if ($state -eq 'ok') {
            OK "$tool runs in a new PowerShell window"
        } elseif ($state -eq 'blocked') {
            $script:PolicyBlocked += $tool
            Warn "'$tool' stays blocked in PowerShell (a setting this script can't change)."
            Info "It still works inside Claude. In PowerShell, type '$tool.cmd' instead of '$tool'."
        } else {
            Warn "'$tool' did not answer in a new PowerShell window."
        }
    }
}

# ---------- Check again the way Claude runs the tools (Git Bash) ----------
# On Windows, Claude runs every command through Git Bash, not PowerShell.
$script:GitBash = $null
$script:BashFailed = @()
if (-not $DiagnoseOnly) {
    Step "Checking the tools the way Claude runs them (Git Bash)"
    Refresh-Path
    $bashCandidates = @()
    $gitForBash = Get-Command git -ErrorAction SilentlyContinue
    if ($gitForBash) {
        # Next to git, where Claude looks: ...\Git\cmd\git.exe -> ...\Git\bin\bash.exe
        $bashCandidates += Join-Path (Split-Path (Split-Path $gitForBash.Source -Parent) -Parent) 'bin\bash.exe'
    }
    $bashCandidates += @(
        "$env:ProgramFiles\Git\bin\bash.exe",
        "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
        "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe"
    )
    $script:GitBash = $bashCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (-not $script:GitBash) {
        Warn "Git Bash was not found, so this check is skipped."
    } else {
        Info "Git Bash: $($script:GitBash)"
        foreach ($tool in $reverify) {
            if (-not (Test-ToolOk $tool)) { continue }
            $bashOut = @()
            $bashCode = 1
            try {
                $global:LASTEXITCODE = 0
                $bashOut = @('' | & $script:GitBash -lc "$tool --version" 2>&1 | ForEach-Object { "$_" })
                $bashCode = $LASTEXITCODE
            } catch {
                $bashOut = @("$($_.Exception.Message)")
            }
            $firstLine = "$($bashOut | Where-Object { $_ -match '\d+\.\d+' } | Select-Object -First 1)"
            if ($bashCode -eq 0 -and $firstLine) {
                OK "$tool  ($firstLine)"
            } else {
                Fail "$tool runs here, but not in Git Bash - so Claude can't use it."
                $bashOut | Select-Object -First 4 | ForEach-Object { Info "  $_" }
                $script:BashFailed += $tool
                $was = $script:results[$tool]
                Set-Result -Tool $tool -Status 'Failed' -Version $was.Version -Path $was.Path -Notes "Runs in PowerShell but not in Git Bash, which Claude uses"
            }
        }
    }
}

# Render the table
Write-Host ""
Say "  Tool        Status              Version                 Path" Cyan
Say "  ----------- ------------------- ----------------------- --------------------------------------------------" Cyan
$allGood = $true
foreach ($r in $script:results.Values) {
    $statusColor = switch ($r.Status) {
        'Installed'        { 'Green' }
        'AlreadyInstalled' { 'Green' }
        'PathFixed'        { 'Green' }
        'Skipped'          { 'Yellow' }
        'Failed'           { 'Red' }
        default            { 'Gray' }
    }
    if ($r.Status -eq 'Failed') { $allGood = $false }
    $verStr  = if ($r.Version) { $r.Version } else { '' }
    $pathStr = if ($r.Path)    { $r.Path }    else { '' }
    $line = "  {0,-11} {1,-19} {2,-23} {3}" -f $r.Tool, $r.Status, $verStr, $pathStr
    Write-Host $line -ForegroundColor $statusColor
    if ($r.Notes) {
        Write-Host "              note: $($r.Notes)" -ForegroundColor Gray
    }
}
Write-Host ""
if ($DiagnoseOnly) {
    Say "  Diagnose-only finished. Re-run WITHOUT -DiagnoseOnly to apply fixes." Yellow
} elseif ($allGood) {
    Say "  All tools are working in THIS PowerShell window." Green
} else {
    Say "  Some tools failed. See the table above." Yellow
}

# ---------- Sign in to GitHub, Supabase and Vercel ----------
# Done here, in this window, so the sign-ins land in the student's own account
# and Claude finds them afterwards. Each one opens the browser.
$script:SignedIn = [ordered]@{ gh = $false; supabase = $false; vercel = $false }

# Sign-ins need a person at a real window: not in a cloud test, not when the
# input is fed from a file, not with -NoSignIn.
$script:CanSignIn = -not ($NoSignIn -or $DiagnoseOnly -or $env:CI -or $env:GITHUB_ACTIONS)
if ($script:CanSignIn) {
    try {
        if (-not [Environment]::UserInteractive -or [Console]::IsInputRedirected) { $script:CanSignIn = $false }
    } catch {
        $script:CanSignIn = $false
    }
}

# Supabase and Vercel refuse their normal browser sign-in when they think an
# AI agent is running them - and a window opened by Claude carries Claude's
# markers. A person is sitting at this window, so take the markers off.
foreach ($marker in @('CLAUDECODE', 'CLAUDE_CODE', 'CLAUDE_CODE_ENTRYPOINT', 'AI_AGENT', 'CURSOR_AGENT', 'CURSOR_TRACE_ID')) {
    Remove-Item "Env:$marker" -ErrorAction SilentlyContinue
}

# Input comes from an empty pipe, so a tool can never stop to ask a question.
function Test-SignedIn([string]$Tool) {
    try {
        $global:LASTEXITCODE = 0
        switch ($Tool) {
            'gh'       { $null = '' | & gh auth status --hostname github.com 2>&1 }
            'supabase' { $null = '' | & supabase projects list 2>&1 }
            'vercel'   { $null = '' | & vercel whoami 2>&1 }
        }
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

# The status note says which sign-in the window is on, and how the earlier
# ones ended, so Claude can follow along without the student saying "done".
#   line 1:  sign-in github | sign-in supabase | sign-in vercel
#   later:   github: signed-in   (or: not-signed-in)
$script:SignInNotes = ''
function Get-SignInKey([string]$Tool) { if ($Tool -eq 'gh') { 'github' } else { $Tool } }
function Write-SignInStart([string]$Tool, [string]$Name) {
    $text = "sign-in $(Get-SignInKey $Tool)`r`nThe setup window is waiting for the student to sign in to $Name.`r`n$($script:SignInNotes)"
    Write-TextFile $script:StatusFile $text | Out-Null
}
function Add-SignInEnd([string]$Tool, [bool]$Done) {
    $state = if ($Done) { 'signed-in' } else { 'not-signed-in' }
    $script:SignInNotes += "$(Get-SignInKey $Tool): $state`r`n"
}

function Invoke-SignIn {
    param([string]$Tool, [string]$Name, [int]$Number, [string[]]$Lines, [scriptblock]$Login)
    if (-not (Test-ToolOk $Tool)) {
        Warn "$Name is not working yet, so its sign-in is skipped."
        Add-SignInEnd $Tool $false
        return
    }
    if (Test-SignedIn $Tool) {
        OK "Already signed in to $Name"
        $script:SignedIn[$Tool] = $true
        Add-SignInEnd $Tool $true
        return
    }
    if (-not $script:CanSignIn) {
        Warn "Not signed in to $Name yet."
        Add-SignInEnd $Tool $false
        return
    }
    Write-SignInStart $Tool $Name
    Write-Host ""
    Say "  ----- Sign-in $Number of 3: $Name -----" Cyan
    foreach ($l in $Lines) { Say "    $l" White }
    Write-Host ""
    try { & $Login } catch { Warn "The $Name sign-in stopped: $($_.Exception.Message)" }
    Write-Host ""
    if (Test-SignedIn $Tool) {
        OK "Signed in to $Name"
        $script:SignedIn[$Tool] = $true
        Add-SignInEnd $Tool $true
    } else {
        Add-SignInEnd $Tool $false
        Fail "The $Name sign-in did not finish."
        Info "No problem - it can be done again later by running this setup once more."
    }
}

# git needs a name and an email before the first save ("commit"). Take them
# from the GitHub account, so the student never types them. The email is
# GitHub's private "noreply" address for that account.
function Set-GitIdentityFromGitHub {
    if (-not (Test-ToolOk 'git')) { return }
    $name  = "$(& git config --global user.name 2>$null)".Trim()
    $email = "$(& git config --global user.email 2>$null)".Trim()
    if ($name -and $email) {
        OK "git already knows who you are: $name <$email>"
        return
    }
    $login = "$('' | & gh api user --jq .login 2>$null)".Trim()
    $id    = "$('' | & gh api user --jq .id 2>$null)".Trim()
    $full  = "$('' | & gh api user --jq .name 2>$null)".Trim()
    if (-not $login -or $id -notmatch '^\d+$') {
        Warn "Could not read your GitHub profile, so git's name and email are not set yet."
        return
    }
    if (-not $name) {
        if (-not $full -or $full -eq 'null') { $full = $login }
        & git config --global user.name $full
    }
    if (-not $email) {
        & git config --global user.email "${id}+${login}@users.noreply.github.com"
    }
    OK "git name and email set from your GitHub account ($login)"
}

if (-not $DiagnoseOnly) {
    Step "Signing in to GitHub, Supabase and Vercel"
    if ($script:CanSignIn) {
        Info "Three sign-ins, one after another. Each one opens your browser."
        Info "Use the GitHub account you made for the workshop."
    }

    Invoke-SignIn -Tool 'gh' -Name 'GitHub' -Number 1 -Lines @(
        "1. A browser page opens, and a code like AB12-CD34 appears below.",
        "2. Sign in to GitHub if it asks. Type the code into the page (or paste",
        "   it: it is already copied), click Continue, then Authorize.",
        "3. Come back to this window. It carries on by itself."
    ) -Login {
        $ghArgs = @('auth', 'login', '--hostname', 'github.com', '--git-protocol', 'https', '--web')
        if ("$('' | & gh auth login --help 2>&1)" -match '--clipboard') { $ghArgs += '--clipboard' }
        # GitHub's own questions ("Y/n", "Press Enter") are switched off, so the
        # student has nothing to answer here. With them off gh shows the code and
        # waits, but does not open the browser itself, so that is done here.
        try { Start-Process 'https://github.com/login/device' } catch { Info "Open this page in your browser: https://github.com/login/device" }
        $hadPromptSetting = Test-Path Env:GH_PROMPT_DISABLED
        $env:GH_PROMPT_DISABLED = '1'
        try { & gh @ghArgs } finally { if (-not $hadPromptSetting) { Remove-Item Env:GH_PROMPT_DISABLED -ErrorAction SilentlyContinue } }
    }
    if ($script:SignedIn['gh']) {
        # Let git use the GitHub sign-in, so saving to GitHub never asks for a password.
        $null = '' | & gh auth setup-git 2>&1
        Set-GitIdentityFromGitHub
    }

    Invoke-SignIn -Tool 'supabase' -Name 'Supabase' -Number 2 -Lines @(
        "1. Press Enter here when it asks. A browser page opens.",
        "2. Choose 'Continue with GitHub' and approve.",
        "3. The page shows a short code. Type it into THIS window, press Enter."
    ) -Login {
        & supabase login
    }

    Invoke-SignIn -Tool 'vercel' -Name 'Vercel' -Number 3 -Lines @(
        "1. A browser page opens (press Enter here if it asks).",
        "2. Choose 'Continue with GitHub' and approve.",
        "3. If the page shows a code, check it matches the one in this window."
    ) -Login {
        & vercel login
    }
}

# ---------- The result list ----------
# The same seven lines every time, so the team can read a picture of it at a
# glance. Students only send it when a line is not OK - the list itself does
# not tell them to send anything. The file uses check marks; this window
# uses [OK] / [X] because the classic Windows console can't draw them.
function Get-ResultRows {
    $rows = @()
    $rows += [PSCustomObject]@{ Label = 'Python';  Ok = (Test-ToolOk 'python'); Note = '' }
    $rows += [PSCustomObject]@{ Label = 'Node.js'; Ok = ((Test-ToolOk 'node') -and (Test-ToolOk 'npm')); Note = '' }
    # Git also needs a name and an email before the first save. The setup takes
    # them from the GitHub account, so without the GitHub sign-in the line says
    # nothing about them (the GitHub line already shows what is missing). Signed
    # in to GitHub and still not set is a real problem, so that one is marked.
    # Keep the notes short: a line must fit a phone screen (34 characters).
    if (-not (Test-ToolOk 'git')) {
        $rows += [PSCustomObject]@{ Label = 'Git'; Ok = $false; Note = '' }
    } else {
        $gitName  = "$(& git config --global user.name 2>$null)".Trim()
        $gitEmail = "$(& git config --global user.email 2>$null)".Trim()
        if ($gitName -and $gitEmail) {
            $rows += [PSCustomObject]@{ Label = 'Git'; Ok = $true; Note = 'name+email set' }
        } elseif ([bool]$script:SignedIn['gh']) {
            $rows += [PSCustomObject]@{ Label = 'Git'; Ok = $false; Note = 'no name+email' }
        } else {
            $rows += [PSCustomObject]@{ Label = 'Git'; Ok = $true; Note = '' }
        }
    }
    foreach ($pair in @(@('gh', 'GitHub'), @('supabase', 'Supabase'), @('vercel', 'Vercel'))) {
        $toolOk = Test-ToolOk $pair[0]
        $in = [bool]$script:SignedIn[$pair[0]]
        $note = if (-not $toolOk) { 'not working' } elseif ($in) { 'signed in' } else { 'not signed in' }
        $rows += [PSCustomObject]@{ Label = $pair[1]; Ok = ($toolOk -and $in); Note = $note }
    }
    if ($SkipClaudeCode) {
        $rows += [PSCustomObject]@{ Label = 'Claude Code'; Ok = $true; Note = 'skipped' }
    } else {
        $rows += [PSCustomObject]@{ Label = 'Claude Code'; Ok = (Test-ToolOk 'claude'); Note = '' }
    }
    foreach ($row in $rows) { if (-not $row.Ok -and -not $row.Note) { $row.Note = 'not working' } }
    return $rows
}

function Format-ResultList([string]$OkMark, [string]$NoMark) {
    $bar = '=' * 30
    $out = @($bar, ' VCA SETUP RESULT', $bar, ' Laptop: Windows')
    $n = 0
    foreach ($row in (Get-ResultRows)) {
        $n++
        $mark = if ($row.Ok) { $OkMark } else { $NoMark }
        $out += (" {0}. {1,-12} {2} {3}" -f $n, $row.Label, $mark, $row.Note).TrimEnd()
    }
    $out += $bar
    return $out
}

$resultOk = $true
foreach ($row in (Get-ResultRows)) { if (-not $row.Ok) { $resultOk = $false } }

if (-not $DiagnoseOnly) {
    Write-Host ""
    foreach ($l in (Format-ResultList '[OK]' '[X] ')) { Say "  $l" $(if ($resultOk) { 'Green' } else { 'White' }) }
    Write-Host ""

    # The file: check marks built from their numbers, to keep this script plain ASCII.
    $fileLines = Format-ResultList ([string][char]0x2705) ([string][char]0x274C)
    if (Write-TextFile $script:ResultFile (($fileLines -join "`r`n") + "`r`n")) {
        Info "Result saved: $($script:ResultFile)"
    }

    # The longer version, for whoever helps the student.
    $d = @()
    $d += "VCA SETUP DETAILS  (for the workshop team)"
    $d += "Finished : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    try { $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop; $d += "Windows  : $($os.Caption) $($os.Version)" } catch { }
    $d += "Account  : $($script:Me.Name)   (window run as administrator: $($script:IsElevated))"
    $d += "PowerShell script setting, as a new window sees it:"
    $savedPref = $env:PSExecutionPolicyPreference
    $env:PSExecutionPolicyPreference = $null
    try {
        $d += @('' | & powershell.exe -NoProfile -NonInteractive -Command "Get-ExecutionPolicy -List | ForEach-Object { '  {0,-14} {1}' -f `$_.Scope, `$_.ExecutionPolicy }" 2>&1 | ForEach-Object { "$_" })
    } catch { }
    $env:PSExecutionPolicyPreference = $savedPref
    if ($script:PolicyBlocked.Count -gt 0) { $d += "Blocked in PowerShell (use the .cmd name there; fine inside Claude): $($script:PolicyBlocked -join ', ')" }
    $d += "Git Bash : $(if ($script:GitBash) { $script:GitBash } else { 'not found' })"
    if ($script:BashFailed.Count -gt 0) { $d += "Not working in Git Bash: $($script:BashFailed -join ', ')" }
    $d += ""
    $d += "{0,-10} {1,-17} {2,-14} {3}" -f 'Tool', 'Status', 'Version', 'Path'
    foreach ($r in $script:results.Values) {
        $d += "{0,-10} {1,-17} {2,-14} {3}" -f $r.Tool, $r.Status, $r.Version, $r.Path
        if ($r.Notes) { $d += "           note: $($r.Notes)" }
    }
    $d += ""
    $d += "Signed in: GitHub=$($script:SignedIn['gh'])  Supabase=$($script:SignedIn['supabase'])  Vercel=$($script:SignedIn['vercel'])"
    if (-not $script:CanSignIn) { $d += "(Sign-ins were not offered in this run: no person at the window, or -NoSignIn.)" }
    $d += "Full log : $($script:LogPath)"
    Write-TextFile $script:DetailsFile (($d -join "`r`n") + "`r`n") | Out-Null
    Write-TextFile $script:StatusFile "finished`r`nfinished: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`r`n" | Out-Null
}

Say "=================================================================" Cyan
if ($DiagnoseOnly) {
    Say "  Nothing was changed (diagnose only)." Yellow
} else {
    if ($resultOk) {
        Say "  Everything is ready. There is nothing to send to the VCA team." Green
    } else {
        Say "  Some lines need attention - the ones marked [X]." Yellow
        Say "  You don't need to fix them yourself. Send a picture of the list" Yellow
        Say "  above to the VCA team on WhatsApp, and we will help you." Yellow
        if (-not $script:CanSignIn -and $allGood) {
            Say "  (To sign in, run this setup again in a normal window.)" Gray
        }
    }
    Write-Host ""
    Say "  WHAT NOW" White
    Say "    1. Go back to Claude - it shows you this result." White
    Say "    2. Then close Claude completely and open it again," White
    Say "       so it can see the new tools." White
    if (-not $allGood -and $script:LogPath) {
        Write-Host ""
        Say "  For the team - the full log:" Gray
        Say "      $($script:LogPath)" Gray
    }
}
$elapsed = (Get-Date) - $script:StartTime
Say ("  Total time: {0} min {1:D2} sec" -f [int]$elapsed.TotalMinutes, $elapsed.Seconds) Gray
if (-not $DiagnoseOnly) { Say "  PATH backups: $backupDir" Gray }
Say "=================================================================" Cyan
Write-Host ""

# --- Stop transcript ---
if ($script:LogPath) {
    try { Stop-Transcript | Out-Null } catch { }
    Write-Host "Session log: $($script:LogPath)" -ForegroundColor Gray
}
