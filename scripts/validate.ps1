# Formats the Terraform files, then runs `terraform validate` in every module and in examples/dummy-env.
# Needs no AWS account. Run from anywhere:  .\scripts\validate.ps1
#
# -Check only reports files that are not formatted and fails, instead of rewriting them.
# CI uses it:  .\scripts\validate.ps1 -Check

param([switch]$Check)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# Runs terraform, never throws on its error output, and returns the exit code and all output.
function Invoke-Terraform([string[]]$Arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & terraform @Arguments 2>&1 | ForEach-Object { "$_" }
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($lines -join "`n") }
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

Push-Location $root
try {
    Write-Host '== terraform fmt =='
    if ($Check) {
        $r = Invoke-Terraform @('fmt', '-recursive', '-check', '-diff', '-no-color')
        if ($r.Output) { Write-Host $r.Output }
        if ($r.ExitCode -ne 0) { throw 'terraform fmt found unformatted files. Run .\scripts\validate.ps1 and commit the result.' }
    }
    else {
        $r = Invoke-Terraform @('fmt', '-recursive')
        if ($r.Output) { Write-Host $r.Output }
        if ($r.ExitCode -ne 0) { throw 'terraform fmt failed' }
    }

    $targets = @(Get-ChildItem -Path (Join-Path $root 'modules') -Directory) + @(Get-Item (Join-Path $root 'examples\dummy-env'))
    foreach ($dir in $targets) {
        Write-Host "== validate: $($dir.Name) =="
        Push-Location $dir.FullName
        try {
            $r = Invoke-Terraform @('init', '-backend=false', '-input=false', '-no-color')
            if ($r.ExitCode -ne 0) {
                Write-Host $r.Output
                throw "terraform init failed in $($dir.Name)"
            }
            $r = Invoke-Terraform @('validate', '-no-color')
            Write-Host $r.Output
            if ($r.ExitCode -ne 0) { throw "terraform validate failed in $($dir.Name)" }
        }
        finally {
            Pop-Location
        }
    }
    Write-Host 'All modules are valid.'
}
finally {
    Pop-Location
}
