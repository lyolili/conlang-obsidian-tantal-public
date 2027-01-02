param(
    [Alias("Prompt")]
    [string]$TaskText = "",
    [switch]$Enforce
)

$ErrorActionPreference = "Stop"

function Add-UniquePath {
    param(
        [System.Collections.Generic.List[string]]$List,
        [string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return
    }

    if (-not $List.Contains($Path)) {
        $List.Add($Path)
    }
}

function Get-InferredStage {
    param(
        [string]$Text,
        $StagePatterns
    )

    $lower = $Text.ToLowerInvariant()
    $stageHits = New-Object 'System.Collections.Generic.List[string]'

    foreach ($prop in $StagePatterns.PSObject.Properties) {
        if ($lower -match $prop.Value) {
            $stageHits.Add($prop.Name)
        }
    }

    if ($stageHits.Count -eq 1) {
        return $stageHits[0]
    }

    return "unspecified"
}

function Test-CrossStageTask {
    param(
        [string]$Text,
        $StagePatterns
    )

    $lower = $Text.ToLowerInvariant()
    $count = 0

    foreach ($prop in $StagePatterns.PSObject.Properties) {
        if ($lower -match $prop.Value) {
            $count++
        }
    }

    return ($count -gt 1)
}

$mapPath = Join-Path $PSScriptRoot "required-skill-map.json"
$map = Get-Content -Raw -LiteralPath $mapPath | ConvertFrom-Json
$stage = Get-InferredStage -Text $TaskText -StagePatterns $map.stage_patterns
$crossStage = Test-CrossStageTask -Text $TaskText -StagePatterns $map.stage_patterns
$requiredReads = New-Object 'System.Collections.Generic.List[string]'
$matchedRules = New-Object 'System.Collections.Generic.List[string]'

foreach ($path in $map.always_read) {
    Add-UniquePath -List $requiredReads -Path $path
}

foreach ($rule in $map.rules) {
    $matched = ($crossStage -and $rule.name -eq "stage_evolution")

    if (-not $matched) {
        foreach ($pattern in $rule.patterns) {
            if ($TaskText -match [regex]::Escape($pattern)) {
                $matched = $true
                break
            }
        }
    }

    if (-not $matched) {
        continue
    }

    Add-UniquePath -List $matchedRules -Path $rule.name

    if ($rule.PSObject.Properties.Name -contains "skills") {
        foreach ($skill in $rule.skills) {
            Add-UniquePath -List $requiredReads -Path $skill
        }
    }
}

$localHints = New-Object 'System.Collections.Generic.List[string]'
if ($map.PSObject.Properties.Name -contains "local_scope_hints") {
    foreach ($hint in $map.local_scope_hints) {
        if ($TaskText -match $hint.pattern) {
            Add-UniquePath -List $localHints -Path $hint.note
        }
    }
}

$message = if ($matchedRules.Count -gt 0) {
    "若当前会话尚未读取这些规则和 skill，请先读取，再识别并打开用户本轮点名的实时目标；hook 不选择业务文件。"
}
else {
    "未命中特定业务规则；若当前会话尚未读取核心规则请先读取，并从用户原话和实时结构识别目标。"
}

if ($localHints.Count -gt 0) {
    $message = ($message + " " + ($localHints -join " ")).Trim()
}

$result = [ordered]@{
    allow = (-not $Enforce)
    inferred_stage = $stage
    matched_rules = @($matchedRules)
    required_reads = @($requiredReads)
    message = $message
}

$json = $result | ConvertTo-Json -Depth 6
Write-Output $json

if ($Enforce) {
    exit 2
}
