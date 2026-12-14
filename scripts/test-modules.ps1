# Runs the module tests (modules/<name>/tests/*.tftest.hcl) with `terraform test`.
# The tests use a mocked AWS provider, so they need no AWS account and no credentials, and they
# create nothing. Terraform still downloads the provider once, to read its schema.
# See docs/adr/0008-module-tests-with-a-mocked-provider.md. Run from anywhere:
#   .\scripts\test-modules.ps1                  # every module that has tests
#   .\scripts\test-modules.ps1 -Module network  # one module
# Works in Windows PowerShell 5.1 and in PowerShell 7.

param([string]$Module)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not $env:TF_PLUGIN_CACHE_DIR) {
    $env:TF_PLUGIN_CACHE_DIR = Join-Path $HOME '.terraform.d\plugin-cache'
}
New-Item -ItemType Directory -Force $env:TF_PLUGIN_CACHE_DIR | Out-Null

# Runs terraform, never throws on its error output, and returns the exit code and all output.
function Invoke-Terraform([string[]]$Arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        # In Windows PowerShell 5.1 a line on stderr arrives as an error record. Use its message, so
        # blank lines stay blank instead of printing the name of the exception class.
        $lines = & terraform @Arguments 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message } else { "$_" } }
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($lines -join "`n") }
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

$modules = @(Get-ChildItem -Path (Join-Path $root 'modules') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'tests') })
if ($Module) { $modules = @($modules | Where-Object { $_.Name -eq $Module }) }
if ($modules.Count -eq 0) { throw 'No module tests found.' }

$problems = 0
foreach ($dir in $modules) {
    Write-Host "== test: $($dir.Name) =="
    Push-Location $dir.FullName
    try {
        $r = Invoke-Terraform @('init', '-backend=false', '-input=false', '-no-color')
        if ($r.ExitCode -ne 0) {
            $problems++
            Write-Host "FAIL  terraform init failed in $($dir.Name)"
            Write-Host $r.Output
            continue
        }
        $r = Invoke-Terraform @('test', '-no-color')
        $summary = @($r.Output -split "`n" | Where-Object { $_ -match '^(Success|Failure)!' }) | Select-Object -Last 1
        if ($r.ExitCode -eq 0) {
            Write-Host "PASS  $summary"
        }
        else {
            $problems++
            Write-Host "FAIL  $($dir.Name): $summary"
            Write-Host $r.Output
        }
    }
    finally {
        Pop-Location
    }
}

if ($problems -gt 0) {
    Write-Host "$problems module(s) with failing tests."
    exit 1
}
Write-Host 'All module tests passed.'
exit 0
