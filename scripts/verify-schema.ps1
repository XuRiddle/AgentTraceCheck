#Requires -Version 7.4
# Check the optional exporter schema independently of the MoonBit replay logic.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$schema = Get-Content -Raw -LiteralPath (Join-Path $root 'docs/event-v1.schema.json')
$rows = 0
$expectedFailures = @('malformed-tail.jsonl#2', 'missing-field.jsonl#2')
$failed = @()
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root 'examples') -Filter '*.jsonl' -File) {
    $number = 0
    foreach ($row in Get-Content -LiteralPath $file.FullName) {
        $number++
        $rows++
        $name = "$($file.Name)#$number"
        if ($name -in $expectedFailures) {
            # Negative fixtures intentionally cause non-terminating schema errors.
            if (Test-Json -Json $row -Schema $schema -ErrorAction SilentlyContinue) {
                throw "Schema accepted malformed row $name"
            }
            $failed += $name
        } elseif (!(Test-Json -Json $row -Schema $schema)) {
            throw "Schema rejected a well-formed row $name"
        }
    }
}
if (Compare-Object $expectedFailures $failed) { throw 'Missing negative schema fixtures' }

$control = @{ version = 1; seq = 1; event_id = 'e1'; type = 'human_takeover'; epoch = 2 }
$invalid = @(
    @{ task_id = 'A' }, @{ attempt_id = 'x' }, @{ extra = 1 }, @{ seq = 0 },
    @{ epoch = 2147483648 }, @{ version = 2 }, @{ event_id = '' }, @{ event_id = 'two words' },
    @{ event_id = 'x' * 129 }, @{ type = 'unknown' }, @{ type = 'task_started' },
    @{ type = 'task_started'; task_id = 'A'; attempt_id = 'x' },
    @{ type = 'effect_committed'; attempt_id = 'x' }
)
foreach ($change in $invalid) {
    $row = $control.Clone()
    foreach ($key in $change.Keys) { $row[$key] = $change[$key] }
    $text = $row | ConvertTo-Json -Compress
    if (Test-Json -Json $text -Schema $schema -ErrorAction SilentlyContinue) {
        throw "Schema accepted $text"
    }
}
Write-Output "Exporter schema verified on $rows fixture rows and $($invalid.Count) synthetic invalid records."
