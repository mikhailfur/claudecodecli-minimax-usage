#!/usr/bin/env bash
# ============================================================================
# MiniMax Token Plan Usage Plugin for Claude Code
# Выводит квоту 5h + weekly с прогресс-барами и временем до сброса.
#
# Использование:
#   1) как /usage-minimax slash-команда (через commands/usage-minimax.md)
#   2) как statusline (добавь в settings.json → statusLine.command)
#   3) напрямую: ./usage.sh
#
# Зависимости: curl, jq
# Токен берётся из $ANTHROPIC_AUTH_TOKEN (Claude Code его прокидывает)
# ============================================================================

set -euo pipefail

# ---- Конфиг -----------------------------------------------------------------
API_BASE="${MINIMAX_API_BASE:-https://api.minimax.io}"
ENDPOINT="${API_BASE}/v1/token_plan/remains"
TIMEOUT="${CURL_TIMEOUT:-5}"
BAR_WIDTH=20

# ---- Цвета (ANSI) -----------------------------------------------------------
if [[ -t 1 ]]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_RED=$'\033[31m'
  C_YELLOW=$'\033[33m'
  C_GREEN=$'\033[32m'
  C_CYAN=$'\033[36m'
  C_BLUE=$'\033[34m'
  C_MAGENTA=$'\033[35m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""
  C_RED=""; C_YELLOW=""; C_GREEN=""
  C_CYAN=""; C_BLUE=""; C_MAGENTA=""
fi

# ---- Утилиты ----------------------------------------------------------------
die() { echo "${C_RED}✗${C_RESET} $*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

have curl || die "curl не найден — поставь curl"
have jq   || die "jq не найден — поставь jq (brew install jq / apt install jq)"

# ---- Получаем токен ---------------------------------------------------------
TOKEN="${ANTHROPIC_AUTH_TOKEN:-${MINIMAX_API_KEY:-}}"
[[ -n "${TOKEN}" ]] || die "Не задан токен. Экспортируй ANTHROPIC_AUTH_TOKEN или MINIMAX_API_KEY"

# ---- Запрос к API -----------------------------------------------------------
RESP="$(curl -sS --max-time "${TIMEOUT}" \
  -H "Authorization: Bearer ${TOKEN}" \
  "${ENDPOINT}")" || die "curl failed"

# Проверяем что это валидный JSON
echo "${RESP}" | jq -e . >/dev/null 2>&1 || die "API вернул не-JSON: ${RESP}"

# Базовая проверка статуса
STATUS_CODE="$(echo "${RESP}" | jq -r '.base_resp.status_code // -1')"
[[ "${STATUS_CODE}" == "0" ]] || die "API error: $(echo "${RESP}" | jq -r '.base_resp.status_msg')"

# ---- Выбираем релевантную запись -------------------------------------------
# Берём первую с current_interval_status == 1 (активный 5h план).
# Если несколько — выведем все в табличке ниже.
ACTIVE="$(echo "${RESP}" | jq -c '[.model_remains[] | select(.current_interval_status == 1)]')"
ACTIVE_COUNT="$(echo "${ACTIVE}" | jq 'length')"

if [[ "${ACTIVE_COUNT}" -eq 0 ]]; then
  echo "${C_YELLOW}⚠ Активный 5h план не найден. Все записи:${C_RESET}"
  echo "${RESP}" | jq -r '.model_remains[] | "  • \(.model_name) [status=\(.current_interval_status)] 5h:\(.current_interval_remaining_percent)% week:\(.current_weekly_remaining_percent)%"'
  exit 0
fi

# ---- Рендер прогресс-бара ---------------------------------------------------
bar() {
  local pct="$1"  # оставшийся процент (0..100)
  local width="${BAR_WIDTH}"

  # 'remaining' → 'used' для визуала заполненности
  local used=$((100 - pct))
  if   [[ ${used} -lt 0   ]]; then used=0
  elif [[ ${used} -gt 100 ]]; then used=100
  fi

  local filled=$(( used * width / 100 ))
  local empty=$(( width - filled ))

  # Цвет по used (не remaining): больше использовано — краснее
  local color
  if   [[ ${used} -ge 80 ]]; then color="${C_RED}"
  elif [[ ${used} -ge 50 ]]; then color="${C_YELLOW}"
  else                            color="${C_GREEN}"
  fi

  # Юникод-блоки для красоты: ▰ заполнено, ▱ пусто
  local bar_filled bar_empty
  bar_filled="$(printf '▰%.0s' $(seq 1 ${filled} 2>/dev/null) || true)"
  bar_empty="$(printf  '▱%.0s' $(seq 1 ${empty}  2>/dev/null) || true)"
  printf '%s%s%s%s' "${color}" "${bar_filled}" "${C_DIM}${bar_empty}${C_RESET}"
}

# ---- Форматирование оставшегося времени ------------------------------------
fmt_time() {
  local ms="$1"
  [[ "${ms}" -le 0 ]] && { printf '%b\n' "${C_DIM}—${C_RESET}"; return; }
  local total_s=$(( ms / 1000 ))
  local h=$(( total_s / 3600 ))
  local m=$(( (total_s % 3600) / 60 ))
  local out
  if   [[ ${h} -gt 0 ]]; then out="${C_CYAN}${h}h ${m}m"
  elif [[ ${m} -gt 0 ]]; then out="${C_CYAN}${m}m"
  else                       out="${C_CYAN}<1m"
  fi
  printf '%b' "${out}${C_RESET}"
}

# ---- Заголовок --------------------------------------------------------------
echo
echo "${C_BOLD}${C_MAGENTA}╔══════════════════════════════════════════════════════════╗${C_RESET}"
echo "${C_BOLD}${C_MAGENTA}║${C_RESET}       ${C_BOLD}MiniMax Token Plan${C_RESET}  ${C_DIM}·${C_RESET}  ${C_DIM}Claude Code${C_RESET}            ${C_BOLD}${C_MAGENTA}║${C_RESET}"
echo "${C_BOLD}${C_MAGENTA}╚══════════════════════════════════════════════════════════╝${C_RESET}"
echo

# ---- Рендер каждой активной записи -----------------------------------------
# Хелпер: printf с интерпретацией escape (${VAR} подставляется до printf)
printc() {
  # $1 = format с уже подставленными ${C_*} переменными (мы делаем это ниже)
  local fmt="$1"; shift
  # shellcheck disable=SC2059
  printf "$fmt" "$@"
}

echo "${ACTIVE}" | jq -c '.[]' | while IFS= read -r row; do
  MODEL=$(echo "${row}"  | jq -r '.model_name')
  R5=$(echo "${row}"     | jq -r '.current_interval_remaining_percent')
  RW=$(echo "${row}"     | jq -r '.current_weekly_remaining_percent')
  T5_MS=$(echo "${row}"  | jq -r '.remains_time')
  TW_MS=$(echo "${row}"  | jq -r '.weekly_remains_time')
  U5=$((100 - R5))
  UW=$((100 - RW))

  # Заголовок модели
  printf '%b\n' "  ${C_BOLD}${MODEL}${C_RESET}"

  # 5h
  printf '  %b' "${C_DIM}5h limit  ${C_RESET}"
  bar "${R5}"
  printf '  %s%3d%%%s used  ' "${C_BOLD}" "${U5}" "${C_RESET}"
  printf '%sleft%s ' "${C_DIM}" "${C_RESET}"
  fmt_time "${T5_MS}"
  echo

  # weekly
  printf '  %b' "${C_DIM}weekly    ${C_RESET}"
  bar "${RW}"
  printf '  %s%3d%%%s used  ' "${C_BOLD}" "${UW}" "${C_RESET}"
  printf '%sleft%s ' "${C_DIM}" "${C_RESET}"
  fmt_time "${TW_MS}"
  echo

  echo
done

# ---- Подвал -----------------------------------------------------------------
echo "${C_DIM}  data: ${ENDPOINT}${C_RESET}"
echo "${C_DIM}  tip:  добавь скрипт в statusLine — будет висеть внизу всегда${C_RESET}"
echo
