#!/usr/bin/env bash
# ============================================================================
# MiniMax Usage Plugin — Linux / macOS installer
# Copies plugin files to ~/.claude/plugins/minimax-usage/
# Patches ~/.claude/settings.json (statusLine + slash command)
# ============================================================================
set -euo pipefail

PLUGIN_NAME="minimax-usage"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST_DIR="${HOME}/.claude/plugins/${PLUGIN_NAME}"
CMD_DIR="${HOME}/.claude/commands"
SETTINGS_FILE="${HOME}/.claude/settings.json"

echo "📦 Installing ${PLUGIN_NAME} → ${DEST_DIR}"

# 1. Copy plugin files
mkdir -p "${DEST_DIR}/scripts" "${DEST_DIR}/commands" "${CMD_DIR}"
cp "${SRC_DIR}/scripts/usage.sh"            "${DEST_DIR}/scripts/usage.sh"
cp "${SRC_DIR}/commands/minimax-usage.md"   "${DEST_DIR}/commands/minimax-usage.md"
chmod +x "${DEST_DIR}/scripts/usage.sh"

# 2. Expose slash command to Claude Code
cp "${SRC_DIR}/commands/minimax-usage.md"   "${CMD_DIR}/minimax-usage.md"

# 3. Create settings.json if absent
[[ -f "${SETTINGS_FILE}" ]] || echo '{}' > "${SETTINGS_FILE}"

# 4. Patch settings.json via Python (reliable JSON merge)
python3 - "${DEST_DIR}/scripts/usage.sh" "${PLUGIN_NAME}" "${SETTINGS_FILE}" << 'PYEOF'
import json, sys

script_path = sys.argv[1]
plugin_name = sys.argv[2]
cfg_path    = sys.argv[3]

with open(cfg_path) as f:
    cfg = json.load(f)

cfg.setdefault("statusLine", {})
cfg["statusLine"]["type"]    = "command"
cfg["statusLine"]["command"] = f'bash "{script_path}" --statusline'

# enabledPlugins — must be a record (object), not an array
ep = cfg.get("enabledPlugins")
if not isinstance(ep, dict):
    new_ep = {}
    if isinstance(ep, list):
        for item in ep:
            if isinstance(item, dict):
                new_ep.update(item)
            elif isinstance(item, str) and item:
                new_ep[item] = True
    new_ep[plugin_name] = True
    cfg["enabledPlugins"] = new_ep
elif plugin_name not in ep:
    ep[plugin_name] = True

with open(cfg_path, "w") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)

print("✓ settings.json updated")
PYEOF

echo
echo "✅ Done!"
echo
echo "Installed:"
echo "  statusline:    ${DEST_DIR}/scripts/usage.sh --statusline"
echo "  slash command: /minimax-usage  (→ ${CMD_DIR}/minimax-usage.md)"
echo
echo "Test it:"
echo "  bash ${DEST_DIR}/scripts/usage.sh"
echo
echo "Restart Claude Code to pick up the statusline."
