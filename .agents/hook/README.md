# Conlang Hooks（可选工具）

本目录提供按关键词自动路由 skill 的**可选预检脚本**，不再作为每轮必跑门禁。日常对话直接按 `AGENTS.md` 与 `.agents/guides/INDEX.md` 按需查阅即可；如需在客户端事件钩子或批量脚本中自动匹配 skill，仍可调用以下工具。

## 文件说明

- `required-skill-map.json`：任务关键词到 5 份精简 skill 的路由映射。
- `preflight-skill-gate.ps1`：Windows PowerShell 预检脚本。
- `preflight.sh`：Bash 封装脚本。
- `parse-preflight-output.ps1`：供 Bash 封装解析 JSON 输出。
- `claude-hook.py`：兼容 Claude Code `UserPromptSubmit` 事件的适配器。
- `run-with-skill-gate.ps1`：可选 CLI 封装。
- `test-preflight.ps1`：回归测试脚本。
- `scan-local-clis.ps1` / `cli-registry.json`：可选本机 CLI 缓存，不影响路由。

## 用法（按需）

Windows：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .agents/hook/preflight-skill-gate.ps1 -TaskText "用户本轮任务文本"
```

Bash：

```bash
bash .agents/hook/preflight.sh "用户本轮任务文本"
```

回归测试：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .agents/hook/test-preflight.ps1
```
