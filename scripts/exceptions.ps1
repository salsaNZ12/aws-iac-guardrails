# Policy exceptions: a small library, dot-sourced by policy-check.ps1 and plan-check.ps1.
# The exceptions live in policies/exceptions.json. The rules are in docs/adr/0007-policy-exceptions.md
# and the procedure is in docs/playbook-policy-check.md.
# Works in Windows PowerShell 5.1 and in PowerShell 7.

$script:ExceptionMaxDays = 90
$script:ExceptionWarnDays = 14
$script:ExceptionMinReasonLength = 20
$script:ExceptionRequiredFields = @('id', 'tool', 'rule', 'resource', 'owner', 'reason', 'risk', 'created', 'expires', 'approved_by', 'reference')

# For Conftest, the rule name stands for the exact message the rule prints for one resource.
$script:ConftestRuleMessages = @{ 'owner-tag' = 'the Owner tag is missing or empty' }

# ConvertFrom-Json in PowerShell 7 turns "2026-12-14" into a date, 5.1 leaves a string. Accept both.
function ConvertTo-ExceptionDate($Value) {
    if ($Value -is [datetime]) { return $Value.Date }
    $parsed = [datetime]::MinValue
    $ok = [datetime]::TryParseExact([string]$Value, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)
    if ($ok) { return $parsed.Date }
    return $null
}

function New-ExceptionResult($Active, $Errors, $Warnings) {
    return [pscustomobject]@{ Active = $Active.ToArray(); Errors = $Errors.ToArray(); Warnings = $Warnings.ToArray() }
}

# Reads and validates the exceptions file. Returns Active (valid and not expired), Errors and Warnings.
# An exception is valid through its expiry date and expired the day after.
function Read-PolicyExceptions([string]$Path, [datetime]$Today) {
    $errors = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]
    $active = New-Object System.Collections.Generic.List[object]
    if (-not (Test-Path -LiteralPath $Path)) {
        $errors.Add("exceptions file not found: $Path")
        return (New-ExceptionResult $active $errors $warnings)
    }
    try {
        $doc = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    }
    catch {
        $errors.Add("exceptions file is not valid JSON: $($_.Exception.Message)")
        return (New-ExceptionResult $active $errors $warnings)
    }
    if ($null -eq $doc -or $doc.schema -ne 1) {
        $errors.Add('exceptions file: "schema" must be 1')
        return (New-ExceptionResult $active $errors $warnings)
    }
    $items = @()
    if ($null -ne $doc.exceptions) { $items = @($doc.exceptions) }

    $seen = @{}
    $n = 0
    foreach ($e in $items) {
        $n++
        $label = "entry #$n"
        if ($e.PSObject.Properties.Name -contains 'id' -and "$($e.id)".Trim()) { $label = "$($e.id)" }
        $before = $errors.Count

        foreach ($f in $script:ExceptionRequiredFields) {
            if (-not ($e.PSObject.Properties.Name -contains $f) -or -not "$($e.$f)".Trim()) {
                $errors.Add("${label}: required field '$f' is missing or empty")
            }
        }
        if ($errors.Count -gt $before) { continue }

        if ("$($e.id)" -cnotmatch '^EXC-[0-9]{4}$') { $errors.Add("${label}: id must look like EXC-0001") }
        if ($seen.ContainsKey("$($e.id)")) { $errors.Add("${label}: id is used more than once") }
        $seen["$($e.id)"] = $true

        if ($e.tool -cnotin @('checkov', 'conftest')) { $errors.Add("${label}: tool must be 'checkov' or 'conftest'") }
        elseif ($e.tool -ceq 'checkov' -and "$($e.rule)" -cnotmatch '^CKV2?_[A-Z0-9]+_[0-9]+$') {
            $errors.Add("${label}: rule must be a Checkov check id such as CKV_AWS_17")
        }
        elseif ($e.tool -ceq 'conftest' -and -not $script:ConftestRuleMessages.ContainsKey("$($e.rule)")) {
            $errors.Add("${label}: rule must be one of: $($script:ConftestRuleMessages.Keys -join ', ')")
        }
        if ("$($e.resource)" -match '[\*\?\[\]]') { $errors.Add("${label}: resource must name exactly one resource, wildcards are not allowed") }
        if ($e.risk -cnotin @('low', 'medium', 'high')) { $errors.Add("${label}: risk must be low, medium or high") }
        if ("$($e.reason)".Trim().Length -lt $script:ExceptionMinReasonLength) {
            $errors.Add("${label}: reason must be at least $($script:ExceptionMinReasonLength) characters")
        }

        $created = ConvertTo-ExceptionDate $e.created
        $expires = ConvertTo-ExceptionDate $e.expires
        if ($null -eq $created) { $errors.Add("${label}: created must be a date written as yyyy-MM-dd") }
        if ($null -eq $expires) { $errors.Add("${label}: expires must be a date written as yyyy-MM-dd") }
        if ($null -ne $created -and $null -ne $expires) {
            $days = ($expires - $created).Days
            if ($created -gt $Today) { $errors.Add("${label}: created is in the future") }
            if ($days -le 0) { $errors.Add("${label}: expires must be after created") }
            elseif ($days -gt $script:ExceptionMaxDays) {
                $errors.Add("${label}: lasts $days days, the maximum is $($script:ExceptionMaxDays)")
            }
            if ($expires -lt $Today) {
                $errors.Add("${label}: expired on $($expires.ToString('yyyy-MM-dd')). Fix the cause and remove it, or add a new entry with a new id, a fresh reason and a new approval")
            }
            elseif (($expires - $Today).Days -le $script:ExceptionWarnDays) {
                $warnings.Add("${label}: expires on $($expires.ToString('yyyy-MM-dd')), in $(($expires - $Today).Days) day(s)")
            }
        }

        if ($errors.Count -eq $before) {
            $active.Add([pscustomobject]@{
                    id = "$($e.id)"; tool = "$($e.tool)"; rule = "$($e.rule)"; resource = "$($e.resource)"
                    owner = "$($e.owner)"; risk = "$($e.risk)"; expires = $expires.ToString('yyyy-MM-dd')
                })
        }
    }
    return (New-ExceptionResult $active $errors $warnings)
}

# Checkov: an exception covers one check on one resource, written as Checkov reports it
# (for a resource inside a module, for example module.artifacts.aws_s3_bucket.this).
function Select-CheckovExceptions($Failed, $Active) {
    $remaining = @(); $excepted = @(); $used = @()
    foreach ($f in @($Failed)) {
        if ($null -eq $f) { continue }
        $match = $null
        foreach ($e in @($Active)) {
            if ($e.tool -ceq 'checkov' -and $e.rule -ceq $f.check_id -and $e.resource -ceq $f.resource) { $match = $e; break }
        }
        if ($null -ne $match) { $excepted += [pscustomobject]@{ Failure = $f; Exception = $match }; $used += $match.id }
        else { $remaining += $f }
    }
    return [pscustomobject]@{ Remaining = $remaining; Excepted = $excepted; UsedIds = $used }
}

# Conftest: reads the failure messages out of "conftest test --output json".
function Get-ConftestFailureMessages([string]$JsonText) {
    $doc = $JsonText | ConvertFrom-Json
    $messages = @()
    foreach ($file in @($doc)) {
        foreach ($f in @($file.failures)) {
            if ($null -ne $f) { $messages += [string]$f.msg }
        }
    }
    return $messages
}

# Conftest: an exception covers one rule on one resource, so the whole message must match.
function Select-ConftestExceptions($Messages, $Active) {
    $remaining = @(); $excepted = @(); $used = @()
    foreach ($m in @($Messages)) {
        if ($null -eq $m) { continue }
        $match = $null
        foreach ($e in @($Active)) {
            if ($e.tool -ceq 'conftest' -and $m -ceq ('{0}: {1}' -f $e.resource, $script:ConftestRuleMessages[$e.rule])) { $match = $e; break }
        }
        if ($null -ne $match) { $excepted += [pscustomobject]@{ Message = $m; Exception = $match }; $used += $match.id }
        else { $remaining += $m }
    }
    return [pscustomobject]@{ Remaining = $remaining; Excepted = $excepted; UsedIds = $used }
}

# An active exception of this tool that was not needed in this run is stale: the problem it covered is gone.
function Get-UnusedExceptions($Active, [string]$Tool, $UsedIds) {
    return @(@($Active) | Where-Object { $_.tool -ceq $Tool -and @($UsedIds) -cnotcontains $_.id })
}

function Format-ExceptionUse($Exception, [string]$What) {
    return "EXCEPT $($Exception.id)  $What  (risk $($Exception.risk), owner $($Exception.owner), expires $($Exception.expires))"
}

# Inline Checkov skips in the code would bypass this mechanism, so they are not allowed.
function Find-InlineCheckovSkips([string]$Root, [string[]]$Folders) {
    $hits = @()
    foreach ($folder in $Folders) {
        $path = Join-Path $Root $folder
        if (-not (Test-Path -LiteralPath $path)) { continue }
        foreach ($file in Get-ChildItem -LiteralPath $path -Recurse -File -Filter '*.tf') {
            if ($file.FullName -match '[\\/]\.terraform[\\/]') { continue }
            foreach ($m in (Select-String -LiteralPath $file.FullName -Pattern 'checkov:skip' -SimpleMatch)) {
                $hits += "$($file.FullName.Substring($Root.Length).TrimStart('\', '/')):$($m.LineNumber)"
            }
        }
    }
    return $hits
}
