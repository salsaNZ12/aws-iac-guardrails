# Tests the exceptions mechanism itself with made-up data, so a broken rule cannot silently let
# everything through. Needs nothing but PowerShell. Exit code 0 when all tests pass.
#   .\scripts\exceptions-selftest.ps1

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'exceptions.ps1')

$today = [datetime]'2026-12-14'
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('exceptions-test-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
$script:failures = 0
$script:count = 0

function New-Entry([hashtable]$Override) {
    $e = [ordered]@{
        id = 'EXC-0001'; tool = 'checkov'; rule = 'CKV_AWS_17'; resource = 'module.database.aws_db_instance.this'
        owner = 'platform-team'; reason = 'Throwaway demo database, replaced by a private one next sprint.'
        risk = 'low'; created = '2026-12-01'; expires = '2027-02-01'; approved_by = 'security-reviewer'
        reference = 'docs/adr/0007-policy-exceptions.md'
    }
    foreach ($k in $Override.Keys) { if ($null -eq $Override[$k]) { $e.Remove($k) } else { $e[$k] = $Override[$k] } }
    return $e
}

function Read-Entries($Entries) {
    $path = Join-Path $tmp ([guid]::NewGuid().ToString() + '.json')
    (@{ schema = 1; exceptions = @($Entries) } | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $path -Encoding utf8
    return Read-PolicyExceptions $path $today
}

function Test-That([string]$Name, [bool]$Condition) {
    $script:count++
    if (-not $Condition) { $script:failures++; Write-Host "FAIL  $Name" }
}

function Has-Error($r, [string]$Text) { return @($r.Errors | Where-Object { $_ -like "*$Text*" }).Count -gt 0 }

try {
    # --- the file ---
    $r = Read-Entries @((New-Entry @{}))
    Test-That 'a complete entry is valid and active' ($r.Errors.Count -eq 0 -and $r.Active.Count -eq 1)
    $r = Read-Entries @()
    Test-That 'an empty list is valid' ($r.Errors.Count -eq 0 -and $r.Active.Count -eq 0)
    $r = Read-PolicyExceptions (Join-Path $tmp 'missing.json') $today
    Test-That 'a missing file is an error' (Has-Error $r 'not found')
    Set-Content -LiteralPath (Join-Path $tmp 'bad.json') -Value '{ not json'
    $r = Read-PolicyExceptions (Join-Path $tmp 'bad.json') $today
    Test-That 'invalid JSON is an error' (Has-Error $r 'not valid JSON')
    Set-Content -LiteralPath (Join-Path $tmp 'schema.json') -Value '{ "schema": 2, "exceptions": [] }'
    $r = Read-PolicyExceptions (Join-Path $tmp 'schema.json') $today
    Test-That 'a wrong schema is an error' (Has-Error $r 'schema')

    # --- required fields ---
    foreach ($field in @('owner', 'reason', 'approved_by', 'reference', 'risk', 'created', 'expires', 'resource', 'rule', 'tool')) {
        $r = Read-Entries @((New-Entry @{ $field = $null }))
        Test-That "missing $field is an error and the entry is not active" ((Has-Error $r "'$field'") -and $r.Active.Count -eq 0)
    }
    $r = Read-Entries @((New-Entry @{ owner = '  ' }))
    Test-That 'a blank owner is an error' (Has-Error $r "'owner'")

    # --- time limits ---
    $r = Read-Entries @((New-Entry @{ created = '2026-11-01'; expires = '2026-12-13' }))
    Test-That 'an expired exception is an error and not active' ((Has-Error $r 'expired on 2026-12-13') -and $r.Active.Count -eq 0)
    $r = Read-Entries @((New-Entry @{ created = '2026-10-15'; expires = '2026-12-14' }))
    Test-That 'an exception is still valid on its expiry day' ($r.Errors.Count -eq 0 -and $r.Active.Count -eq 1 -and $r.Warnings.Count -eq 1)
    $r = Read-Entries @((New-Entry @{ created = '2026-12-01'; expires = '2027-03-01' }))
    Test-That '90 days is accepted' ($r.Errors.Count -eq 0)
    $r = Read-Entries @((New-Entry @{ created = '2026-12-01'; expires = '2027-03-02' }))
    Test-That '91 days is refused' (Has-Error $r 'maximum is 90')
    $r = Read-Entries @((New-Entry @{ created = '2026-12-01'; expires = '2026-12-01' }))
    Test-That 'expires on the created day is refused' (Has-Error $r 'after created')
    $r = Read-Entries @((New-Entry @{ created = '2026-12-20'; expires = '2027-01-20' }))
    Test-That 'a created date in the future is refused' (Has-Error $r 'future')
    $r = Read-Entries @((New-Entry @{ created = '2026-12-01'; expires = '2026-12-24' }))
    Test-That 'an exception that ends within 14 days gives a warning and stays active' ($r.Warnings.Count -eq 1 -and $r.Active.Count -eq 1)
    $r = Read-Entries @((New-Entry @{ expires = '14/12/2027' }))
    Test-That 'a date that is not yyyy-MM-dd is refused' (Has-Error $r 'yyyy-MM-dd')

    # --- shape of an entry ---
    $r = Read-Entries @((New-Entry @{ resource = 'module.database.*' }))
    Test-That 'a wildcard resource is refused' (Has-Error $r 'wildcards')
    $r = Read-Entries @((New-Entry @{ tool = 'tfsec' }))
    Test-That 'an unknown tool is refused' (Has-Error $r 'tool must be')
    $r = Read-Entries @((New-Entry @{ rule = 'everything' }))
    Test-That 'a checkov rule must be a check id' (Has-Error $r 'check id')
    $r = Read-Entries @((New-Entry @{ tool = 'conftest'; rule = 'CKV_AWS_17' }))
    Test-That 'a conftest rule must be a known rule name' (Has-Error $r 'rule must be one of')
    $r = Read-Entries @((New-Entry @{ risk = 'critical' }))
    Test-That 'an unknown risk level is refused' (Has-Error $r 'risk must be')
    $r = Read-Entries @((New-Entry @{ reason = 'too short' }))
    Test-That 'a short reason is refused' (Has-Error $r 'reason must be')
    $r = Read-Entries @((New-Entry @{ id = 'one' }))
    Test-That 'a badly formed id is refused' (Has-Error $r 'EXC-0001')
    $r = Read-Entries @((New-Entry @{}), (New-Entry @{ resource = 'module.other.aws_db_instance.this' }))
    Test-That 'a repeated id is refused' (Has-Error $r 'more than once')
    $r = Read-Entries @((New-Entry @{ created = '2026-11-01'; expires = '2026-12-01' }), (New-Entry @{ id = 'EXC-0002' }))
    Test-That 'one bad entry does not hide a good one' ($r.Errors.Count -ge 1 -and $r.Active.Count -eq 1 -and $r.Active[0].id -eq 'EXC-0002')

    # --- checkov matching ---
    $active = (Read-Entries @((New-Entry @{}))).Active
    $same = [pscustomobject]@{ check_id = 'CKV_AWS_17'; resource = 'module.database.aws_db_instance.this' }
    $otherResource = [pscustomobject]@{ check_id = 'CKV_AWS_17'; resource = 'module.other.aws_db_instance.this' }
    $otherRule = [pscustomobject]@{ check_id = 'CKV_AWS_16'; resource = 'module.database.aws_db_instance.this' }
    $a = Select-CheckovExceptions @($same, $otherResource, $otherRule) $active
    Test-That 'checkov: the same rule on the same resource is excepted' ($a.Excepted.Count -eq 1 -and $a.UsedIds -contains 'EXC-0001')
    Test-That 'checkov: another resource or another rule is not excepted' ($a.Remaining.Count -eq 2)
    $a = Select-CheckovExceptions @() $active
    Test-That 'checkov: no failures means nothing is used' ($a.UsedIds.Count -eq 0 -and $a.Remaining.Count -eq 0)
    $a = Select-CheckovExceptions @($same) @()
    Test-That 'checkov: with no exceptions every failure stays' ($a.Remaining.Count -eq 1)
    $conftestEntry = (Read-Entries @((New-Entry @{ tool = 'conftest'; rule = 'owner-tag'; resource = 'module.database.aws_db_instance.this' }))).Active
    $a = Select-CheckovExceptions @($same) $conftestEntry
    Test-That 'checkov: a conftest exception does not cover a checkov failure' ($a.Remaining.Count -eq 1)
    $upper = [pscustomobject]@{ check_id = 'CKV_AWS_17'; resource = 'MODULE.database.aws_db_instance.this' }
    $a = Select-CheckovExceptions @($upper) $active
    Test-That 'checkov: matching is exact, also for letter case' ($a.Remaining.Count -eq 1)

    # --- conftest matching ---
    $json = '[{"filename":".plan/dummy-env.json","namespace":"main","successes":3,"failures":[{"msg":"module.database.aws_db_instance.this: the Owner tag is missing or empty"},{"msg":"aws_s3_bucket.x: the Owner tag is missing or empty"}]}]'
    $msgs = @(Get-ConftestFailureMessages $json)
    Test-That 'conftest: failure messages are read from the JSON' ($msgs.Count -eq 2)
    $a = Select-ConftestExceptions $msgs $conftestEntry
    Test-That 'conftest: the exact message of one resource is excepted' ($a.Excepted.Count -eq 1 -and $a.Remaining.Count -eq 1 -and $a.Remaining[0] -like 'aws_s3_bucket.x*')
    $msgs = @(Get-ConftestFailureMessages '[{"filename":"x","successes":2}]')
    Test-That 'conftest: a result with no failures gives no messages' ($msgs.Count -eq 0)
    $a = Select-ConftestExceptions @('module.database.aws_db_instance.this: some other problem') $conftestEntry
    Test-That 'conftest: a different message on the same resource is not excepted' ($a.Remaining.Count -eq 1)

    # --- stale exceptions ---
    $both = (Read-Entries @((New-Entry @{}), (New-Entry @{ id = 'EXC-0002'; tool = 'conftest'; rule = 'owner-tag'; resource = 'aws_s3_bucket.x' }))).Active
    Test-That 'stale: an exception that was not used is reported' (@(Get-UnusedExceptions $both 'checkov' @()).Count -eq 1)
    Test-That 'stale: a used exception is not reported' (@(Get-UnusedExceptions $both 'checkov' @('EXC-0001')).Count -eq 0)
    Test-That 'stale: only the exceptions of the asked tool are looked at' (@(Get-UnusedExceptions $both 'conftest' @()).Count -eq 1)

    # --- inline skips ---
    $skipDir = Join-Path $tmp 'skips'
    New-Item -ItemType Directory -Path $skipDir | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $tmp 'elsewhere') | Out-Null
    Set-Content -LiteralPath (Join-Path $tmp 'elsewhere\other.tf') -Value '#checkov:skip=CKV_AWS_18:not scanned'
    Set-Content -LiteralPath (Join-Path $skipDir 'main.tf') -Value "resource `"aws_s3_bucket`" `"x`" {`n  #checkov:skip=CKV_AWS_18:reason`n}"
    New-Item -ItemType Directory -Path (Join-Path $skipDir '.terraform') | Out-Null
    Set-Content -LiteralPath (Join-Path $skipDir '.terraform\provider.tf') -Value '#checkov:skip=CKV_AWS_18:ignored'
    $hits = @(Find-InlineCheckovSkips $tmp @('skips', 'nothere'))
    Test-That 'inline skips are found, .terraform folders and missing folders are ignored' ($hits.Count -eq 1 -and $hits[0] -like 'skips?main.tf:2')
}
finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}

if ($script:failures -gt 0) {
    Write-Host "$($script:failures) of $($script:count) exception tests failed."
    exit 1
}
Write-Host "PASS  all $($script:count) exception tests passed"
exit 0
