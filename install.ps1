#Requires -Version 7
# ============================================================================
# MiniMax Usage Plugin — Windows installer (PowerShell 7+)
# Copies plugin files to %USERPROFILE%\.claude\plugins\minimax-usage\
# Patches %USERPROFILE%\.claude\settings.json (statusLine + slash command)
# ============================================================================
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$PluginName  = 'minimax-usage'
$SrcDir      = $PSScriptRoot
$DestDir     = Join-Path $env:USERPROFILE ".claude\plugins\$PluginName"
$CmdDir      = Join-Path $env:USERPROFILE '.claude\commands'
$SettingsFile = Join-Path $env:USERPROFILE '.claude\settings.json'

Write-Host "📦 Installing $PluginName → $DestDir"

# ── 1. Copy plugin files ──────────────────────────────────────────────────────
New-Item -ItemType Directory -Force -Path (Join-Path $DestDir 'scripts')  | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $DestDir 'commands') | Out-Null
New-Item -ItemType Directory -Force -Path $CmdDir | Out-Null

Copy-Item (Join-Path $SrcDir 'scripts\usage.ps1')          (Join-Path $DestDir 'scripts\usage.ps1')  -Force
Copy-Item (Join-Path $SrcDir 'scripts\usage.sh')           (Join-Path $DestDir 'scripts\usage.sh')   -Force
Copy-Item (Join-Path $SrcDir 'commands\minimax-usage.md')  (Join-Path $DestDir 'commands\minimax-usage.md') -Force

# ── 2. Expose slash command to Claude Code ────────────────────────────────────
Copy-Item (Join-Path $SrcDir 'commands\minimax-usage.md')  (Join-Path $CmdDir 'minimax-usage.md') -Force

# ── 3. Patch settings.json ────────────────────────────────────────────────────
$UsageScript = Join-Path $DestDir 'scripts\usage.ps1'

if (Test-Path $SettingsFile) {
    $Settings = Get-Content $SettingsFile -Raw | ConvertFrom-Json -AsHashtable
} else {
    New-Item -ItemType Directory -Force -Path (Split-Path $SettingsFile) | Out-Null
    $Settings = @{}
}

# statusLine
$Settings['statusLine'] = @{
    type    = 'command'
    command = "pwsh -NoProfile -NonInteractive -File `"$UsageScript`" -Statusline"
}

# enabledPlugins — must be a record (hashtable), not an array
$ep = $Settings['enabledPlugins']
if ($ep -is [hashtable]) {
    $ep[$PluginName] = $true
} else {
    $newEp = @{}
    if ($ep -is [array]) {
        foreach ($item in $ep) {
            if ($item -is [hashtable]) { foreach ($k in $item.Keys) { $newEp[$k] = $item[$k] } }
            elseif ($item -is [string] -and $item) { $newEp[$item] = $true }
        }
    }
    $newEp[$PluginName] = $true
    $Settings['enabledPlugins'] = $newEp
}

$Settings | ConvertTo-Json -Depth 10 |
    Set-Content $SettingsFile -Encoding UTF8NoBOM

Write-Host '✓ settings.json updated'

# ── 4. Optional: detect WSL / Git Bash ────────────────────────────────────────
$HasWsl     = $null -ne (Get-Command wsl     -ErrorAction SilentlyContinue)
$HasGitBash = Test-Path 'C:\Program Files\Git\bin\bash.exe'

Write-Host ''
Write-Host '✅ Done!'
Write-Host ''
Write-Host 'Installed:'
Write-Host "  statusline:    $UsageScript -Statusline"
Write-Host "  slash command: /minimax-usage  (→ $CmdDir\minimax-usage.md)"

if ($HasWsl -or $HasGitBash) {
    Write-Host ''
    Write-Host '💡 Bash alternative detected:'
    if ($HasWsl) {
        $BashScript = (Join-Path $DestDir 'scripts\usage.sh') -replace '\\', '/' -replace 'C:/', '/mnt/c/'
        Write-Host "   WSL available — you can also use: wsl bash `"$BashScript`" --statusline"
    }
    if ($HasGitBash) {
        Write-Host "   Git Bash available — you can also use: `"C:\Program Files\Git\bin\bash.exe`" `"$($DestDir)\scripts\usage.sh`" --statusline"
    }
}

Write-Host ''
Write-Host 'Test it:'
Write-Host "  pwsh -NoProfile -File `"$UsageScript`""
Write-Host ''
Write-Host 'Restart Claude Code to pick up the statusline.'
