# MiniMax Usage — Claude Code 插件

> **语言：** [English](README.md) · [Русский](README.ru.md)

在 Claude Code 中直接查看 MiniMax 配额和 Token 使用统计：

- **`/minimax-usage`** — 完整展示：配额进度条 + Token 统计表格
- **状态栏** — 紧凑单行，始终显示在 TUI 底部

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

进度条颜色：🟢 < 50% → 🟡 50–80% → 🔴 ≥ 80%

状态栏预览：
```
⚡ 5h ▰▰▰▰▰▰▰▰▰▱  71%  📅 wk 23%  💬 60.2K today
```

---

## 安装

### Windows（PowerShell 7+）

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

两种安装程序均会：
- 将文件复制到 `~/.claude/plugins/minimax-usage/`
- 将斜杠命令复制到 `~/.claude/commands/minimax-usage.md`
- 修改 `~/.claude/settings.json`（添加 `statusLine` 和 `enabledPlugins`）

### 手动安装

1. 将 `scripts/usage.sh`（Linux/macOS）或 `scripts/usage.ps1`（Windows）复制到任意位置
2. 将 `commands/minimax-usage.md` 复制到 `~/.claude/commands/`
3. 在 `~/.claude/settings.json` 中添加：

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

## 使用方法

| 方式 | 命令 |
|---|---|
| 斜杠命令 | 在 Claude Code 中输入 `/minimax-usage` |
| 状态栏 | 自动显示，每次按 Enter 更新 |
| 直接运行 | `bash scripts/usage.sh` |
| 直接运行（Windows） | `pwsh -File scripts\usage.ps1` |

---

## 依赖项

| 工具 | Linux/macOS | Windows |
|---|---|---|
| `curl` | 已预装 | 已预装（Win 10+） |
| `jq` | `brew install jq` / `apt install jq` | 不需要（PowerShell 内置） |
| `python3` | 已预装 | 不需要（PowerShell 内置） |
| PowerShell 7 | 不需要 | `winget install Microsoft.PowerShell` |

---

## 工作原理

### 配额（MiniMax API）

1. 从 `$ANTHROPIC_AUTH_TOKEN` 读取令牌（Claude Code 通过 `env` 注入）
2. 请求 `https://api.minimax.io/v1/token_plan/remains`
3. 筛选 `model_remains[]` 中 `current_interval_status == 1` 的条目（活跃套餐）
4. 使用 ANSI 颜色渲染 ASCII 进度条

### Token 统计（Claude Code JSONL 日志）

Claude Code 将每次对话写入 `~/.claude/projects/**/*.jsonl`。每条助手消息包含 `usage.input_tokens` 和 `usage.output_tokens`。

脚本解析这些文件并按以下维度汇总：
- **Session（会话）** — 当前 JSONL 文件（最近修改的文件）
- **Today（今天）** — 自 UTC 零点起
- **This week（本周）** — 最近 7 天
- **This month（本月）** — 自当月 1 日起

输入 Token 包含 `cache_read_input_tokens` 和 `cache_creation_input_tokens`。

---

## 配置项

| 变量 | 默认值 | 说明 |
|---|---|---|
| `ANTHROPIC_AUTH_TOKEN` | — | MiniMax API 密钥（必填） |
| `MINIMAX_API_KEY` | — | 上述变量的别名 |
| `MINIMAX_API_BASE` | `https://api.minimax.io` | 覆盖 API 基础 URL |
| `CURL_TIMEOUT` | `5` | 请求超时（秒） |
| `CLAUDE_PROJECTS_DIR` | `~/.claude/projects` | 覆盖 JSONL 日志目录 |
| `NO_COLOR` | `0` | 设为 `1` 禁用 ANSI 颜色 |

进度条宽度通过脚本头部的 `BAR_WIDTH=20` 设置。

---

## 已知限制

- 状态栏在每次按 **Enter** 时更新，非实时刷新
- **Session** 指向最近修改的 JSONL 文件；若同时打开多个项目，可能指向错误的会话
- Token 统计从首次启用 JSONL 日志后的 Claude Code 使用记录开始计算
- 若 API 令牌过期，`base_resp.status_code != 0`，脚本将报错退出

---

## 路线图

- [ ] 将配额响应缓存 60 秒（避免每次按 Enter 都请求 API）
- [ ] 并排展示所有活跃套餐（多个 `status == 1` 条目）
- [ ] 当 5h 配额 > 80% 时发送 macOS/Linux 系统通知
- [ ] 通过 Webhook 推送到 Telegram / Discord

---

用 💜 为不想在编码途中突然撞上限额的你而作。
