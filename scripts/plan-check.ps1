# Checks the Owner tag rule (policies/conftest) on real Terraform plans, with no AWS account:
#   - the Rego rule's own unit tests must pass
#   - the plan of examples/dummy-env must pass
#   - the plan of every folder in examples/violations that has an expected-messages.txt must be
#     rejected, with those messages
#
# To plan without AWS, a temporary offline_override.tf gives the provider mock credentials and
# turns off its checks for the duration of the run, then it is deleted. Nothing real is contacted.
# Needs Terraform and Docker Desktop. Run from anywhere:  .\scripts\plan-check.ps1

$ErrorActionPreference = 'Stop'

# Stops early with a clear message when Docker Desktop is not running.
function Assert-DockerRunning {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & docker info *> $null; $ok = ($LASTEXITCODE -eq 0) } catch { $ok = $false } finally { $ErrorActionPreference = $previous }
    if (-not $ok) { throw 'Docker is not running. Start Docker Desktop, wait until it says "Engine running", then run this script again.' }
}
$root = Split-Path -Parent $PSScriptRoot
Assert-DockerRunning
$planDir = Join-Path $root '.plan'
. (Join-Path $PSScriptRoot 'exceptions.ps1')
$exceptionsFile = Join-Path (Join-Path $root 'policies') 'exceptions.json'
New-Item -ItemType Directory -Force $planDir | Out-Null

if (-not $env:TF_PLUGIN_CACHE_DIR) {
    $env:TF_PLUGIN_CACHE_DIR = Join-Path $HOME '.terraform.d\plugin-cache'
}
New-Item -ItemType Directory -Force $env:TF_PLUGIN_CACHE_DIR | Out-Null

$offline = @'
provider "aws" {
  access_key                  = "mock"
  secret_key                  = "mock"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}
'@

# Runs a program, never throws on its error output, and returns the exit code and all output.
function Invoke-Native([string]$File, [string[]]$Arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & $File @Arguments 2>&1 | ForEach-Object { "$_" }
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($lines -join "`n") }
    }
    finally {
        $ErrorActionPreference = $previous
    }
}

function New-PlanJson([string]$Directory, [string]$Name) {
    $override = Join-Path $Directory 'offline_override.tf'
    Set-Content -Path $override -Value $offline -Encoding ascii
    Push-Location $Directory
    try {
        $r = Invoke-Native 'terraform' @('init', '-backend=false', '-input=false', '-no-color')
        if ($r.ExitCode -ne 0) { throw "terraform init failed in $Directory`n$($r.Output)" }

        $planFile = Join-Path $planDir "$Name.tfplan"
        $r = Invoke-Native 'terraform' @('plan', '-input=false', '-lock=false', '-refresh=false', '-no-color', "-out=$planFile")
        if ($r.ExitCode -ne 0) { throw "terraform plan failed in $Directory`n$($r.Output)" }

        $r = Invoke-Native 'terraform' @('show', '-json', $planFile)
        if ($r.ExitCode -ne 0) { throw "terraform show failed in $Directory`n$($r.Output)" }

        $jsonFile = Join-Path $planDir "$Name.json"
        [System.IO.File]::WriteAllText($jsonFile, $r.Output, (New-Object System.Text.UTF8Encoding($false)))
    }
    finally {
        Pop-Location
        Remove-Item $override -Force -ErrorAction SilentlyContinue
    }
}

# Conftest v0.71.1, pinned by digest so the same image runs on every machine and in CI.
$conftestImage = 'openpolicyagent/conftest@sha256:0e77cdf7c1fcde035f3c579e4aaa6664ee2a8be5777eaa9af9f520cdd02280c0'

function Invoke-Conftest([string[]]$ConftestArguments) {
    $dockerArguments = @('run', '--rm', '-v', "${root}:/project", $conftestImage) + $ConftestArguments
    return Invoke-Native 'docker' $dockerArguments
}

$problems = 0

Write-Host '== policy exceptions =='
$exceptions = Read-PolicyExceptions $exceptionsFile ([datetime]::UtcNow.Date)
foreach ($w in $exceptions.Warnings) { Write-Host "WARN  $w" }
foreach ($err in $exceptions.Errors) { $problems++; Write-Host "FAIL  $err" }
Write-Host "      $($exceptions.Active.Count) active exception(s)"

Write-Host '== unit tests of the Rego rule =='
$r = Invoke-Conftest @('verify', '--policy', 'policies/conftest', '--no-color')
if ($r.ExitCode -eq 0) {
    Write-Host 'PASS  all Rego tests passed'
}
else {
    $problems++
    Write-Host 'FAIL  Rego tests failed:'
    Write-Host $r.Output
}

Write-Host '== dummy-env plan must pass =='
New-PlanJson (Join-Path $root 'examples\dummy-env') 'dummy-env'
$r = Invoke-Conftest @('test', '.plan/dummy-env.json', '--policy', 'policies/conftest', '--no-color')
$usedIds = @()
if ($r.ExitCode -ne 0 -and @($exceptions.Active | Where-Object { $_.tool -eq 'conftest' }).Count -gt 0) {
    # Ask for JSON, so each failure can be matched to an exception. If anything is unclear,
    # the failure stands and the original result is kept.
    $j = Invoke-Conftest @('test', '.plan/dummy-env.json', '--policy', 'policies/conftest', '--no-color', '--output', 'json')
    try {
        $messages = @(Get-ConftestFailureMessages $j.Output)
        if ($messages.Count -eq 0) { throw 'no failures found in the JSON output' }
        $applied = Select-ConftestExceptions $messages $exceptions.Active
        foreach ($x in $applied.Excepted) { Write-Host (Format-ExceptionUse $x.Exception $x.Message) }
        $usedIds = $applied.UsedIds
        if ($applied.Remaining.Count -eq 0) {
            $r = [pscustomobject]@{ ExitCode = 0; Output = '' }
        }
        else {
            $r = [pscustomobject]@{ ExitCode = $r.ExitCode; Output = (($applied.Remaining | ForEach-Object { "FAIL - $_" }) -join "`n") }
        }
    }
    catch {
        Write-Host "      exceptions were not applied: $($_.Exception.Message)"
    }
}
if ($r.ExitCode -eq 0) {
    Write-Host 'PASS  dummy-env: every taggable resource has an Owner tag'
    if ($r.Output -match '(?m)^WARN') { Write-Host $r.Output }
}
else {
    $problems++
    Write-Host 'FAIL  dummy-env was rejected:'
    Write-Host $r.Output
}

foreach ($stale in (Get-UnusedExceptions $exceptions.Active 'conftest' $usedIds)) {
    $problems++
    Write-Host "FAIL  $($stale.id) is stale: the Owner tag rule no longer fails on $($stale.resource). Remove the exception"
}

Write-Host '== violations must be rejected =='
foreach ($dir in Get-ChildItem -Path (Join-Path $root 'examples\violations') -Directory) {
    $expectedFile = Join-Path $dir.FullName 'expected-messages.txt'
    if (-not (Test-Path $expectedFile)) { continue }

    $expected = @(Get-Content $expectedFile | Where-Object { $_.Trim() -ne '' })
    New-PlanJson $dir.FullName $dir.Name
    $r = Invoke-Conftest @('test', ".plan/$($dir.Name).json", '--policy', 'policies/conftest', '--no-color')
    $missing = @($expected | Where-Object { -not $r.Output.Contains($_) })

    if ($r.ExitCode -ne 0 -and $missing.Count -eq 0) {
        Write-Host "PASS  $($dir.Name): rejected with the expected message"
    }
    else {
        $problems++
        Write-Host "FAIL  $($dir.Name): exit code $($r.ExitCode), missing messages: $($missing -join '; ')"
        Write-Host $r.Output
    }
}

if ($problems -gt 0) {
    Write-Host "$problems problem(s) found."
    exit 1
}
Write-Host 'All plan checks behave as expected.'
# End with an explicit success code. The last command above is a violation example that is
# supposed to fail, and CI (shell: pwsh) would otherwise exit with that command's exit code.
exit 0
