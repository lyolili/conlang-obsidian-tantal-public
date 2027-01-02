<#
.SYNOPSIS
    在仓库根目录执行 Git 状态检查、全量暂存提交并推送到 GitHub。

.DESCRIPTION
    为 AI Agent 与双击批处理设计的 Git 同步脚本：
      - status : 查看工作区变更与待推送提交数（只读）
      - push   : 若有变更则 git add -A && git commit，再执行 git push
      - help   : 显示帮助

.EXAMPLE
    .\同步\sync-git.ps1 status
    .\同步\sync-git.ps1 push
    .\同步\sync-git.ps1 push -Message "feat: add new classic roots"
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('status', 'push', 'public', 'public-preview', 'help')]
    [string]$Action = 'status',

    [string]$Message = '',

    [string]$PublicRemote = 'public',

    [string]$PublicBranch = 'main',

    [string]$PublicEmail = '198628748+lyolili@users.noreply.github.com',

    [switch]$SkipPublic
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

function Find-RepoRoot {
    param([string]$StartDir)
    $dir = $StartDir
    while (-not [string]::IsNullOrWhiteSpace($dir)) {
        if (Test-Path -LiteralPath (Join-Path $dir '.git')) {
            return $dir.TrimEnd('\', '/')
        }
        $parent = Split-Path -Parent $dir
        if ($parent -eq $dir -or [string]::IsNullOrWhiteSpace($parent)) {
            break
        }
        $dir = $parent
    }
    return $null
}

$RepoRoot = Find-RepoRoot -StartDir $PSScriptRoot
if (-not $RepoRoot) {
    Write-Host "[ERROR] 从脚本目录向上未找到 .git 仓库根目录: $PSScriptRoot" -ForegroundColor Red
    exit 3
}

# 公开快照排除规则（基于正则匹配相对路径，使用 / 分隔符）
# 仅剔除含凭证/密码/私人同步配置的插件及索引，其余 .obsidian 主题与普通插件均保留
$PublicExcludePatterns = @(
    '(^|/)(\.obsidian)/plugins/nutstore-sync/',
    '(^|/)(\.obsidian)/plugins/obsidian-sync-vault-v0\.7\.1/',
    '(^|/)(\.obsidian)/plugins/copilot/',
    '(^|/)(\.obsidian)/plugins/remotely-save/',
    '(^|/)(\.obsidian)/copilot-index-[^/]+\.json$'
)

function Test-PublicExcluded {
    param([string]$RelativePath)
    foreach ($pat in $PublicExcludePatterns) {
        if ($RelativePath -match $pat) {
            return $true
        }
    }
    return $false
}

function Invoke-PublicSnapshot {
    param(
        [switch]$DryRun
    )

    $remotes = @(git remote)
    if ($remotes -notcontains $PublicRemote) {
        Write-Host "[WARN] 未配置公开远程仓库 '$PublicRemote'，跳过公开快照。" -ForegroundColor Yellow
        return 0
    }

    $tmpIndex = Join-Path ([System.IO.Path]::GetTempPath()) ("conlang-pub-index-" + [guid]::NewGuid().ToString('N'))
    $prevIndexEnv = $env:GIT_INDEX_FILE
    $prevAuthorEmail = $env:GIT_AUTHOR_EMAIL
    $prevCommitterEmail = $env:GIT_COMMITTER_EMAIL
    $prevAuthorName = $env:GIT_AUTHOR_NAME
    $prevCommitterName = $env:GIT_COMMITTER_NAME

    try {
        $allFiles = @(git -c core.quotepath=false ls-tree -r --name-only HEAD)
        if ($LASTEXITCODE -ne 0) { return $LASTEXITCODE }

        $excluded = New-Object System.Collections.Generic.List[string]
        $includedCount = 0
        foreach ($f in $allFiles) {
            if (Test-PublicExcluded $f) {
                $excluded.Add($f)
            } else {
                $includedCount++
            }
        }

        Write-Host "[PUBLIC SNAPSHOT] 共 $($allFiles.Count) 个追踪文件 -> 保留 $includedCount 个，排除 $($excluded.Count) 个敏感/同步文件。" -ForegroundColor Cyan
        $excludedDirs = $excluded | ForEach-Object {
            if ($_ -match '^([^/]+/\.obsidian/plugins/[^/]+)/') { $matches[1] + '/' }
            elseif ($_ -match '^([^/]+/\.obsidian/copilot-index-[^/]+\.json)$') { $matches[1] }
            else { $_ }
        } | Sort-Object -Unique
        foreach ($d in $excludedDirs) {
            Write-Host "  - 已排除: $d" -ForegroundColor DarkGray
        }

        if ($DryRun) {
            Write-Host "[OK] public-preview 完成（未推送、未修改任何文件）。" -ForegroundColor Green
            return 0
        }

        # 使用临时 index 从 HEAD 构建干净树对象，完全不碰工作区与文件时间戳
        $env:GIT_INDEX_FILE = $tmpIndex
        git read-tree HEAD
        if ($LASTEXITCODE -ne 0) { return $LASTEXITCODE }

        # 通过无 BOM 二进制文件 + cmd 重定向喂给 git update-index -z，彻底避免 PowerShell 管道编码/BOM 导致首项漏删
        if ($excluded.Count -gt 0) {
            $tmpList = Join-Path ([System.IO.Path]::GetTempPath()) ("conlang-pub-excl-" + [guid]::NewGuid().ToString('N') + ".bin")
            try {
                $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                $excludedBytes = $utf8NoBom.GetBytes(($excluded -join "`0") + "`0")
                [System.IO.File]::WriteAllBytes($tmpList, $excludedBytes)
                cmd /c "git update-index -z --force-remove --stdin < `"$tmpList`""
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "[ERROR] 从临时 index 排除文件失败，退出码: $LASTEXITCODE" -ForegroundColor Red
                    return $LASTEXITCODE
                }
            }
            finally {
                if (Test-Path -LiteralPath $tmpList) {
                    Remove-Item -LiteralPath $tmpList -Force -ErrorAction SilentlyContinue
                }
            }
        }

        $treeHash = (git write-tree).Trim()
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($treeHash)) {
            Write-Host "[ERROR] git write-tree 失败。" -ForegroundColor Red
            return 1
        }

        # 安全断言：确认最终树对象中没有任何命中排除规则的文件
        $leaked = @(git -c core.quotepath=false ls-tree -r --name-only $treeHash | Where-Object { Test-PublicExcluded $_ })
        if ($leaked.Count -gt 0) {
            Write-Host "[ERROR] 安全校验失败：快照树中仍残留 $($leaked.Count) 个应排除文件，已中止推送！" -ForegroundColor Red
            foreach ($lk in $leaked) { Write-Host "  ! $lk" -ForegroundColor Red }
            return 1
        }

        $snapMsg = "snapshot: $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
        $authorName = (git config --get user.name)
        if ([string]::IsNullOrWhiteSpace($authorName)) { $authorName = 'lyolili' }

        # 显式使用 GitHub noreply 邮箱生成无父节点的孤立根提交
        $env:GIT_AUTHOR_NAME = $authorName
        $env:GIT_COMMITTER_NAME = $authorName
        $env:GIT_AUTHOR_EMAIL = $PublicEmail
        $env:GIT_COMMITTER_EMAIL = $PublicEmail

        $snapCommit = (git commit-tree $treeHash -m $snapMsg).Trim()
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($snapCommit)) {
            Write-Host "[ERROR] git commit-tree 失败。" -ForegroundColor Red
            return 1
        }

        # 推送时清除临时 GIT_INDEX_FILE
        if ($null -eq $prevIndexEnv) {
            Remove-Item Env:GIT_INDEX_FILE -ErrorAction SilentlyContinue
        } else {
            $env:GIT_INDEX_FILE = $prevIndexEnv
        }

        Write-Host "[PUBLIC] 正在推送单 commit 快照 ($($snapCommit.Substring(0,7))) 到 $PublicRemote/$PublicBranch ..." -ForegroundColor Cyan
        git push $PublicRemote "${snapCommit}:refs/heads/$PublicBranch" --force
        $pushCode = $LASTEXITCODE
        if ($pushCode -ne 0) {
            Write-Host "[ERROR] 公开快照推送失败，退出码: $pushCode" -ForegroundColor Red
            return $pushCode
        }
        Write-Host "[OK] 公开快照推送完成（仅保留最新 1 条 commit）。" -ForegroundColor Green
        return 0
    }
    finally {
        if ($null -eq $prevIndexEnv) { Remove-Item Env:GIT_INDEX_FILE -ErrorAction SilentlyContinue } else { $env:GIT_INDEX_FILE = $prevIndexEnv }
        if ($null -eq $prevAuthorEmail) { Remove-Item Env:GIT_AUTHOR_EMAIL -ErrorAction SilentlyContinue } else { $env:GIT_AUTHOR_EMAIL = $prevAuthorEmail }
        if ($null -eq $prevCommitterEmail) { Remove-Item Env:GIT_COMMITTER_EMAIL -ErrorAction SilentlyContinue } else { $env:GIT_COMMITTER_EMAIL = $prevCommitterEmail }
        if ($null -eq $prevAuthorName) { Remove-Item Env:GIT_AUTHOR_NAME -ErrorAction SilentlyContinue } else { $env:GIT_AUTHOR_NAME = $prevAuthorName }
        if ($null -eq $prevCommitterName) { Remove-Item Env:GIT_COMMITTER_NAME -ErrorAction SilentlyContinue } else { $env:GIT_COMMITTER_NAME = $prevCommitterName }
        if (Test-Path -LiteralPath $tmpIndex) {
            Remove-Item -LiteralPath $tmpIndex -Force -ErrorAction SilentlyContinue
        }
    }
}

if ($Action -eq 'help') {
    @"
用法:
  .\同步\sync-git.ps1 <action> [options]

Actions:
  status          查看当前工作区变更和待推送提交（只读）
  push            自动暂存全部变更、提交并推送私有主库 origin，随后自动同步干净的单 commit 快照到公开库 public
  public          仅推送当前 HEAD 的干净单 commit 快照到公开库 public
  public-preview  只读预览公开快照将保留/排除的文件清单（不推送）
  help            显示此帮助信息

常用参数:
  -Message <text>   指定私有主库 commit message（默认: vault sync: YYYY-MM-DD HH:mm）
  -SkipPublic       push 时跳过公开快照推送
"@ | Write-Host
    exit 0
}

$gitCmd = Get-Command 'git' -ErrorAction SilentlyContinue
if (-not $gitCmd) {
    Write-Host "[ERROR] 未检测到 git。" -ForegroundColor Red
    exit 2
}

if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot '.git'))) {
    Write-Host "[ERROR] 仓库根目录未初始化 Git: $RepoRoot" -ForegroundColor Red
    exit 3
}

Push-Location -LiteralPath $RepoRoot
try {
    if ($Action -eq 'status') {
        Write-Host "[GIT STATUS] $RepoRoot" -ForegroundColor Cyan
        git status -sb
        exit $LASTEXITCODE
    }

    if ($Action -eq 'public-preview') {
        $code = Invoke-PublicSnapshot -DryRun
        exit $code
    }

    if ($Action -eq 'public') {
        $code = Invoke-PublicSnapshot
        exit $code
    }

    $dirty = @(git status --porcelain)
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    if ($dirty.Count -gt 0) {
        if ([string]::IsNullOrWhiteSpace($Message)) {
            $Message = "vault sync: $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
        }
        Write-Host "[GIT] 检测到 $($dirty.Count) 项变更，正在暂存并提交..." -ForegroundColor Cyan
        git add -A
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

        git commit -m $Message
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } else {
        Write-Host "[GIT] 工作区无未提交变更。" -ForegroundColor Green
    }

    $ahead = 0
    $upstream = git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($upstream)) {
        $aheadRaw = git rev-list --count "$upstream..HEAD" 2>$null
        if ($LASTEXITCODE -eq 0) {
            $ahead = [int]$aheadRaw
        }
    } else {
        $ahead = 1
    }

    if ($ahead -gt 0) {
        Write-Host "[GIT] 正在推送到远程仓库..." -ForegroundColor Cyan
        git push
        $pushCode = $LASTEXITCODE
        if ($pushCode -ne 0) {
            Write-Host "[ERROR] git push 失败，退出码: $pushCode" -ForegroundColor Red
            exit $pushCode
        }
        Write-Host "[OK] Git 推送完成。" -ForegroundColor Green
    } else {
        Write-Host "[OK] 本地已与远程仓库同步，无需推送。" -ForegroundColor Green
    }

    if (-not $SkipPublic) {
        $pubCode = Invoke-PublicSnapshot
        if ($pubCode -ne 0) {
            exit $pubCode
        }
    }

    exit 0
}
finally {
    Pop-Location
}
