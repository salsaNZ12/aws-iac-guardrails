# Formats the Terraform files, then runs `terraform validate` in every module.
# Needs no AWS account. Run from anywhere:  .\scripts\validate.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

Push-Location $root
try {
    Write-Host '== terraform fmt =='
    terraform fmt -recursive
    if ($LASTEXITCODE -ne 0) { throw 'terraform fmt failed' }

    foreach ($dir in Get-ChildItem -Path (Join-Path $root 'modules') -Directory) {
        Write-Host "== validate: $($dir.Name) =="
        Push-Location $dir.FullName
        try {
            terraform init -backend=false -input=false | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "terraform init failed in $($dir.Name)" }
            terraform validate
            if ($LASTEXITCODE -ne 0) { throw "terraform validate failed in $($dir.Name)" }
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
