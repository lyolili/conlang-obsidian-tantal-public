# Conlang-obsidian (Tantal)

**Tantal 语**（一部持续演化的人造语言及其世界观设定）的综合工作区，按历史阶段与专题拆分为多个独立的 Obsidian 知识库，并附带词表参考、AI 协作规范与备份工具链。

> \*\*只读快照与版权说明\*\*：公开仓库 `conlang-obsidian-tantal-public` 为本工作区的\*\*单 commit 只读公开快照\*\*，不包含提交历史及含凭证/私人同步配置的插件目录（如 `nutstore-sync`、`obsidian-sync-vault`、`copilot`、`remotely-save` 等）。内容均为个人创作与研究笔记，仅供阅读与交流参考；未经作者授权，请勿商用或擅自再分发。

\---

## 快速阅读入口

可按以下顺序浏览：

* **看语法体系与演化**：先看 `Proto语法/`，再看 `Classic语法/`。
* **查词根与词条**：进入 `Proto词典/` 或 `Classic词典/` 浏览词条、词根、造词计划与日志。
* **本地阅读体验**：上述各阶段与专题目录都是**独立的 Obsidian 库**。克隆或下载后，用 Obsidian **分别打开对应子目录**，即可直接体验原有的主题、CSS 片段与查询视图。

\---

## 目录地图

### 核心内容（各自为独立 Obsidian 库）

|目录|用途|
|-|-|
|`Proto语法/`|早期（Proto）阶段的音韵、词法、句法、格与书写记录|
|`Proto词典/`|Proto 阶段的词根、词条、查询表与造词日志|
|`Classic语法/`|古典（Classic）阶段的音韵、词法、句法、格征与演化记录|
|`Classic词典/`|Classic 阶段的词根、词条、对外翻译、查询表与造词日志|
|`Conlang语篇/`|跨阶段语篇、诗歌、世界观文本与现代/世界语篇翻译练习|
|`Conlang神话灵感/`|神祇、故事、节日、天文、习俗与宇宙观等灵感资料|

## 给 AI 的指引

如果你把本仓库交由其他 AI 助手阅读或分析，请先留意：

1. **规范入口**：协作原则、造词纪律与修改边界统一定义在 [AGENTS.md](AGENTS.md)；专项方法按需见 `.agents/guides/` 的 [INDEX.md](.agents/guides/INDEX.md)（`.agents/skills/conlang-project-gate/` 为轻量自动发现入口，`.agents/hook/` 为可选路由脚本）。
2. **阶段是演化链而非平行语言**：`Proto` → `Classic` 等构成历时演化关系；涉及本语言的音系、形态、句法或词义归属时，**一切以库内实时文件为准**，不要凭拉丁/希腊/英语/汉语等外语规则惯性推演。
3. **子库彼此独立**：各个 Obsidian 子库相互独立，引用另一库内容时请以纯文本路径说明，不要当作同一库内的 `\[\[双链]]` 处理。
4. **区分外部参考与本族词条**：根目录 `词表参考/` 以及各词典内的参考词表仅作概念排查线索，**不是 Tantal 语本族词条**。
5. **只读快照说明**：公开仓库不含提交历史，也不包含同步/私人配置类插件目录。

\---

<details>
<summary><b>本地维护与双端备份说明（点击展开）</b></summary>

采用 **GitHub 管版本历史 / 公开快照 + Google Drive 管全量镜像** 的备份策略：

### 1\. GitHub（私有主库 + 公开只读快照）

* 整个工作区由根目录的唯一 `.git` 统一管理（不再在各 Obsidian 子库内单独维护 `.git` 或启用 `obsidian-git` 插件），同时配置两个远程仓库：

  * **`origin`（Private 主库 `conlang-obsidian-tantal`）**：完整保留日常增量提交历史与全部被追踪文件。
  * **`public`（Public 快照库 `conlang-obsidian-tantal-public`）**：仅保留最新 **1 条 commit** 快照，不公开历史记录；并自动剔除含凭证/私人同步配置的 Obsidian 插件（`nutstore-sync`、`obsidian-sync-vault-v0.7.1`、`copilot`、`remotely-save` 及 `copilot-index-\*.json`），其余主题、片段与普通插件均保留。
* `.gitignore` 已自动排除各子库的 `.obsidian/workspace\*.json`、`.trash/`、临时文件与系统缓存。
* **日常操作**：直接双击 [提交GitHub.bat](同步/提交GitHub.bat)（或 [双端备份.bat](双端备份.bat)），会自动完成私有主库提交推送 + 公开快照刷新。
* **命令行用法**：

```powershell
  .\\同步\\sync-git.ps1 status           # 查看工作区变更与待推送提交
  .\\同步\\sync-git.ps1 push             # 推送私有主库 origin，并同步公开快照 public
  .\\同步\\sync-git.ps1 push -SkipPublic # 仅推送私有主库 origin
  .\\同步\\sync-git.ps1 public-preview   # 只读预览公开快照将保留/排除的文件清单
  .\\同步\\sync-git.ps1 public           # 仅刷新公开快照 public
  ```

### 2\. Google Drive

* **日常手动同步**：直接双击 [同步谷歌云盘.bat](同步/同步谷歌云盘.bat)（或 [双端备份.bat](双端备份.bat) 一次完成 GitHub + 云盘双备份），完成后按任意键关闭。
* **命令行用法**（也可直接交由 AI 助手执行）：

```powershell
  .\\同步\\sync-gdrive.ps1 doctor       # 检查 rclone 与 Google Drive 授权状态
  .\\同步\\sync-gdrive.ps1 status       # 预览变更（只读 dry-run）
  .\\同步\\sync-gdrive.ps1 push         # 增量同步到云盘（旧版自动归档至云盘 \_history）
  .\\同步\\sync-gdrive.ps1 pull -Force  # 仅在换机或恢复时从云盘拉取覆盖本地
  ```

* 同步过滤规则见 [同步/.gdriveignore](同步/.gdriveignore)（保留根目录 `.git` 一并同步上云，下载后可直接继续使用 Git）。

</details>

