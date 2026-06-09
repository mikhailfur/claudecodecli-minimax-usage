# MiniMax Usage — плагин для Claude Code

> **Языки:** [English](README.md) · [中文](README.zh.md)

Живая квота MiniMax и статистика токенов прямо внутри Claude Code:

- **`/minimax-usage`** — полный дисплей: бары квоты + таблица токенов
- **Statusline** — компактная строка, всегда видна внизу TUI

```
╔══════════════════════════════════════════════════════════╗
║  🤖 MiniMax Token Plan  ·  Claude Code                 ║
╚══════════════════════════════════════════════════════════╝

📊 Quota

  general
  ⏱  5h limit   ▰▰▰▰▰▰▰▰▰▰▰▰▰▰▱▱▱▱▱▱   71% used  left 1h 22m
  📅 weekly     ▰▰▰▰▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱   23% used  left 135h 22m

💬 Token Usage

                    Input         Output          Total
  ──────────────  ──────────────  ──────────────  ──────────────
  Session              12,450          3,210          15,660
  Today                48,900         11,320          60,220
  This week           231,400         52,800         284,200
  This month          891,200        201,500       1,092,700
```

Цвета бара: 🟢 < 50% → 🟡 50–80% → 🔴 ≥ 80%

Предпросмотр статуслайна:
```
⚡ 5h ▰▰▰▰▰▰▰▰▰▱  71%  📅 wk 23%  💬 60.2K today
```

---

## Установка

### Windows (PowerShell 7+)

```powershell
git clone <repo>
cd minimax-usage-plugin
.\install.ps1
```

### Linux / macOS

```bash
git clone <repo>
cd minimax-usage-plugin
./install.sh
```

Оба установщика:
- Копируют файлы в `~/.claude/plugins/minimax-usage/`
- Копируют slash-команду в `~/.claude/commands/minimax-usage.md`
- Патчат `~/.claude/settings.json` (добавляют `statusLine` + `enabledPlugins`)

### Ручная установка

1. Скопируй `scripts/usage.sh` (Linux/macOS) или `scripts/usage.ps1` (Windows) в любое место
2. Скопируй `commands/minimax-usage.md` в `~/.claude/commands/`
3. Добавь в `~/.claude/settings.json`:

```json
{
  "env": {
    "ANTHROPIC_AUTH_TOKEN": "sk-cp-...",
    "ANTHROPIC_BASE_URL": "https://api.minimax.io/anthropic"
  },
  "statusLine": {
    "type": "command",
    "command": "bash /path/to/usage.sh --statusline"
  }
}
```

---

## Использование

| Способ | Команда |
|---|---|
| Slash-команда | `/minimax-usage` в Claude Code |
| Statusline | Автоматически — обновляется на каждый Enter |
| Напрямую | `bash scripts/usage.sh` |
| Напрямую (Windows) | `pwsh -File scripts\usage.ps1` |

---

## Зависимости

| Инструмент | Linux/macOS | Windows |
|---|---|---|
| `curl` | уже есть | уже есть (Win 10+) |
| `jq` | `brew install jq` / `apt install jq` | не нужен (PowerShell) |
| `python3` | уже есть | не нужен (PowerShell) |
| PowerShell 7 | не нужен | `winget install Microsoft.PowerShell` |

---

## Как это работает

### Квота (MiniMax API)

1. Берёт токен из `$ANTHROPIC_AUTH_TOKEN` (Claude Code прокидывает его из `env`)
2. Запрашивает `https://api.minimax.io/v1/token_plan/remains`
3. Фильтрует `model_remains[]` где `current_interval_status == 1` (активный план)
4. Рисует ASCII-бары с ANSI-цветами

### Статистика токенов (JSONL-логи Claude Code)

Claude Code пишет каждый разговор в `~/.claude/projects/**/*.jsonl`. Каждое сообщение ассистента содержит `usage.input_tokens` и `usage.output_tokens`.

Скрипт парсит эти файлы и агрегирует:
- **Session** — текущий JSONL-файл (последний изменённый)
- **Today** — с полуночи UTC
- **This week** — последние 7 дней
- **This month** — с 1-го числа текущего месяца

Входящие токены включают `cache_read_input_tokens` и `cache_creation_input_tokens`.

---

## Конфигурация

| Переменная | По умолчанию | Описание |
|---|---|---|
| `ANTHROPIC_AUTH_TOKEN` | — | API-ключ MiniMax (обязательно) |
| `MINIMAX_API_KEY` | — | Псевдоним для предыдущего |
| `MINIMAX_API_BASE` | `https://api.minimax.io` | Переопределить базовый URL |
| `CURL_TIMEOUT` | `5` | Таймаут запроса в секундах |
| `CLAUDE_PROJECTS_DIR` | `~/.claude/projects` | Переопределить директорию JSONL-логов |
| `NO_COLOR` | `0` | Установи `1`, чтобы отключить ANSI-цвета |

Ширина бара задаётся через `BAR_WIDTH=20` в заголовке скрипта.

---

## Известные особенности

- Statusline обновляется на каждое нажатие **Enter** — не в реалтайме
- **Session** = последний изменённый JSONL-файл; если открыто несколько проектов одновременно, может указывать не на тот сеанс
- Статистика токенов начинается с момента первого использования Claude Code с включёнными JSONL-логами
- Если токен протух — `base_resp.status_code != 0`, скрипт завершается с ошибкой

---

## Roadmap

- [ ] Кешировать ответ API на 60 сек (не дёргать на каждый Enter)
- [ ] Показывать все активные планы рядом (несколько записей со `status == 1`)
- [ ] Уведомление macOS/Linux когда 5h квота > 80%
- [ ] Webhook в Telegram / Discord

---

Сделано с 💜 для тех, кто не хочет неожиданно упереться в лимит посреди кодинга.
