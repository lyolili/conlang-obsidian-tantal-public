#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Claude Code UserPromptSubmit hook for the conlang vault.

Reads the hook input JSON from stdin (Claude Code passes {prompt: "...", ...}),
runs the same logic as .agents/hook/preflight-skill-gate.ps1 directly in Python
(no bash/PowerShell dependency, so Chinese text and Windows paths are safe),
and emits the hook output JSON Claude Code expects on exit 0:

    {"decision":"continue",
     "hookSpecificOutput":{"hookEventName":"UserPromptSubmit",
                           "additionalContext":"..."}}

Usage from a compatible prompt hook or manually:
  python .agents/hook/claude-hook.py

Logic mirrors .agents/hook/required-skill-map.json + .agents/hook/preflight-skill-gate.ps1.
It routes rules and skills only. Live business targets are resolved from the
user's current wording and repository state by the agent, never hardcoded here.
"""
import json
import os
import re
import sys

HOOK_DIR = os.path.dirname(os.path.abspath(__file__))
VAULT_DIR = os.path.dirname(os.path.dirname(HOOK_DIR))
MAP_PATH = os.path.join(HOOK_DIR, "required-skill-map.json")


def read_stdin_json():
    raw = (sys.stdin.read() or "").lstrip("\ufeff")
    if not raw.strip():
        return {}
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return {}


def load_map():
    with open(MAP_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def explicit_stages(text, rule_map):
    matches = []
    for stage, pattern in rule_map.get("stage_patterns", {}).items():
        if re.search(pattern, text, re.IGNORECASE):
            matches.append(stage)
    return matches


def infer_stage(text, rule_map):
    # Only explicit stage evidence is returned. There is no permanent default stage.
    matches = explicit_stages(text, rule_map)
    if len(matches) == 1:
        return matches[0]
    return "unspecified"


def match_prompt(prompt, rule_map):
    """Return (matched_rules, required_reads, local_hints)."""
    required = []
    for path in rule_map.get("always_read", []):
        if path not in required:
            required.append(path)

    lower = prompt.lower()
    matched_rules = []
    stage = infer_stage(prompt, rule_map)
    cross_stage = len(explicit_stages(prompt, rule_map)) > 1

    for rule in rule_map.get("rules", []):
        patterns = rule.get("patterns", [])
        hit = (cross_stage and rule.get("name") == "stage_evolution") or any(
            p in prompt for p in patterns
        ) or any(
            p.lower() in lower for p in patterns if not re.search(r"[一-鿿]", p)
        )
        if not hit:
            continue
        matched_rules.append(rule["name"])

        for skill in rule.get("skills", []):
            if skill not in required:
                required.append(skill)

    local_hints = []
    for hint in rule_map.get("local_scope_hints", []):
        pattern = hint.get("pattern", "")
        note = hint.get("note", "")
        if pattern and note and re.search(pattern, prompt, re.IGNORECASE):
            if note not in local_hints:
                local_hints.append(note)

    return matched_rules, required, local_hints


def emit(payload):
    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.flush()


def main():
    data = read_stdin_json()
    prompt = (data.get("prompt") or "").strip() or "（hook 未拿到 prompt）"
    rule_map = load_map()

    matched, reads, local_hints = match_prompt(prompt, rule_map)
    stage = infer_stage(prompt, rule_map)

    # Keep an ASCII marker for cross-shell regression tests; Windows PowerShell 5
    # can otherwise garble UTF-8 Chinese text emitted by a native process.
    lines = ["【Conlang 门禁 hook】inferred_stage=" + stage, "推断阶段：" + stage]
    if matched:
        lines.append("命中规则：" + ", ".join(matched))
    lines.append("若当前会话尚未读取以下规则/skill，请先读取（本会话已读过则无需重复读取）：")
    for r in reads:
        lines.append("  - " + r)
    lines.append("随后识别并读取用户点名的实时目标；hook 不选择业务文件。")
    lines.extend(local_hints)

    emit({
        "decision": "continue",
        "hookSpecificOutput": {
            "hookEventName": "UserPromptSubmit",
            "additionalContext": "\n".join(lines),
        },
    })


if __name__ == "__main__":
    main()
