#Requires -Version 7
# ============================================================================
# MiniMax Usage — Claude Code Plugin (PowerShell / Windows)
# Shows MiniMax quota (5h / weekly) + token stats from Claude Code JSONL logs
#
# Usage:
#   statusLine  →  pwsh -NoProfile -File usage.ps1 -Statusline
#   slash cmd   →  pwsh -NoProfile -File usage.ps1
#   direct      →  .\usage.ps1
#
# Deps: PowerShell 7+  (curl & JSON built-in, no extra tools needed)
# Token: $env:ANTHROPIC_AUTH_TOKEN  or  $env:MINIMAX_API_KEY
# ============================================================================
param(
    [Alias('s')]
    [switch]$Statusline
)

# Force UTF-8 output so Unicode block chars and Cyrillic render correctly
# in Claude Code's TUI (which reads process stdout as UTF-8).
$OutputEncoding                      = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding           = [System.Text.Encoding]::UTF8
[Console]::InputEncoding            = [System.Text.Encoding]::UTF8

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── Colors ────────────────────────────────────────────────────────────────────
$ESC = [char]27
if ($env:NO_COLOR -eq '1') {
    $R = $B = $D = $RED = $YEL = $GRN = $CYN = $MAG = ''
} else {
    $R   = "$ESC[0m"
    $B   = "$ESC[1m"
    $D   = "$ESC[2m"
    $RED = "$ESC[31m"
    $YEL = "$ESC[33m"
    $GRN = "$ESC[32m"
    $CYN = "$ESC[36m"
    $MAG = "$ESC[35m"
}

# ── Config ────────────────────────────────────────────────────────────────────
$ApiBase     = if ($env:MINIMAX_API_BASE)  { $env:MINIMAX_API_BASE } else { 'https://api.minimax.io' }
$Endpoint    = "$ApiBase/v1/token_plan/remains"
$TimeoutSec  = if ($env:CURL_TIMEOUT)      { [int]$env:CURL_TIMEOUT } else { 5 }
$BarWidth    = 20
$ProjectsDir = if ($env:CLAUDE_PROJECTS_DIR) { $env:CLAUDE_PROJECTS_DIR }
               else { Join-Path $env:USERPROFILE '.claude\projects' }

# ── Auth ──────────────────────────────────────────────────────────────────────
$Token = $env:ANTHROPIC_AUTH_TOKEN
if (-not $Token) { $Token = $env:MINIMAX_API_KEY }
if (-not $Token) {
    Write-Error "✗ Token not set. Set ANTHROPIC_AUTH_TOKEN or MINIMAX_API_KEY"
    exit 1
}

# ── Progress bar ──────────────────────────────────────────────────────────────
function Get-Bar {
    param([int]$Pct, [int]$Width = $BarWidth)
    $Used = [Math]::Max(0, [Math]::Min(100, 100 - $Pct))
    $Filled = [int][Math]::Floor($Used * $Width / 100)
    $Empty  = $Width - $Filled
    $Color  = if ($Used -ge 80) { $RED } elseif ($Used -ge 50) { $YEL } else { $GRN }
    "$Color$('▰' * $Filled)$D$('▱' * $Empty)$R"
}

# ── Time formatter ─────────────────────────────────────────────────────────────
function Format-Ms {
    param([long]$Ms)
    if ($Ms -le 0) { return "${D}—${R}" }
    $TotalSec = [long]($Ms / 1000)
    $H = [int]($TotalSec / 3600)
    $M = [int](($TotalSec % 3600) / 60)
    if ($H -gt 0) { "${CYN}${H}h ${M}m${R}" }
    elseif ($M -gt 0) { "${CYN}${M}m${R}" }
    else { "${CYN}<1m${R}" }
}

# ── Number formatters ─────────────────────────────────────────────────────────
function Format-Num ([long]$N) { $N.ToString('N0') }

function Format-K ([long]$N) {
    if     ($N -ge 1000000) { '{0:F1}M' -f ($N / 1000000) }
    elseif ($N -ge 1000)    { '{0:F1}K' -f ($N / 1000) }
    else                    { "$N" }
}

# ── MiniMax API ───────────────────────────────────────────────────────────────
try {
    $Headers = @{ Authorization = "Bearer $Token" }
    $Resp = Invoke-RestMethod -Uri $Endpoint -Headers $Headers `
        -TimeoutSec $TimeoutSec -Method Get
} catch {
    Write-Error "✗ API call failed: $_"
    exit 1
}

if ($Resp.base_resp.status_code -ne 0) {
    Write-Error "✗ API error: $($Resp.base_resp.status_msg)"
    exit 1
}

$Active = @($Resp.model_remains | Where-Object { $_.current_interval_status -eq 1 })

# ── JSONL token stats ─────────────────────────────────────────────────────────
$Now        = [DateTimeOffset]::UtcNow
$TodayStart = [DateTimeOffset]::new($Now.Year, $Now.Month, $Now.Day, 0, 0, 0, [TimeSpan]::Zero)
$WeekStart  = $TodayStart.AddDays(-7)
$MonthStart = [DateTimeOffset]::new($Now.Year, $Now.Month, 1, 0, 0, 0, [TimeSpan]::Zero)

$T = @{
    S = @{ In = 0L; Out = 0L }
    D = @{ In = 0L; Out = 0L }
    W = @{ In = 0L; Out = 0L }
    M = @{ In = 0L; Out = 0L }
}

$JsonlFiles = @(Get-ChildItem -Path $ProjectsDir -Filter '*.jsonl' -Recurse -ErrorAction SilentlyContinue)
if ($JsonlFiles.Count -gt 0) {
    $SessionFile = ($JsonlFiles | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName

    foreach ($File in $JsonlFiles) {
        $IsSess = $File.FullName -eq $SessionFile
        try {
            Get-Content $File.FullName -Encoding UTF8 -ErrorAction SilentlyContinue |
            ForEach-Object {
                $Line = $_.Trim()
                if (-not $Line) { return }
                try { $E = $Line | ConvertFrom-Json -ErrorAction Stop } catch { return }

                if ($E.type -ne 'assistant' -and $E.role -ne 'assistant') { return }

                $U = if ($E.message -and $E.message.usage) { $E.message.usage }
                     elseif ($E.usage) { $E.usage }
                     else { $null }
                if (-not $U) { return }

                $Inp  = [long]([double]($U.input_tokens ?? 0))
                $Inp += [long]([double]($U.cache_read_input_tokens ?? 0))
                $Inp += [long]([double]($U.cache_creation_input_tokens ?? 0))
                $Out  = [long]([double]($U.output_tokens ?? 0))

                if ($IsSess) { $T.S.In += $Inp; $T.S.Out += $Out }

                try {
                    $Ts = [DateTimeOffset]::Parse($E.timestamp)
                    if ($Ts -ge $TodayStart) { $T.D.In += $Inp; $T.D.Out += $Out }
                    if ($Ts -ge $WeekStart)  { $T.W.In += $Inp; $T.W.Out += $Out }
                    if ($Ts -ge $MonthStart) { $T.M.In += $Inp; $T.M.Out += $Out }
                } catch {}
            }
        } catch {}
    }
}

# ════════════════════════════════════════════════════════════════════════════════
# STATUSLINE — compact one-liner
# ════════════════════════════════════════════════════════════════════════════════
if ($Statusline) {
    if ($Active.Count -eq 0) {
        Write-Output '[MiniMax] no active plan'
        exit 0
    }
    $Row    = $Active[0]
    $U5     = 100 - $Row.current_interval_remaining_percent
    $UW     = 100 - $Row.current_weekly_remaining_percent
    $DTotal = $T.D.In + $T.D.Out
    $DK     = Format-K $DTotal
    $Bar5   = Get-Bar $Row.current_interval_remaining_percent 10
    # Use ASCII prefix — emoji (multi-byte) can render as '?' in some Windows
    # terminal/font configurations; the progress bar chars are BMP and safe.
    Write-Output "[MM] 5h $Bar5 ${U5}%  wk ${UW}%  tok $DK today"
    exit 0
}

# ════════════════════════════════════════════════════════════════════════════════
# FULL DISPLAY
# ════════════════════════════════════════════════════════════════════════════════
Write-Host ''
Write-Host "${B}${MAG}╔══════════════════════════════════════════════════════════╗${R}"
Write-Host "${B}${MAG}║${R}  🤖 ${B}MiniMax Token Plan${R}  ${D}·${R}  ${D}Claude Code${R}             ${B}${MAG}║${R}"
Write-Host "${B}${MAG}╚══════════════════════════════════════════════════════════╝${R}"
Write-Host ''

# ── Quota ─────────────────────────────────────────────────────────────────────
Write-Host "${B}📊 Quota${R}"
Write-Host ''

if ($Active.Count -eq 0) {
    Write-Host "  ${YEL}⚠  No active 5h plan found. All records:${R}"
    $Resp.model_remains | ForEach-Object {
        Write-Host "  • $($_.model_name) [status=$($_.current_interval_status)]  5h:$($_.current_interval_remaining_percent)%  week:$($_.current_weekly_remaining_percent)%"
    }
    Write-Host ''
} else {
    foreach ($Row in $Active) {
        $R5   = $Row.current_interval_remaining_percent
        $RW   = $Row.current_weekly_remaining_percent
        $U5   = 100 - $R5
        $UW   = 100 - $RW
        $T5Ms = [long]$Row.remains_time
        $TwMs = [long]$Row.weekly_remains_time

        Write-Host "  ${B}$($Row.model_name)${R}"
        $B5 = Get-Bar $R5; $FT5 = Format-Ms $T5Ms
        Write-Host ("  ${D}⏱  5h limit   ${R}{0}  ${B}{1,3}%${R} used  ${D}left${R} {2}" -f $B5, $U5, $FT5)
        $BW = Get-Bar $RW; $FTW = Format-Ms $TwMs
        Write-Host ("  ${D}📅 weekly     ${R}{0}  ${B}{1,3}%${R} used  ${D}left${R} {2}" -f $BW, $UW, $FTW)
        Write-Host ''
    }
}

# ── Token Usage ───────────────────────────────────────────────────────────────
Write-Host "${B}💬 Token Usage${R}"
Write-Host ''

$Fmt = '  {0,-14}  {1,14}  {2,14}  {3,14}'
Write-Host ($Fmt -f '', "${D}Input${R}", "${D}Output${R}", "${D}Total${R}")
Write-Host ($Fmt -f ('─' * 14), ('─' * 14), ('─' * 14), ('─' * 14))

function Write-TokenRow([string]$Label, [long]$In, [long]$Out) {
    $Total = $In + $Out
    Write-Host ($Fmt -f $Label, (Format-Num $In), (Format-Num $Out), (Format-Num $Total))
}

Write-TokenRow 'Session'    $T.S.In $T.S.Out
Write-TokenRow 'Today'      $T.D.In $T.D.Out
Write-TokenRow 'This week'  $T.W.In $T.W.Out
Write-TokenRow 'This month' $T.M.In $T.M.Out

Write-Host ''
Write-Host "  ${D}quota:   $Endpoint${R}"
Write-Host "  ${D}tokens:  $env:USERPROFILE\.claude\projects\**\*.jsonl${R}"
Write-Host ''
