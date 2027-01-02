$ErrorActionPreference = "Stop"
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $OutputEncoding

$cases = @(
    @{ Text = "看看 Proto 阶段这个词根是否值得造"; Stage = "proto"; Rules = @("wordbuilding") },
    @{ Text = "分析 Classic 阶段的音变和拼写"; Stage = "classic"; Rules = @("phonology") },
    @{ Text = "比较 Proto 和 Classic 阶段的音变"; Stage = "unspecified"; Rules = @("phonology", "stage_evolution") },
    @{ Text = "检查我点名的词表错链漏链"; Stage = "unspecified"; Rules = @("wordlists", "audit") },
    @{ Text = "比较古典语言的词源"; Stage = "unspecified"; Rules = @("etymology") },
    @{ Text = "看看 Classic 这个借词是否合理"; Stage = "classic"; Rules = @("wordbuilding", "etymology") },
    @{ Text = "修改造词计划的格式"; Stage = "unspecified"; Rules = @("wordbuilding", "wordlists", "maintenance") },
    @{ Text = "审查所有提示词 skill 和 hook 是否冲突"; Stage = "unspecified"; Rules = @("assistant_discipline", "maintenance", "audit") },
    @{ Text = "继续"; Stage = "unspecified"; Rules = @() }
)

$gate = Join-Path $PSScriptRoot "preflight-skill-gate.ps1"
$claudeHook = Join-Path $PSScriptRoot "claude-hook.py"
$outputParser = Join-Path $PSScriptRoot "parse-preflight-output.ps1"
$projectRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..\..")).Path
$fallbackOnlyReads = @(
    ".agents/guides/INDEX.md"
)

foreach ($case in $cases) {
    $ps = & powershell -NoProfile -ExecutionPolicy Bypass -File $gate -TaskText $case.Text | ConvertFrom-Json

    if ($ps.inferred_stage -ne $case.Stage) {
        throw "PowerShell stage mismatch for '$($case.Text)': $($ps.inferred_stage)"
    }

    if ($ps.PSObject.Properties.Name -contains "required_live_files") {
        throw "PowerShell hook must not inject live business files"
    }

    foreach ($rule in $case.Rules) {
        if ($rule -notin @($ps.matched_rules)) {
            throw "PowerShell missing rule '$rule' for '$($case.Text)'"
        }
    }

    foreach ($read in @($ps.required_reads)) {
        $resolvedRead = Join-Path $projectRoot $read
        if (-not (Test-Path -LiteralPath $resolvedRead)) {
            throw "PowerShell routed to missing file '$read' for '$($case.Text)'"
        }
    }

    foreach ($fallbackRead in $fallbackOnlyReads) {
        if ($fallbackRead -in @($ps.required_reads)) {
            throw "PowerShell should reserve fallback read '$fallbackRead' for hook failure"
        }
    }

    $payload = @{ prompt = $case.Text } | ConvertTo-Json -Compress
    $claude = $payload | python $claudeHook | ConvertFrom-Json
    $context = $claude.hookSpecificOutput.additionalContext

    if ($context -notmatch "inferred_stage=$($case.Stage)") {
        throw "Claude stage mismatch for '$($case.Text)'"
    }

    foreach ($rule in $case.Rules) {
        if ($context -notmatch [regex]::Escape($rule)) {
            throw "Claude missing rule '$rule' for '$($case.Text)'"
        }
    }

    foreach ($read in @($ps.required_reads)) {
        if ($context -notmatch [regex]::Escape($read)) {
            throw "Claude missing required read '$read' for '$($case.Text)'"
        }
    }

    if ($context -match "实时任务文件|required_live_files") {
        throw "Claude hook must not inject live business files"
    }
}

$sampleJson = & powershell -NoProfile -ExecutionPolicy Bypass -File $gate -TaskText "比较 Proto 和 Classic 阶段的音变"
$parsedOutput = $sampleJson | & powershell -NoProfile -ExecutionPolicy Bypass -File $outputParser
$expectedMarkers = @(
    "===HOOK_STAGE===unspecified",
    "===HOOK_RULES===phonology, stage_evolution",
    "===HOOK_READS==="
)

foreach ($marker in $expectedMarkers) {
    if (-not (@($parsedOutput) | Where-Object { $_ -like "$marker*" })) {
        throw "Bash output parser missing marker '$marker'"
    }
}

$aliasCheck = & powershell -NoProfile -ExecutionPolicy Bypass -File $gate -Prompt "看看 Proto 阶段这个词根是否值得造" | ConvertFrom-Json
if ($aliasCheck.inferred_stage -ne "proto" -or ("wordbuilding" -notin @($aliasCheck.matched_rules))) {
    throw "PowerShell -Prompt alias check failed"
}

$mythCheck = & powershell -NoProfile -ExecutionPolicy Bypass -File $gate -TaskText "润色一段创世神话故事" | ConvertFrom-Json
if ($mythCheck.message -notmatch "Conlang神话灵感/AGENTS\.md") {
    throw "PowerShell myth local scope hint missing"
}

Write-Output "preflight regression tests passed: $($cases.Count) cases + alias + myth hint"
