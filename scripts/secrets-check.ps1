# Scans the repository for secrets (access keys, tokens, private keys) with gitleaks.
#
#   .\scripts\secrets-check.ps1
#
# Two steps, in this order:
#   1. Self-test. A fake AWS access key is built while the script runs (it is never written to
#      the repository) and must be found, and a clean file must pass. If either result is wrong
#      the scanner cannot be trusted, so the script stops before it scans anything.
#   2. Scan. Every file Git tracks, plus new files that .gitignore does not exclude, is copied to
#      a scratch folder and scanned. Ignored folders such as .venv and .terraform are not scanned.
#
# gitleaks runs from the official Docker image, pinned by digest, so the same version runs on
# every machine and in CI. The scratch folder sits in .git, so Git never tracks it.
# Needs Docker Desktop and Git. No AWS account. Works in Windows PowerShell 5.1 and in PowerShell 7.
# See docs/adr/0011-secret-scanning-with-gitleaks.md.

param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# gitleaks v8.30.1, pinned by digest.
$image = 'ghcr.io/gitleaks/gitleaks@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f'

# Stops early with a clear message when Docker Desktop is not running.
function Assert-DockerRunning {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & docker info *> $null; $ok = ($LASTEXITCODE -eq 0) } catch { $ok = $false } finally { $ErrorActionPreference = $previous }
    if (-not $ok) { throw 'Docker is not running. Start Docker Desktop, wait until it says "Engine running", then run this script again.' }
}
Assert-DockerRunning

# Docker prints UTF-8. Windows PowerShell 5.1 would read it with the console code page.
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

# Scans one folder, read-only. Exit codes: 0 = no secret, 2 = secret found, anything else = the
# scanner itself failed. (gitleaks uses 1 for both "found" and "failed" unless told otherwise.)
# Secrets are redacted in the output, so a finding never prints the secret itself.
# Docker is started as a plain process, not with "&": in Windows PowerShell 5.1 the log lines that
# Docker writes to stderr would otherwise be wrapped in NativeCommandError messages.
function Invoke-Gitleaks([string]$Directory) {
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = 'docker'
    $info.Arguments = 'run --rm -v "' + $Directory + ':/scan:ro" ' + $image +
        ' dir /scan --no-banner --no-color --redact --verbose --exit-code 2'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $info.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)

    $process = [System.Diagnostics.Process]::Start($info)
    try {
        # Read both streams at once so neither can fill up and block the process.
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $text = (($outTask.Result -replace "`r`n", "`n") + "`n" + ($errTask.Result -replace "`r`n", "`n")).Trim()
        return [pscustomobject]@{ ExitCode = $process.ExitCode; Text = $text }
    }
    finally {
        $process.Dispose()
    }
}

$gitDir = Join-Path $root '.git'
if (-not (Test-Path -LiteralPath $gitDir -PathType Container)) {
    throw "No .git folder in $root. Run this script inside a clone of the repository."
}
$work = Join-Path $gitDir 'secrets-check'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Reset-WorkFolder {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
    New-Item -ItemType Directory -Path $work | Out-Null
}

$problems = 0
try {
    Reset-WorkFolder

    # ---- Step 1: self-test ------------------------------------------------------------------
    $leakDir = Join-Path $work 'selftest-leak'
    $cleanDir = Join-Path $work 'selftest-clean'
    New-Item -ItemType Directory -Path $leakDir | Out-Null
    New-Item -ItemType Directory -Path $cleanDir | Out-Null

    # Built from pieces so that no file in the repository contains a complete key.
    $fakeKey = 'AKIA' + 'QPZX' + 'MWNB' + 'VCLK' + 'JHGF'
    [System.IO.File]::WriteAllText((Join-Path $leakDir 'config.txt'), "aws_access_key_id = $fakeKey`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $cleanDir 'notes.txt'), "There is nothing secret in this file.`n", $utf8)

    $leak = Invoke-Gitleaks $leakDir
    if ($leak.ExitCode -eq 2 -and $leak.Text -match 'aws-access-token') {
        Write-Host 'PASS  self-test: the fake access key is found'
    }
    else {
        $problems++
        Write-Host "FAIL  self-test: the fake access key was not found (exit code $($leak.ExitCode))"
        Write-Host $leak.Text
    }

    $clean = Invoke-Gitleaks $cleanDir
    if ($clean.ExitCode -eq 0) {
        Write-Host 'PASS  self-test: a clean file passes'
    }
    else {
        $problems++
        Write-Host "FAIL  self-test: a clean file did not pass (exit code $($clean.ExitCode))"
        Write-Host $clean.Text
    }

    if ($problems -gt 0) {
        Write-Host 'The scanner does not behave as expected, so the repository was not scanned.'
        exit 1
    }

    # ---- Step 2: scan the repository --------------------------------------------------------
    $snapshot = Join-Path $work 'snapshot'
    New-Item -ItemType Directory -Path $snapshot | Out-Null

    # Tracked files plus new files that .gitignore does not exclude (so a secret is caught
    # before "git add", too). quotepath=false keeps non-ASCII file names readable.
    $listed = & git -C $root -c core.quotepath=false ls-files --cached --others --exclude-standard
    if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed.' }
    $paths = @($listed | Where-Object { $_ } | Sort-Object -Unique)

    $copied = 0
    foreach ($relative in $paths) {
        $source = Join-Path $root $relative
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { continue }  # deleted, not committed yet
        $target = Join-Path $snapshot $relative
        $targetDir = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $targetDir)) { New-Item -ItemType Directory -Path $targetDir -Force | Out-Null }
        Copy-Item -LiteralPath $source -Destination $target
        $copied++
    }
    if ($copied -eq 0) { throw 'No files to scan. Something is wrong with git ls-files.' }

    $scan = Invoke-Gitleaks $snapshot
    if ($scan.ExitCode -eq 0) {
        Write-Host "PASS  scan: no secrets found in $copied files"
    }
    elseif ($scan.ExitCode -eq 2) {
        $problems++
        Write-Host "FAIL  scan: possible secret found (secret values are hidden below)"
        Write-Host $scan.Text
        Write-Host 'Remove it from the file. If it was ever pushed or is a real key, revoke it first: deleting the line does not make it safe.'
    }
    else {
        $problems++
        Write-Host "FAIL  scan: gitleaks failed (exit code $($scan.ExitCode))"
        Write-Host $scan.Text
    }
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($problems -gt 0) {
    Write-Host "$problems problem(s) found."
    exit 1
}
Write-Host 'No secrets found.'
exit 0
