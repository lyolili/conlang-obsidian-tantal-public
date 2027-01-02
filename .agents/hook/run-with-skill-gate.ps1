param(
    [Parameter(Mandatory = $true)]
    [string]$TaskText,

    [switch]$Enforce,

    [string]$CliName = "",

    [string]$CommandLine = "",

    [string]$Executable = "",

    [string[]]$Arguments = @()
)

$ErrorActionPreference = "Stop"

function Get-FirstToken {
    param([string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ""
    }

    return ($Text -split "\s+")[0].Trim()
}

function Get-RegistryCli {
    param(
        [string]$RequestedCli,
        [string]$ExecutableName,
        [string]$CommandLineText
    )

    $registryPath = Join-Path $PSScriptRoot "cli-registry.json"
    if (-not (Test-Path -LiteralPath $registryPath)) {
        return $null
    }

    try {
        $registry = Get-Content -Raw -LiteralPath $registryPath | ConvertFrom-Json
    }
    catch {
        Write-Warning "Ignoring unreadable optional CLI registry: $registryPath"
        return $null
    }

    $candidates = New-Object 'System.Collections.Generic.List[string]'

    foreach ($value in @($RequestedCli, $ExecutableName, (Get-FirstToken -Text $CommandLineText))) {
        if (-not [string]::IsNullOrWhiteSpace($value)) {
            $candidates.Add($value.ToLowerInvariant())
        }
    }

    foreach ($cli in $registry.detected_clis) {
        foreach ($candidate in $candidates) {
            if ($cli.id.ToLowerInvariant() -eq $candidate) {
                return $cli
            }

            foreach ($commandName in $cli.commands) {
                if ($commandName.ToLowerInvariant() -eq $candidate) {
                    return $cli
                }
            }
        }
    }

    return $null
}

$gatePath = Join-Path $PSScriptRoot "preflight-skill-gate.ps1"
$gateJson = & powershell -NoProfile -ExecutionPolicy Bypass -File $gatePath -TaskText $TaskText
$gate = $gateJson | ConvertFrom-Json
$registryCli = Get-RegistryCli -RequestedCli $CliName -ExecutableName $Executable -CommandLineText $CommandLine

Write-Host ""
Write-Host "[Conlang Skill Gate]"
Write-Host "Task: $TaskText"
Write-Host "Stage: $($gate.inferred_stage)"

if ($null -ne $registryCli) {
    Write-Host "CLI: $($registryCli.id)"
}

if ($gate.matched_rules.Count -gt 0) {
    Write-Host "Matched rules: $($gate.matched_rules -join ', ')"
}
else {
    Write-Host "Matched rules: none"
}

Write-Host "Required reads:"
foreach ($path in $gate.required_reads) {
    Write-Host "  - $path"
}
Write-Host "Live target: resolve from the user's exact wording and current repository state"
Write-Host "Method order: 用户本轮指令与实时目标 -> 实时相关文件 -> skill -> AGENTS.md -> 记忆"
Write-Host "Wordbuilding order: 是否值得单词化 -> 具体经验画面 -> 语义边界 -> 现有词根承接 -> 派生取舍 -> (仅获授意后)词形评估"
Write-Host ""

$env:CONLANG_SKILL_GATE_TASK = $TaskText
$env:CONLANG_SKILL_GATE_STAGE = $gate.inferred_stage
$env:CONLANG_SKILL_GATE_MATCHED_RULES = ($gate.matched_rules -join ",")
$env:CONLANG_SKILL_GATE_REQUIRED_READS = ($gate.required_reads -join [Environment]::NewLine)
$env:CONLANG_SKILL_GATE_ACTIVE_CLI = ""
$env:CONLANG_SKILL_GATE_ACTIVE_CLI_PATH = ""

if ($null -ne $registryCli) {
    $env:CONLANG_SKILL_GATE_ACTIVE_CLI = $registryCli.id

    if ($registryCli.resolved_commands.Count -gt 0) {
        $env:CONLANG_SKILL_GATE_ACTIVE_CLI_PATH = $registryCli.resolved_commands[0].source
    }
}

if ($Enforce) {
    Write-Host "Enforce mode: stop here until the required files have been read."
    exit 2
}

if (-not [string]::IsNullOrWhiteSpace($CommandLine)) {
    & powershell -NoProfile -ExecutionPolicy Bypass -Command $CommandLine
    exit $LASTEXITCODE
}

if ([string]::IsNullOrWhiteSpace($Executable)) {
    Write-Host "No command was provided. Use the required reads above as the preflight checklist."
    exit 0
}

& $Executable @Arguments
exit $LASTEXITCODE
