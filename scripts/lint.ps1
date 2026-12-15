# Lints the Terraform code with TFLint: unused declarations, missing types, deprecated syntax and
# AWS-specific mistakes. It reads the files only.
#
#   .\scripts\lint.ps1
#
# Checks every folder in modules/ and examples/dummy-env. examples/violations is left out on
# purpose: those files are wrong on purpose and are judged by the policy checks instead.
#
# TFLint runs from the official Docker image, pinned by digest, so the same version runs on every
# machine and in CI. The settings are in .tflint.hcl. The AWS plugin named there is downloaded from
# GitHub every time the script runs, so this script needs internet access. If GITHUB_TOKEN is set
# (CI sets it) it is passed to the container to avoid GitHub's anonymous rate limit.
# Needs Docker Desktop. No AWS account. Works in Windows PowerShell 5.1 and in PowerShell 7.
# See docs/adr/0012-tflint.md.

param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# TFLint v0.66.0, pinned by digest.
$image = 'ghcr.io/terraform-linters/tflint@sha256:65b9944a9274c4989492c1d79998c2801664bf8a55fddb4bd3a9e6d73a006ddc'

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

if (-not (Test-Path -LiteralPath (Join-Path $root '.tflint.hcl'))) { throw ".tflint.hcl not found in $root." }

# The shell script that runs inside the container, on one line, without double quotes (they would
# need escaping in the command line). Exit codes it returns: 0 = clean, 2 = TFLint found
# something, 1 = TFLint itself failed in at least one folder, 3 = the plugin download failed.
# TFLint uses 2 for "found issues" and 1 for "error", and the loop keeps the two apart.
$inner = 'mkdir -p /tmp/plugins; ' +
    'tflint --init --config=/data/.tflint.hcl || exit 3; ' +
    'found=0; failed=0; ' +
    'for d in modules/* examples/dummy-env; do ' +
    '[ -d $d ] || continue; ' +
    'echo == $d; ' +
    'tflint --config=/data/.tflint.hcl --chdir=$d --format=compact --minimum-failure-severity=warning; ' +
    'rc=$?; ' +
    'if [ $rc -eq 2 ]; then found=1; elif [ $rc -ne 0 ]; then failed=1; fi; ' +
    'done; ' +
    '[ $failed -eq 0 ] || exit 1; ' +
    '[ $found -eq 0 ] || exit 2; ' +
    'exit 0'

# Runs the container as a plain process, not with "&": in Windows PowerShell 5.1 anything the
# container writes to stderr would otherwise be wrapped in NativeCommandError messages.
function Invoke-Tflint {
    $tokenArgument = ''
    if ($env:GITHUB_TOKEN) { $tokenArgument = ' -e GITHUB_TOKEN' }

    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = 'docker'
    $info.Arguments = 'run --rm -v "' + $root + ':/data:ro" -w /data -e TFLINT_PLUGIN_DIR=/tmp/plugins' +
        $tokenArgument + ' --entrypoint sh ' + $image + ' -c "' + $inner + '"'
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

$result = Invoke-Tflint
$folders = @($result.Text -split "`n" | Where-Object { $_ -match '^== ' }).Count

switch ($result.ExitCode) {
    0 {
        Write-Host "PASS  tflint: no problems in $folders folders"
        Write-Host 'No lint problems found.'
        exit 0
    }
    2 {
        Write-Host 'FAIL  tflint: problems found'
        Write-Host $result.Text
        Write-Host '1 problem(s) found.'
        exit 1
    }
    3 {
        Write-Host 'FAIL  tflint: the AWS plugin could not be downloaded (needs internet access to GitHub)'
        Write-Host $result.Text
        Write-Host '1 problem(s) found.'
        exit 1
    }
    default {
        Write-Host "FAIL  tflint: TFLint or Docker failed (exit code $($result.ExitCode))"
        Write-Host $result.Text
        Write-Host '1 problem(s) found.'
        exit 1
    }
}
