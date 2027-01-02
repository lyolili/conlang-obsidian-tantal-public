<#
.SYNOPSIS
    将整个 Conlang-obsidian 文件夹与 Google Drive 增量同步（基于 rclone）。

.DESCRIPTION
    为 AI Agent 与人工日常使用设计的非交互式同步脚本：
      - doctor : 检查 rclone 安装与 Google Drive 授权状态
      - status : 只读预览本地 -> 云盘的增量变更（dry-run）
      - push   : 将本地整个文件夹同步到云盘，旧版/删除文件自动归档到云盘 _history
      - pull   : 从云盘拉取到本地（需显式加 -Force，且本地被覆盖文件会备份到临时目录）
      - help   : 显示帮助

.EXAMPLE
    .\sync-gdrive.ps1 doctor
    .\sync-gdrive.ps1 status
    .\sync-gdrive.ps1 push
    .\sync-gdrive.ps1 pull -Force
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('status', 'push', 'pull', 'doctor', 'help')]
    [string]$Action = 'status',

    [string]$RemoteName = $(if ($env:CONLANG_GDRIVE_REMOTE) { $env:CONLANG_GDRIVE_REMOTE } else { 'gdrive' }),
    [string]$RemoteFolder = $(if ($env:CONLANG_GDRIVE_FOLDER) { $env:CONLANG_GDRIVE_FOLDER } else { 'Conlang-obsidian' }),
    [string]$HistoryFolder = '_history/Conlang-obsidian',

    [switch]$NoHistory,
    [switch]$Force,
    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# 确保中文路径与输出在 Windows PowerShell 5.1 / 7+ 中均为 UTF-8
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

function Find-IgnoreFile {
    param([string]$ScriptDir, [string]$RootDir)
    $candidates = @(
        (Join-Path $ScriptDir '.gdriveignore'),
        (Join-Path $RootDir '同步\.gdriveignore'),
        (Join-Path $RootDir '.gdriveignore')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) {
            return $c
        }
    }
    $found = Get-ChildItem -LiteralPath $RootDir -Filter '.gdriveignore' -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\\.git(\\|$)' -and $_.FullName -notmatch '\\\.trash(\\|$)' } |
        Select-Object -First 1
    if ($found) {
        return $found.FullName
    }
    return (Join-Path $ScriptDir '.gdriveignore')
}

$LocalRoot = Find-RepoRoot -StartDir $PSScriptRoot
if (-not $LocalRoot) {
    Write-Host "[ERROR] 从脚本目录向上未找到 .git 仓库根目录: $PSScriptRoot" -ForegroundColor Red
    exit 3
}
$IgnoreFile = Find-IgnoreFile -ScriptDir $PSScriptRoot -RootDir $LocalRoot
$RemoteTarget = "${RemoteName}:${RemoteFolder}"

function Show-Usage {
    @"
用法:
  .\同步\sync-gdrive.ps1 <action> [options]

Actions:
  doctor    检查 rclone 是否安装以及 Google Drive (${RemoteName}:) 授权是否有效
  status    预览本地 -> 云盘的变更清单（只读，不修改任何文件）
  push      增量同步本地整个文件夹到谷歌云盘（旧文件归档至 ${RemoteName}:${HistoryFolder}/<时间戳>）
  pull      从谷歌云盘同步覆盖本地（须传 -Force，被覆盖/删除的本地文件会备份到系统临时目录）
  help      显示此帮助信息

常用参数:
  -RemoteName <name>     rclone 配置名，默认 gdrive（也可用环境变量 CONLANG_GDRIVE_REMOTE）
  -RemoteFolder <path>   云盘目标目录，默认 Conlang-obsidian（也可用 CONLANG_GDRIVE_FOLDER）
  -NoHistory             push 时不归档旧文件到 _history（直接覆盖/删除）
  -Force                 pull 时确认执行覆盖
  -Quiet                 减少逐文件日志输出
"@ | Write-Host
}

function Get-RclonePath {
    $cmd = Get-Command 'rclone' -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }

    $fallbackPaths = @(
        "$env:LOCALAPPDATA\Microsoft\WinGet\Links\rclone.exe",
        "$env:ProgramFiles\rclone\rclone.exe"
    )
    foreach ($p in $fallbackPaths) {
        if ($p -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }

    Write-Host "[ERROR] 未检测到 rclone。" -ForegroundColor Red
    Write-Host "请先安装 rclone（推荐在终端执行）：" -ForegroundColor Yellow
    Write-Host "  winget install Rclone.Rclone"
    Write-Host "安装后重新打开终端，再运行: rclone config"
    return $null
}

function Test-RemoteConfigured {
    param([string]$RcloneExe, [string]$Name)
    $remotes = & $RcloneExe listremotes 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] 无法读取 rclone remote 列表：$remotes" -ForegroundColor Red
        return $false
    }
    $expected = "${Name}:"
    if ($remotes -contains $expected) {
        return $true
    }
    Write-Host "[ERROR] 未找到名为 '$Name' 的 rclone 配置。" -ForegroundColor Red
    Write-Host "当前已配置 remote: $($remotes -join ', ')"
    Write-Host "请运行 'rclone config' 新建名为 '$Name'、类型为 'drive' (Google Drive) 的配置。" -ForegroundColor Yellow
    return $false
}

function Build-CommonArgs {
    $args = @(
        '--fast-list',
        '--transfers', '4',
        '--checkers', '8',
        '--stats', '0'
    )
    if (Test-Path -LiteralPath $IgnoreFile) {
        $args += @('--exclude-from', $IgnoreFile)
    }
    if (-not $Quiet) {
        $args += '-v'
    }
    return $args
}

if ($Action -eq 'help') {
    Show-Usage
    exit 0
}

$rcloneExe = Get-RclonePath
if (-not $rcloneExe) {
    exit 2
}

if ($Action -eq 'doctor') {
    Write-Host "[OK] rclone 路径: $rcloneExe" -ForegroundColor Green
    $ver = (& $rcloneExe version | Select-Object -First 1)
    Write-Host "[OK] 版本: $ver" -ForegroundColor Green

    if (-not (Test-RemoteConfigured -RcloneExe $rcloneExe -Name $RemoteName)) {
        exit 3
    }
    Write-Host "[OK] 已找到 remote: ${RemoteName}:" -ForegroundColor Green

    Write-Host "[INFO] 正在测试 Google Drive 连通性与授权..."
    $probe = & $rcloneExe lsd "${RemoteName}:" --max-depth 1 --contimeout 15s 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] Google Drive 连接或授权失败：" -ForegroundColor Red
        $probe | Write-Host
        Write-Host "可尝试运行: rclone config reconnect ${RemoteName}:" -ForegroundColor Yellow
        exit 4
    }
    Write-Host "[OK] Google Drive 授权有效，可以正常同步到 $RemoteTarget" -ForegroundColor Green
    if (Test-Path -LiteralPath $IgnoreFile) {
        Write-Host "[OK] 忽略规则文件: $IgnoreFile" -ForegroundColor Green
    } else {
        Write-Host "[WARN] 未找到 .gdriveignore，将同步全部文件。" -ForegroundColor Yellow
    }
    exit 0
}

if (-not (Test-RemoteConfigured -RcloneExe $rcloneExe -Name $RemoteName)) {
    exit 3
}

$commonArgs = Build-CommonArgs

switch ($Action) {
    'status' {
        Write-Host "[STATUS] 预览变更: $LocalRoot -> $RemoteTarget (dry-run)" -ForegroundColor Cyan
        $cmdArgs = @('sync', $LocalRoot, $RemoteTarget, '--dry-run') + $commonArgs
        & $rcloneExe @cmdArgs
        exit $LASTEXITCODE
    }

    'push' {
        $timestamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
        $cmdArgs = @('sync', $LocalRoot, $RemoteTarget) + $commonArgs
        if (-not $NoHistory) {
            $backupTarget = "${RemoteName}:${HistoryFolder}/${timestamp}"
            $cmdArgs += @('--backup-dir', $backupTarget)
            Write-Host "[PUSH] 开始同步: $LocalRoot -> $RemoteTarget (旧版本归档至 $backupTarget)" -ForegroundColor Cyan
        } else {
            Write-Host "[PUSH] 开始同步: $LocalRoot -> $RemoteTarget (未启用历史归档)" -ForegroundColor Cyan
        }

        & $rcloneExe @cmdArgs
        $code = $LASTEXITCODE
        if ($code -eq 0) {
            Write-Host "[OK] 同步到 Google Drive 完成。" -ForegroundColor Green
        } else {
            Write-Host "[ERROR] 同步失败，退出码: $code" -ForegroundColor Red
            Write-Host "若提示 invalid_grant / token expired，请先运行以下命令刷新授权：" -ForegroundColor Yellow
            Write-Host "  & `"$rcloneExe`" config reconnect ${RemoteName}:" -ForegroundColor Yellow
        }
        exit $code
    }

    'pull' {
        if (-not $Force) {
            Write-Host "[BLOCKED] pull 会用云盘内容同步本地目录，可能覆盖本地未推送的修改。" -ForegroundColor Yellow
            Write-Host "请先确认云盘内容无误后，加上 -Force 执行："
            Write-Host "  .\sync-gdrive.ps1 pull -Force"
            exit 5
        }

        $timestamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
        $localBackup = Join-Path $env:TEMP "Conlang-obsidian-pull-backup\$timestamp"
        $cmdArgs = @('sync', $RemoteTarget, $LocalRoot) + $commonArgs + @('--backup-dir', $localBackup)
        Write-Host "[PULL] 开始拉取: $RemoteTarget -> $LocalRoot (本地被覆盖文件将备份至 $localBackup)" -ForegroundColor Cyan

        & $rcloneExe @cmdArgs
        $code = $LASTEXITCODE
        if ($code -eq 0) {
            Write-Host "[OK] 从 Google Drive 拉取完成。" -ForegroundColor Green
        } else {
            Write-Host "[ERROR] 拉取失败，退出码: $code" -ForegroundColor Red
        }
        exit $code
    }
}
