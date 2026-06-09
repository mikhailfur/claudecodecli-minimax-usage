#!/usr/bin/env bash
# ============================================================================
# MiniMax Usage — Claude Code Plugin
# Shows MiniMax quota (5h / weekly) + token stats from Claude Code JSONL logs
#
# Usage:
#   statusLine  →  pass --statusline / -s  (compact single line)
#   slash cmd   →  run directly  (full display)
#   direct      →  bash scripts/usage.sh
#
# Deps: curl, jq, python3
# Token: $ANTHROPIC_AUTH_TOKEN  or  $MINIMAX_API_KEY
# ============================================================================
set -euo pipefail

# ── Args ─────────────────────────────────────────────────────────────────────
STATUSLINE=0
for arg in "$@"; do
  [[ "$arg" == "--statusline" || "$arg" == "-s" ]] && STATUSLINE=1
done

# ── Config ────────────────────────────────────────────────────────────────────
API_BASE="${MINIMAX_API_BASE:-https://api.minimax.io}"
ENDPOINT="${API_BASE}/v1/token_plan/remains"
TIMEOUT="${CURL_TIMEOUT:-5}"
BAR_WIDTH=20
PROJECTS_DIR="${CLAUDE_PROJECTS_DIR:-${HOME}/.claude/projects}"

# ── Colors ────────────────────────────────────────────────────────────────────
# Always enable ANSI — statusLine runs inside Claude Code TUI which renders them.
# Direct pipe without TTY (e.g. grep | ...) will pass through raw codes, which
# is acceptable for this tool. Override with NO_COLOR=1 to disable.
if [[ "${NO_COLOR:-}" == "1" ]]; then
  C_RESET=""; C_BOLD=""; C_DIM=""
  C_RED=""; C_YELLOW=""; C_GREEN=""
  C_CYAN=""; C_MAGENTA=""; C_WHITE=""
else
  C_RESET=$'\033[0m';  C_BOLD=$'\033[1m';    C_DIM=$'\033[2m'
  C_RED=$'\033[31m';   C_YELLOW=$'\033[33m'; C_GREEN=$'\033[32m'
  C_CYAN=$'\033[36m';  C_MAGENTA=$'\033[35m'; C_WHITE=$'\033[97m'
fi

# ── Utils ─────────────────────────────────────────────────────────────────────
die()  { printf '%b\n' "${C_RED}✗${C_RESET} $*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

have curl   || die "curl not found — install curl"
have jq     || die "jq not found — brew install jq / apt install jq / choco install jq"
have python3 || die "python3 not found — install Python 3"

TOKEN="${ANTHROPIC_AUTH_TOKEN:-${MINIMAX_API_KEY:-}}"
[[ -n "${TOKEN}" ]] || die "Token not set. Export ANTHROPIC_AUTH_TOKEN or MINIMAX_API_KEY"

# ── MiniMax API ───────────────────────────────────────────────────────────────
RESP="$(curl -sS --max-time "${TIMEOUT}" \
  -H "Authorization: Bearer ${TOKEN}" \
  "${ENDPOINT}")" || die "curl failed"

echo "${RESP}" | jq -e . >/dev/null 2>&1 || die "API returned non-JSON: ${RESP}"

STATUS_CODE="$(echo "${RESP}" | jq -r '.base_resp.status_code // -1')"
[[ "${STATUS_CODE}" == "0" ]] || die "API error: $(echo "${RESP}" | jq -r '.base_resp.status_msg')"

ACTIVE="$(echo "${RESP}" | jq -c '[.model_remains[] | select(.current_interval_status == 1)]')"
ACTIVE_COUNT="$(echo "${ACTIVE}" | jq 'length')"

# ── Progress bar ──────────────────────────────────────────────────────────────
bar() {
  local pct="$1" width="${2:-${BAR_WIDTH}}"
  local used=$((100 - pct))
  [[ ${used} -lt 0 ]]   && used=0
  [[ ${used} -gt 100 ]] && used=100
  local filled=$(( used * width / 100 ))
  local empty=$(( width - filled ))
  local color
  if   [[ ${used} -ge 80 ]]; then color="${C_RED}"
  elif [[ ${used} -ge 50 ]]; then color="${C_YELLOW}"
  else                            color="${C_GREEN}"
  fi
  local bf="" be=""
  [[ ${filled} -gt 0 ]] && bf="$(printf '▰%.0s' $(seq 1 ${filled}))"
  [[ ${empty}  -gt 0 ]] && be="$(printf '▱%.0s' $(seq 1 ${empty}))"
  printf '%s%s%s%s%s' "${color}" "${bf}" "${C_DIM}" "${be}" "${C_RESET}"
}

# ── Time formatter ─────────────────────────────────────────────────────────────
fmt_time() {
  local ms="$1"
  [[ "${ms}" -le 0 ]] && { printf '%b' "${C_DIM}—${C_RESET}"; return; }
  local s=$(( ms / 1000 )) h m
  h=$(( s / 3600 )); m=$(( (s % 3600) / 60 ))
  if   [[ ${h} -gt 0 ]]; then printf '%b' "${C_CYAN}${h}h ${m}m${C_RESET}"
  elif [[ ${m} -gt 0 ]]; then printf '%b' "${C_CYAN}${m}m${C_RESET}"
  else                       printf '%b' "${C_CYAN}<1m${C_RESET}"
  fi
}

# ── JSONL token stats ─────────────────────────────────────────────────────────
STATS="$(python3 - "${PROJECTS_DIR}" << 'PYEOF'
import json, os, glob, sys
from datetime import datetime, timezone, timedelta

projects_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.claude/projects")
now         = datetime.now(timezone.utc)
today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)
week_start  = today_start - timedelta(days=7)
month_start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)

t = {'s': [0, 0], 'd': [0, 0], 'w': [0, 0], 'm': [0, 0]}

files = glob.glob(os.path.join(projects_dir, "**", "*.jsonl"), recursive=True)
if not files:
    print("0 0 0 0 0 0 0 0")
    sys.exit(0)

session_file = max(files, key=os.path.getmtime)

for path in files:
    is_sess = (path == session_file)
    try:
        with open(path, 'r', encoding='utf-8', errors='ignore') as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    e = json.loads(line)
                except Exception:
                    continue
                if e.get('type') != 'assistant' and e.get('role') != 'assistant':
                    continue
                u = (e.get('message') or {}).get('usage') or e.get('usage') or {}
                if not u:
                    continue
                inp = int(u.get('input_tokens', 0) or 0)
                inp += int(u.get('cache_read_input_tokens', 0) or 0)
                inp += int(u.get('cache_creation_input_tokens', 0) or 0)
                out = int(u.get('output_tokens', 0) or 0)
                if is_sess:
                    t['s'][0] += inp; t['s'][1] += out
                ts_raw = e.get('timestamp', '')
                try:
                    ts = datetime.fromisoformat(ts_raw.replace('Z', '+00:00'))
                    if ts >= today_start: t['d'][0] += inp; t['d'][1] += out
                    if ts >= week_start:  t['w'][0] += inp; t['w'][1] += out
                    if ts >= month_start: t['m'][0] += inp; t['m'][1] += out
                except Exception:
                    pass
    except Exception:
        continue

print(f"{t['s'][0]} {t['s'][1]} {t['d'][0]} {t['d'][1]} {t['w'][0]} {t['w'][1]} {t['m'][0]} {t['m'][1]}")
PYEOF
)"

read -r S_IN S_OUT D_IN D_OUT W_IN W_OUT M_IN M_OUT <<< "${STATS}"

# ── Number formatter (comma thousands) ────────────────────────────────────────
fmt_num() { python3 -c "print(f'{int(\"$1\"):,}')"; }

# ── Compact K/M suffix ─────────────────────────────────────────────────────────
fmt_k() {
  python3 -c "
v=int('$1')
if v >= 1_000_000: print(f'{v/1_000_000:.1f}M')
elif v >= 1_000:   print(f'{v/1_000:.1f}K')
else:              print(str(v))
"
}

# ════════════════════════════════════════════════════════════════════════════════
# STATUSLINE — compact one-liner
# ════════════════════════════════════════════════════════════════════════════════
if [[ "${STATUSLINE}" -eq 1 ]]; then
  if [[ "${ACTIVE_COUNT}" -eq 0 ]]; then
    printf '[MiniMax] no active plan\n'
    exit 0
  fi
  ROW="$(echo "${ACTIVE}" | jq -c '.[0]')"
  R5="$(echo "${ROW}" | jq -r '.current_interval_remaining_percent')"
  RW="$(echo "${ROW}" | jq -r '.current_weekly_remaining_percent')"
  U5=$(( 100 - R5 )); UW=$(( 100 - RW ))
  D_TOTAL=$(( D_IN + D_OUT ))
  D_K="$(fmt_k "${D_TOTAL}")"
  BAR5="$(bar "${R5}" 10)"
  # ASCII-safe prefix — emoji can render as '?' depending on terminal/font
  printf '[MM] 5h %s %d%%  wk %d%%  tok %s today\n' \
    "${BAR5}" "${U5}" "${UW}" "${D_K}"
  exit 0
fi

# ════════════════════════════════════════════════════════════════════════════════
# FULL DISPLAY
# ════════════════════════════════════════════════════════════════════════════════
echo
printf '%b\n' "${C_BOLD}${C_MAGENTA}╔══════════════════════════════════════════════════════════╗${C_RESET}"
printf '%b\n' "${C_BOLD}${C_MAGENTA}║${C_RESET}  🤖 ${C_BOLD}MiniMax Token Plan${C_RESET}  ${C_DIM}·${C_RESET}  ${C_DIM}Claude Code${C_RESET}             ${C_BOLD}${C_MAGENTA}║${C_RESET}"
printf '%b\n' "${C_BOLD}${C_MAGENTA}╚══════════════════════════════════════════════════════════╝${C_RESET}"
echo

# ── Quota ─────────────────────────────────────────────────────────────────────
printf '%b\n' "${C_BOLD}📊 Quota${C_RESET}"
echo

if [[ "${ACTIVE_COUNT}" -eq 0 ]]; then
  printf '%b\n' "  ${C_YELLOW}⚠  No active 5h plan found. All records:${C_RESET}"
  echo "${RESP}" | jq -r '.model_remains[] |
    "  • \(.model_name) [status=\(.current_interval_status)]  5h:\(.current_interval_remaining_percent)%  week:\(.current_weekly_remaining_percent)%"'
  echo
else
  echo "${ACTIVE}" | jq -c '.[]' | while IFS= read -r row; do
    MODEL=$(echo "${row}" | jq -r '.model_name')
    R5=$(echo "${row}"    | jq -r '.current_interval_remaining_percent')
    RW=$(echo "${row}"    | jq -r '.current_weekly_remaining_percent')
    T5=$(echo "${row}"    | jq -r '.remains_time')
    TW=$(echo "${row}"    | jq -r '.weekly_remains_time')
    U5=$(( 100 - R5 )); UW=$(( 100 - RW ))

    printf '%b\n'  "  ${C_BOLD}${MODEL}${C_RESET}"
    printf '  %b' "${C_DIM}⏱  5h limit   ${C_RESET}"
    bar "${R5}"
    printf '  %s%3d%%%s used  %sleft%s ' "${C_BOLD}" "${U5}" "${C_RESET}" "${C_DIM}" "${C_RESET}"
    fmt_time "${T5}"; echo

    printf '  %b' "${C_DIM}📅 weekly     ${C_RESET}"
    bar "${RW}"
    printf '  %s%3d%%%s used  %sleft%s ' "${C_BOLD}" "${UW}" "${C_RESET}" "${C_DIM}" "${C_RESET}"
    fmt_time "${TW}"; echo
    echo
  done
fi

# ── Token Usage ───────────────────────────────────────────────────────────────
printf '%b\n' "${C_BOLD}💬 Token Usage${C_RESET}"
echo

# Header
printf '  %-14s  %14s  %14s  %14s\n' \
  "" \
  "${C_DIM}Input${C_RESET}" \
  "${C_DIM}Output${C_RESET}" \
  "${C_DIM}Total${C_RESET}"
printf '  %b%-14s  %-14s  %-14s  %-14s%b\n' \
  "${C_DIM}" "──────────────" "──────────────" "──────────────" "──────────────" "${C_RESET}"

row_tok() {
  local label="$1" inp="$2" out="$3"
  local total=$(( inp + out ))
  printf '  %-14s  %14s  %14s  %14s\n' \
    "${label}" "$(fmt_num "${inp}")" "$(fmt_num "${out}")" "$(fmt_num "${total}")"
}

row_tok "Session"    "${S_IN}"  "${S_OUT}"
row_tok "Today"      "${D_IN}"  "${D_OUT}"
row_tok "This week"  "${W_IN}"  "${W_OUT}"
row_tok "This month" "${M_IN}"  "${M_OUT}"

echo
printf '%b\n' "  ${C_DIM}quota:   ${ENDPOINT}${C_RESET}"
printf '%b\n' "  ${C_DIM}tokens:  ~/.claude/projects/**/*.jsonl${C_RESET}"
echo
