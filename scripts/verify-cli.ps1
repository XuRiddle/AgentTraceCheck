#Requires -Version 7.2
[CmdletBinding()]
param(
    [ValidateSet('debug', 'release')]
    [string]$ProfileName = 'debug',
    [string]$Binary
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$examples = Join-Path $root 'examples'
if (-not $Binary) {
    $folder = Join-Path $root "_build/native/$ProfileName/build/cmd/main"
    $candidates = @(Get-ChildItem -LiteralPath $folder -File | Where-Object Name -In 'main', 'main.exe')
    if ($candidates.Count -ne 1) { throw "Expected one native binary in $folder. Run moon build first." }
    $Binary = $candidates[0].FullName
}
$Binary = (Resolve-Path -LiteralPath $Binary).Path

function Invoke-TraceCheck {
    param([string[]]$Arguments, [int]$ExpectedExit)
    $process = [Diagnostics.Process]::new()
    try {
        $info = $process.StartInfo
        $info.FileName = $Binary
        $info.WorkingDirectory = $root
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = [Text.UTF8Encoding]::new($false, $true)
        foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
        if (-not $process.Start()) { throw 'Could not start the checker' }
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(30000)) {
            $process.Kill()
            throw "Timed out checking $Arguments"
        }
        if ($process.ExitCode -ne $ExpectedExit -or $stderr.Result.Length -ne 0) {
            throw "Unexpected output for $Arguments (exit $($process.ExitCode)). $($stderr.Result)"
        }
        return $stdout.Result
    } finally {
        $process.Dispose()
    }
}

$cases = @(Import-Csv -LiteralPath (Join-Path $examples 'expected.csv'))
$files = @(Get-ChildItem -LiteralPath $examples -File -Filter '*.jsonl' | Select-Object -ExpandProperty Name)
if (!$cases.Count -or (Compare-Object -CaseSensitive $files $cases.file)) {
    throw 'Every example must have exactly one expected.csv entry.'
}
$statuses = @('pass', 'violation', 'invalid')
foreach ($case in $cases) {
    $file = Join-Path $examples $case.file
    $hash = (Get-FileHash -LiteralPath $file).Hash
    $expected = [int]$case.exit
    $raw = Invoke-TraceCheck -Arguments @('--json', $file) -ExpectedExit $expected
    $again = Invoke-TraceCheck -Arguments @('--json', $file) -ExpectedExit $expected
    if ($raw -cne $again -or $raw -cnotmatch '\A\{[^\r\n]*\}\r?\n\z') {
        throw "Expected a single deterministic JSON line for $file"
    }
    $report = $raw | ConvertFrom-Json
    if ($report.report_version -ne 1 -or $report.status -cne $statuses[$expected] -or $report.exit_code -ne $expected) {
        throw "Unexpected report status for $file"
    }
    foreach ($field in 'accepted_events', 'committed', 'denied') {
        if ($report.$field -ne [int]$case.$field) { throw "Unexpected $field for $file" }
    }
    $human = Invoke-TraceCheck -Arguments @($file) -ExpectedExit $expected
    $prefix = $statuses[$expected].ToUpperInvariant()
    if ($expected -eq 0) {
        if ($null -ne $report.diagnostic) { throw "Unexpected diagnostic for $file" }
    } else {
        $diagnostic = $report.diagnostic
        foreach ($key in 'rule', 'line', 'seq', 'event_id', 'task_id', 'attempt_id', 'related_line') {
            if ([string]$diagnostic.$key -cne $case.$key) { throw "Unexpected $key for $file" }
        }
        $prefix += " $($case.rule) at line $($case.line)"
        if (!$diagnostic.reason -or !$human.Contains($diagnostic.reason)) { throw "Missing reason for $file" }
        if ($case.task_id -and !$human.Contains("task_id=$($case.task_id)")) { throw "Missing task ID for $file" }
    }
    if (!$human.StartsWith($prefix, [StringComparison]::Ordinal)) { throw "Unexpected human report for $file" }
    if ((Get-FileHash -LiteralPath $file).Hash -ne $hash) { throw "Checker modified $file" }
}

$usage = Invoke-TraceCheck -Arguments @('--json') -ExpectedExit 2 | ConvertFrom-Json
$missing = Invoke-TraceCheck -Arguments @('--json', 'examples/no-such-input') -ExpectedExit 2 | ConvertFrom-Json
$directory = Invoke-TraceCheck -Arguments @('--json', 'examples') -ExpectedExit 2 | ConvertFrom-Json
if ($usage.diagnostic.rule -cne 'I023' -or $missing.diagnostic.rule -cne 'I022' -or $directory.diagnostic.rule -cne 'I022') {
    throw 'Unexpected usage or file error'
}
Write-Output "CLI verified $($cases.Count) fixtures in both formats, repeated JSON, unchanged inputs and 3 error paths."
