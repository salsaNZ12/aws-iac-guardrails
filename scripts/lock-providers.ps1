# Locks the provider versions of every environment: examples/dummy-env, and each folder in
# examples/violations that has an expected-messages.txt (the ones plan-check.ps1 plans). The other
# violation examples are only read by Checkov, and Terraform never runs in them. Modules are not
# locked on purpose: see docs/adr/0013-provider-lock-files.md.
#
#   .\scripts\lock-providers.ps1            # create or complete the .terraform.lock.hcl files
#   .\scripts\lock-providers.ps1 -Upgrade   # also move to the newest version the constraint allows
#   .\scripts\lock-providers.ps1 -Check     # fail when a lock file is missing or out of date (CI)
#
# The lock files get checksums for four platforms (Windows, Linux, macOS Intel and Apple silicon),
# so the same file is accepted on a laptop and in CI. Creating or upgrading needs internet access
# to the Terraform registry and downloads the provider once for each platform and environment,
# so it takes a few minutes. No AWS account. Works in Windows PowerShell 5.1 and in PowerShell 7.

param(
    [switch]$Check,
    [switch]$Upgrade
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if ($Check -and $Upgrade) { throw '-Check and -Upgrade cannot be used together.' }

$platforms = @('windows_amd64', 'linux_amd64', 'darwin_arm64', 'darwin_amd64')

if (-not $env:TF_PLUGIN_CACHE_DIR) {
    $env:TF_PLUGIN_CACHE_DIR = Join-Path $HOME '.terraform.d\plugin-cache'
}
New-Item -ItemType Directory -Force $env:TF_PLUGIN_CACHE_DIR | Out-Null

# Runs terraform, never throws on its error output, and returns the exit code and all output.
function Invoke-Terraform([string[]]$Arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        # In Windows PowerShell 5.1 a line on stderr arrives as an error record. Use its message.
        $lines = & terraform @Arguments 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message } else { "$_" } }
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($lines -join "`n") }
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

# dummy-env, plus every violation folder that plan-check.ps1 plans (it has expected-messages.txt).
$environments = @(Get-Item -LiteralPath (Join-Path $root 'examples\dummy-env'))
$environments += @(
    Get-ChildItem -Path (Join-Path $root 'examples\violations') -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'expected-messages.txt') } |
        Sort-Object FullName
)

$problems = 0
foreach ($dir in $environments) {
    $name = $dir.FullName.Substring($root.Length + 1)
    $lockFile = Join-Path $dir.FullName '.terraform.lock.hcl'
    Write-Host "== lock: $name =="
    Push-Location $dir.FullName
    try {
        if ($Check) {
            if (-not (Test-Path -LiteralPath $lockFile)) {
                $problems++
                Write-Host "FAIL  $name has no .terraform.lock.hcl. Run .\scripts\lock-providers.ps1 and commit the file."
                continue
            }
            # With -lockfile=readonly, init fails instead of changing the lock file.
            $r = Invoke-Terraform @('init', '-backend=false', '-input=false', '-lockfile=readonly', '-no-color')
            if ($r.ExitCode -eq 0) {
                Write-Host "PASS  $name"
            }
            else {
                $problems++
                Write-Host "FAIL  $name : the lock file does not match the configuration. Run .\scripts\lock-providers.ps1 and commit the result."
                Write-Host $r.Output
            }
            continue
        }

        $initArguments = @('init', '-backend=false', '-input=false', '-no-color')
        if ($Upgrade) { $initArguments += '-upgrade' }
        $r = Invoke-Terraform $initArguments
        if ($r.ExitCode -ne 0) {
            $problems++
            Write-Host "FAIL  terraform init failed in $name"
            Write-Host $r.Output
            continue
        }

        $lockArguments = @('providers', 'lock') + @($platforms | ForEach-Object { "-platform=$_" })
        $r = Invoke-Terraform $lockArguments
        if ($r.ExitCode -ne 0) {
            $problems++
            Write-Host "FAIL  terraform providers lock failed in $name"
            Write-Host $r.Output
            continue
        }
        Write-Host "PASS  $name : locked for $($platforms -join ', ')"
    }
    finally {
        Pop-Location
    }
}

if ($problems -gt 0) {
    Write-Host "$problems problem(s) found."
    exit 1
}
if ($Check) {
    Write-Host 'All provider lock files are in place and match the configuration.'
}
else {
    Write-Host 'Lock files are written. Review them with: git diff, then commit them.'
}
# End with an explicit success code (ADR-0006).
exit 0
