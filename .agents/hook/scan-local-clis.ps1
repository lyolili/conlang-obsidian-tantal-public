param(
    [string]$OutputPath = ""
)

$ErrorActionPreference = "Stop"

function Resolve-CommandPath {
    param([string]$Name)

    $command = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $command) {
        return $null
    }

    return [ordered]@{
        name = $command.Name
        source = $command.Source
        command_type = $command.CommandType.ToString()
    }
}

$profileRoot = [Environment]::GetFolderPath("UserProfile")
$localAppData = [Environment]::GetFolderPath("LocalApplicationData")
$roamingAppData = [Environment]::GetFolderPath("ApplicationData")
$programFilesX86 = [Environment]::GetFolderPath("ProgramFilesX86")
$projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path

$candidates = @(
    [ordered]@{
        id = "claude"
        kind = "agent"
        commands = @("claude")
        config_roots = @(
            (Join-Path $profileRoot ".claude"),
            (Join-Path $localAppData "claude-cli-nodejs")
        )
        notes = "Claude Code / Claude CLI"
    },
    [ordered]@{
        id = "codex"
        kind = "agent"
        commands = @("codex")
        config_roots = @(
            (Join-Path $profileRoot ".codex"),
            (Join-Path $localAppData "OpenAI\Codex\bin")
        )
        notes = "OpenAI Codex CLI / desktop runtime"
    },
    [ordered]@{
        id = "ccr"
        kind = "helper"
        commands = @("ccr")
        config_roots = @((Join-Path $profileRoot ".claude-code-router"))
        notes = "Claude Code Router"
    },
    [ordered]@{
        id = "deepcode"
        kind = "agent"
        commands = @("deepcode")
        config_roots = @()
        notes = "@vegamo/deepcode-cli"
    },
    [ordered]@{
        id = "dsh"
        kind = "agent"
        commands = @("dsh")
        config_roots = @((Join-Path $profileRoot ".dsh"))
        notes = "DeepSeek Harness"
    },
    [ordered]@{
        id = "hermes"
        kind = "agent"
        commands = @("hermes", "hermes-web-ui")
        config_roots = @((Join-Path $localAppData "hermes"))
        notes = "Hermes Agent"
    },
    [ordered]@{
        id = "kimi"
        kind = "agent"
        commands = @("kimi")
        config_roots = @((Join-Path $profileRoot ".kimi-code"))
        notes = "Kimi Code"
    },
    [ordered]@{
        id = "opencode"
        kind = "agent"
        commands = @("opencode")
        config_roots = @(
            (Join-Path $localAppData "opencode-config"),
            (Join-Path $roamingAppData "ai.opencode.desktop")
        )
        notes = "OpenCode"
    },
    [ordered]@{
        id = "pi"
        kind = "agent"
        commands = @("pi")
        config_roots = @()
        notes = "Pi coding agent"
    },
    [ordered]@{
        id = "reasonix"
        kind = "agent"
        commands = @("reasonix")
        config_roots = @(
            (Join-Path $localAppData "dev.reasonix.desktop"),
            (Join-Path $programFilesX86 "Reasonix")
        )
        notes = "Reasonix"
    },
    [ordered]@{
        id = "cursor"
        kind = "agent"
        commands = @("cursor")
        config_roots = @(
            (Join-Path $programFilesX86 "cursor"),
            (Join-Path $roamingAppData "Cursor")
        )
        notes = "Cursor"
    },
    [ordered]@{
        id = "trae"
        kind = "agent"
        commands = @("Trae")
        config_roots = @(
            (Join-Path $programFilesX86 "Trae"),
            (Join-Path $roamingAppData "Trae")
        )
        notes = "Trae"
    },
    [ordered]@{
        id = "trae-cn"
        kind = "agent"
        commands = @("Trae CN")
        config_roots = @(
            (Join-Path $programFilesX86 "Trae CN"),
            (Join-Path $roamingAppData "Trae CN")
        )
        notes = "Trae CN"
    },
    [ordered]@{
        id = "github-copilot"
        kind = "agent"
        commands = @("github-copilot")
        config_roots = @()
        config_globs = @(
            [ordered]@{ root = (Join-Path $profileRoot ".vscode\extensions"); filter = "github.copilot*" },
            [ordered]@{ root = (Join-Path $profileRoot ".trae\extensions"); filter = "github.copilot*" }
        )
        notes = "GitHub Copilot"
    }
)

$detected = @()

foreach ($candidate in $candidates) {
    $resolved = @()
    foreach ($commandName in $candidate.commands) {
        $hit = Resolve-CommandPath -Name $commandName
        if ($null -ne $hit) {
            $resolved += $hit
        }
    }

    $existingConfigRoots = @(
        $candidate.config_roots |
            Where-Object { $_ -and (Test-Path -LiteralPath $_) }
    )

    foreach ($spec in @($candidate.config_globs)) {
        if ($null -eq $spec -or -not (Test-Path -LiteralPath $spec.root)) {
            continue
        }
        $existingConfigRoots += @(
            Get-ChildItem -LiteralPath $spec.root -Directory -Filter $spec.filter -ErrorAction SilentlyContinue |
                Select-Object -ExpandProperty FullName
        )
    }

    $existingConfigRoots = @($existingConfigRoots | Sort-Object -Unique)
    if ($resolved.Count -eq 0 -and $existingConfigRoots.Count -eq 0) {
        continue
    }

    $detected += [ordered]@{
        id = $candidate.id
        kind = $candidate.kind
        commands = @($candidate.commands)
        resolved_commands = @($resolved)
        config_roots = @($existingConfigRoots)
        notes = $candidate.notes
    }
}

$result = [ordered]@{
    generated_at = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssK")
    scope = "AI agent products and related helpers detected for $projectRoot"
    agent_count = @($detected | Where-Object { $_.kind -eq "agent" }).Count
    helper_count = @($detected | Where-Object { $_.kind -eq "helper" }).Count
    detected_clis = @($detected)
}

$json = $result | ConvertTo-Json -Depth 6

if (-not [string]::IsNullOrWhiteSpace($OutputPath)) {
    Set-Content -LiteralPath $OutputPath -Value $json -Encoding UTF8
}

Write-Output $json
