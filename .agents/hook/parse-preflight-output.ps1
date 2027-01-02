$ErrorActionPreference = "Stop"

$json = @($input) -join "`n" | ConvertFrom-Json
$rules = ""
$reads = ""

if ($json.matched_rules -and $json.matched_rules.Count -gt 0) {
    $rules = $json.matched_rules -join ", "
}

if ($json.required_reads -and $json.required_reads.Count -gt 0) {
    $reads = $json.required_reads -join ", "
}

Write-Output ("===HOOK_STAGE===" + $json.inferred_stage)
Write-Output ("===HOOK_RULES===" + $rules)
Write-Output ("===HOOK_READS===" + $reads)
Write-Output ("===HOOK_MESSAGE===" + $json.message)
