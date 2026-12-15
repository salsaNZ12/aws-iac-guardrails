# Generates the Requirements, Inputs, Outputs and Resources tables of every module's README.md
# from the Terraform code, with terraform-docs. The tables sit between the markers
#   <!-- BEGIN_TF_DOCS -->   and   <!-- END_TF_DOCS -->
# and nothing outside the markers is touched. See docs/adr/0009-generated-module-docs.md.
#
#   .\scripts\docs.ps1          # rewrite the tables
#   .\scripts\docs.ps1 -Check   # change nothing, fail when a README is out of date (what CI runs)
#
# Needs Docker Desktop. No AWS account. Works in Windows PowerShell 5.1 and in PowerShell 7.

param([switch]$Check)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# terraform-docs v0.25.1, pinned by digest so the same image runs on every machine and in CI.
$image = 'quay.io/terraform-docs/terraform-docs@sha256:7b2a74a2b9a9e6af41200335da47b73a64c39a0edd5afb91bc921f0a77eae681'
$begin = '<!-- BEGIN_TF_DOCS -->'
$end = '<!-- END_TF_DOCS -->'

# Stops early with a clear message when Docker Desktop is not running.
function Assert-DockerRunning {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & docker info *> $null; $ok = ($LASTEXITCODE -eq 0) } catch { $ok = $false } finally { $ErrorActionPreference = $previous }
    if (-not $ok) { throw 'Docker is not running. Start Docker Desktop, wait until it says "Engine running", then run this script again.' }
}
Assert-DockerRunning

# Runs terraform-docs on one module and returns the tables (standard output only). The repository
# is mounted read-only, so the tool cannot change any file.
function Invoke-TerraformDocs([string]$Module) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $errFile = [System.IO.Path]::GetTempFileName()
    try {
        $arguments = @('run', '--rm', '-v', "${root}:/project:ro", '-w', '/project', $image, '-c', '/project/.terraform-docs.yml', "modules/$Module")
        $lines = & docker @arguments 2> $errFile
        $exitCode = $LASTEXITCODE
        $errText = [System.IO.File]::ReadAllText($errFile)
        if ($exitCode -ne 0) { throw "terraform-docs failed for module $Module (exit code $exitCode)`n$errText" }
        $text = (@($lines) -join "`n").Trim()
        if (-not $text) { throw "terraform-docs printed nothing for module $Module`n$errText" }
        return $text
    }
    finally {
        $ErrorActionPreference = $previous
        Remove-Item $errFile -Force -ErrorAction SilentlyContinue
    }
}

# Docker prints UTF-8. Windows PowerShell 5.1 would read it with the console code page.
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

$problems = 0
foreach ($dir in (Get-ChildItem -Path (Join-Path $root 'modules') -Directory)) {
    $readme = Join-Path $dir.FullName 'README.md'
    if (-not (Test-Path -LiteralPath $readme)) {
        $problems++
        Write-Host "FAIL  $($dir.Name): no README.md"
        continue
    }
    $original = [System.IO.File]::ReadAllText($readme)
    $usesCrLf = $original.Contains("`r`n")
    $text = $original -replace "`r`n", "`n"
    $start = $text.IndexOf($begin)
    $stop = $text.IndexOf($end)
    if ($start -lt 0 -or $stop -lt $start) {
        $problems++
        Write-Host "FAIL  $($dir.Name): README.md needs the markers $begin and $end, in this order"
        continue
    }

    $tables = Invoke-TerraformDocs $dir.Name
    $tables = $tables -replace "`r`n", "`n"
    $updated = $text.Substring(0, $start) + $begin + "`n`n" + $tables + "`n`n" + $end + $text.Substring($stop + $end.Length)

    if ($updated -ceq $text) {
        Write-Host "PASS  $($dir.Name): README.md is up to date"
    }
    elseif ($Check) {
        $problems++
        Write-Host "FAIL  $($dir.Name): README.md is out of date. Run .\scripts\docs.ps1 and commit the result"
    }
    else {
        if ($usesCrLf) { $updated = $updated -replace "`n", "`r`n" }
        [System.IO.File]::WriteAllText($readme, $updated, (New-Object System.Text.UTF8Encoding($false)))
        Write-Host "UPDATED  $($dir.Name): README.md"
    }
}

if ($problems -gt 0) {
    Write-Host "$problems problem(s) found."
    exit 1
}
if ($Check) { Write-Host 'All module READMEs are up to date.' } else { Write-Host 'All module READMEs are written.' }
exit 0
