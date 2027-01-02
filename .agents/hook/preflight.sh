#!/usr/bin/env bash
# .agents/hook/preflight.sh - bash wrapper for preflight-skill-gate.ps1
# Usage: bash .agents/hook/preflight.sh "用户本轮任务描述"
#
# Output format (parseable by AI agents):
#   ===HOOK_STAGE=== proto|classic|middle|unspecified|unknown
#   ===HOOK_RULES=== rule1, rule2
#   ===HOOK_READS=== path1, path2, path3
#   ===HOOK_MESSAGE=== human-readable prompt
#
# On failure:
#   ===HOOK_STAGE=== unknown
#   ===HOOK_READS=== AGENTS.md

set -euo pipefail

TASK_TEXT="${*:?Usage: $0 \"你的任务文本\"}"

# Locate PowerShell
PS_CMD=""
for cmd in powershell.exe pwsh; do
    if command -v "$cmd" &>/dev/null; then
        PS_CMD="$cmd"
        break
    fi
done

if [ -z "$PS_CMD" ]; then
    echo "ERROR: PowerShell not found" >&2
    echo "===HOOK_STAGE===unknown"
    echo "===HOOK_RULES==="
    echo "===HOOK_READS===AGENTS.md"
    echo "===HOOK_MESSAGE===PowerShell 不可用，请使用 AGENTS.md 中的手动流程。"
    exit 2
fi

case "$0" in
    */*) SCRIPT_DIR_PART="${0%/*}" ;;
    *) SCRIPT_DIR_PART="." ;;
esac

SCRIPT_DIR="$(cd "$SCRIPT_DIR_PART" && pwd)"
HOOK_SCRIPT="$SCRIPT_DIR/preflight-skill-gate.ps1"
HOOK_SCRIPT_FOR_PS="$HOOK_SCRIPT"

if [ "$PS_CMD" = "powershell.exe" ] && command -v wslpath &>/dev/null; then
    HOOK_SCRIPT_FOR_PS="$(wslpath -w "$HOOK_SCRIPT")"
fi

# Run hook and capture JSON. Keep the command inside an if condition so
# `set -e` does not exit before the fallback block can report the failure.
if JSON=$("$PS_CMD" -ExecutionPolicy Bypass -File "$HOOK_SCRIPT_FOR_PS" -TaskText "$TASK_TEXT" 2>&1); then
    HOOK_EXIT=0
else
    HOOK_EXIT=$?
fi

if [ $HOOK_EXIT -ne 0 ]; then
    echo "ERROR: Hook failed (exit $HOOK_EXIT)" >&2
    echo "$JSON" >&2
    echo "===HOOK_STAGE===unknown"
    echo "===HOOK_RULES==="
    echo "===HOOK_READS===AGENTS.md"
    echo "===HOOK_MESSAGE===Hook 执行失败，请使用 AGENTS.md 中的手动流程。"
    exit $HOOK_EXIT
fi

# Parse the JSON with the checked-in PowerShell adapter. This avoids temporary
# files and works in minimal Bash environments that lack Unix core utilities.
PARSER_SCRIPT="$SCRIPT_DIR/parse-preflight-output.ps1"
PARSER_SCRIPT_FOR_PS="$PARSER_SCRIPT"

if [ "$PS_CMD" = "powershell.exe" ] && command -v wslpath &>/dev/null; then
    PARSER_SCRIPT_FOR_PS="$(wslpath -w "$PARSER_SCRIPT")"
fi

printf '%s\n' "$JSON" | "$PS_CMD" -ExecutionPolicy Bypass -NoProfile -File "$PARSER_SCRIPT_FOR_PS"
