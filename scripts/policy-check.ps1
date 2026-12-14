# Runs the Checkov baseline (policies/checkov/baseline.yaml):
#   - examples/dummy-env must pass with no failed checks
#   - every folder in examples/violations must be rejected, and must fail the checks listed in its
#     expected-checks.txt
# Needs no AWS account. Run from anywhere:  .\scripts\policy-check.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
# The virtual environment keeps python in Scripts\ on Windows and in bin/ on Linux (CI).
$python = Join-Path $root '.venv\Scripts\python.exe'
if (-not (Test-Path $python)) { $python = Join-Path $root '.venv/bin/python' }
$config = Join-Path $root 'policies\checkov\baseline.yaml'
. (Join-Path $PSScriptRoot 'exceptions.ps1')
$exceptionsFile = Join-Path (Join-Path $root 'policies') 'exceptions.json'

if (-not (Test-Path $python)) {
    throw 'Checkov is not installed. See "Set up on Windows" in the README.'
}

function Invoke-Checkov([string]$Directory) {
    $out = Join-Path ([System.IO.Path]::GetTempPath()) ('checkov-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $out | Out-Null
    try {
        Push-Location $root
        try {
            & $python -m checkov.main -d $Directory --config-file $config -o json --output-file-path $out *> $null
            $exitCode = $LASTEXITCODE
        }
        finally {
            Pop-Location
        }
        $file = Join-Path $out 'results_json.json'
        if (-not (Test-Path $file)) {
            throw "Checkov wrote no result file for $Directory (exit code $exitCode)."
        }
        $json = Get-Content -Raw $file | ConvertFrom-Json
        if ($json -is [array]) { $json = $json[0] }
        return [pscustomobject]@{
            Passed = [int]$json.summary.passed
            Failed = @($json.results.failed_checks)
        }
    }
    finally {
        Remove-Item -Recurse -Force $out -ErrorAction SilentlyContinue
    }
}

$problems = 0

Write-Host '== policy exceptions =='
& (Join-Path $PSScriptRoot 'exceptions-selftest.ps1')
if ($LASTEXITCODE -ne 0) { $problems++ }
$exceptions = Read-PolicyExceptions $exceptionsFile ([datetime]::UtcNow.Date)
foreach ($w in $exceptions.Warnings) { Write-Host "WARN  $w" }
foreach ($err in $exceptions.Errors) { $problems++; Write-Host "FAIL  $err" }
foreach ($hit in (Find-InlineCheckovSkips $root @('modules', 'examples'))) {
    $problems++
    Write-Host "FAIL  inline Checkov skip at $hit. Use policies/exceptions.json instead"
}
Write-Host "      $($exceptions.Active.Count) active exception(s)"

Write-Host '== dummy-env must pass =='
$result = Invoke-Checkov (Join-Path $root 'examples\dummy-env')
$applied = Select-CheckovExceptions $result.Failed $exceptions.Active
foreach ($x in $applied.Excepted) { Write-Host (Format-ExceptionUse $x.Exception "$($x.Failure.check_id)  $($x.Failure.resource)") }
$result.Failed = $applied.Remaining
if ($result.Failed.Count -eq 0) {
    Write-Host "PASS  $($result.Passed) checks passed, 0 failed"
}
else {
    $problems++
    Write-Host "FAIL  $($result.Failed.Count) failed checks:"
    $result.Failed | ForEach-Object { Write-Host "      $($_.check_id)  $($_.resource)  $($_.file_path)" }
}

foreach ($stale in (Get-UnusedExceptions $exceptions.Active 'checkov' $applied.UsedIds)) {
    $problems++
    Write-Host "FAIL  $($stale.id) is stale: $($stale.rule) no longer fails on $($stale.resource). Remove the exception"
}

Write-Host '== violations must be rejected =='
foreach ($dir in Get-ChildItem -Path (Join-Path $root 'examples\violations') -Directory) {
    $expectedFile = Join-Path $dir.FullName 'expected-checks.txt'
    if (-not (Test-Path $expectedFile)) { continue }

    $expected = @(Get-Content $expectedFile | Where-Object { $_.Trim() -ne '' })
    $result = Invoke-Checkov $dir.FullName
    $found = @($result.Failed | ForEach-Object { $_.check_id } | Sort-Object -Unique)
    $missing = @($expected | Where-Object { $found -notcontains $_ })

    if ($missing.Count -eq 0) {
        Write-Host "PASS  $($dir.Name): rejected by $($expected -join ', ')"
    }
    else {
        $problems++
        Write-Host "FAIL  $($dir.Name): not rejected by $($missing -join ', ')"
        Write-Host "      failed checks found: $($found -join ', ')"
    }
}

if ($problems -gt 0) {
    Write-Host "$problems problem(s) found."
    exit 1
}
Write-Host 'All policy checks behave as expected.'
# End with an explicit success code. The last command above is a violation example that is
# supposed to fail, and CI (shell: pwsh) would otherwise exit with that command's exit code.
exit 0
