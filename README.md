# MiniMax Usage — Claude Code Plugin

> **Languages:** [Русский](README.ru.md) · [中文](README.zh.md)

Live MiniMax quota and token statistics right inside Claude Code:

- **`/minimax-usage`** — full display: quota bars + token usage table
- **Statusline** — compact one-liner always visible at the bottom of the TUI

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

Bar colors: 🟢 < 50% used → 🟡 50–80% → 🔴 ≥ 80%

Statusline preview:
```
⚡ 5h ▰▰▰▰▰▰▰▰▰▱  71%  📅 wk 23%  💬 60.2K today
```

---

## Installation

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

Both installers:
- Copy files to `~/.claude/plugins/minimax-usage/`
- Copy the slash command to `~/.claude/commands/minimax-usage.md`
- Patch `~/.claude/settings.json` (add `statusLine` + `enabledPlugins`)

### Manual setup

1. Copy `scripts/usage.sh` (Linux/macOS) or `scripts/usage.ps1` (Windows) anywhere and make it executable
2. Copy `commands/minimax-usage.md` to `~/.claude/commands/`
3. Add to `~/.claude/settings.json`:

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

## Usage

| Method | Command |
|---|---|
| Slash command | `/minimax-usage` in Claude Code |
| Statusline | Automatic — updates on every Enter |
| Direct | `bash scripts/usage.sh` |
| Direct (Windows) | `pwsh -File scripts\usage.ps1` |

---

## Dependencies

| Tool | Linux/macOS | Windows |
|---|---|---|
| `curl` | pre-installed | pre-installed (Win 10+) |
| `jq` | `brew install jq` / `apt install jq` | not needed (PowerShell) |
| `python3` | pre-installed | not needed (PowerShell) |
| PowerShell 7 | not needed | `winget install Microsoft.PowerShell` |

---

## How it works

### Quota (MiniMax API)

1. Reads token from `$ANTHROPIC_AUTH_TOKEN` (Claude Code injects it from `env`)
2. Calls `https://api.minimax.io/v1/token_plan/remains`
3. Filters `model_remains[]` where `current_interval_status == 1` (active plan)
4. Renders ASCII progress bars with ANSI colors

### Token statistics (Claude Code JSONL logs)

Claude Code writes every conversation to `~/.claude/projects/**/*.jsonl`. Each assistant message includes `usage.input_tokens` and `usage.output_tokens`.

The script parses those files and aggregates:
- **Session** — current JSONL file (most recently modified)
- **Today** — since midnight UTC
- **This week** — last 7 days
- **This month** — since the 1st of the current month

Input tokens include `cache_read_input_tokens` and `cache_creation_input_tokens`.

---

## Configuration

| Variable | Default | Description |
|---|---|---|
| `ANTHROPIC_AUTH_TOKEN` | — | MiniMax API key (required) |
| `MINIMAX_API_KEY` | — | Alias for the above |
| `MINIMAX_API_BASE` | `https://api.minimax.io` | Override API base URL |
| `CURL_TIMEOUT` | `5` | Request timeout in seconds |
| `CLAUDE_PROJECTS_DIR` | `~/.claude/projects` | Override JSONL log directory |
| `NO_COLOR` | `0` | Set to `1` to disable ANSI colors |

Bar width is set via `BAR_WIDTH=20` in the script header.

---

## Limitations

- Statusline updates on every **Enter** press — not real-time
- **Session** = the most recently modified JSONL file; if multiple projects are open simultaneously, this may point to a different session
- Token stats start from when you first used Claude Code with JSONL logging enabled
- If the API token is expired — `base_resp.status_code != 0`, the script exits with an error

---

## Roadmap

- [ ] Cache quota response for 60 s (avoid hitting API on every Enter)
- [ ] Show all active plans side by side (multiple `status == 1` entries)
- [ ] macOS/Linux notification when 5h quota > 80%
- [ ] Webhook push to Telegram / Discord

---

Made with 💜 for those who don't want to hit their limit mid-session.
