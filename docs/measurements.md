# Measurements: `examples/dummy-env` and the checks

Everything here was measured once on 2026-12-13, by running the scripts in this repository. Nothing
was applied to AWS, so **the time to create real resources is not measured**. Numbers are small
samples (3 local runs, 8 CI runs) and are reported as minimum, median and maximum, not as one
"speed".

## Setup

| | |
|---|---|
| Laptop | Intel Core i7-7820HQ, 4 cores (8 threads), 15.9 GB RAM, Windows |
| Tools | Terraform 1.17.2, Checkov 3.4.14, Conftest 0.71.1 (Docker image, pinned by digest) |
| Terraform plugin cache | on (`TF_PLUGIN_CACHE_DIR`) |
| CI | GitHub Actions, `ubuntu-latest`, no plugin cache |

## What `dummy-env` contains

The offline plan (`.plan/dummy-env.json`, 104,738 bytes; the binary plan is 27,032 bytes) has
**35 entries**. 34 are marked "create". The remaining one is `aws_iam_policy_document`, which is
a data source, not something that is created.

**23 entries** have `tags_all` in the planned state. Those are the resources the Owner tag rule
checks. The other 12 cannot carry tags. By type, the counts add up to that number: 4 route table
associations, 6 sub-resources of the S3 bucket (public access block, encryption, versioning,
ownership controls, bucket policy, lifecycle), 1 IAM role policy attachment, and the data source.
This split was derived from the type counts below, not checked entry by entry.

| Count | Type | Count | Type |
|---:|---|---:|---|
| 4 | `aws_subnet` | 1 | `aws_s3_bucket_policy` |
| 4 | `aws_route_table_association` | 1 | `aws_s3_bucket_lifecycle_configuration` |
| 2 | `aws_vpc_security_group_egress_rule` | 1 | `aws_s3_bucket_public_access_block` |
| 2 | `aws_vpc_security_group_ingress_rule` | 1 | `aws_s3_bucket_server_side_encryption_configuration` |
| 2 | `aws_security_group` | 1 | `aws_s3_bucket_versioning` |
| 2 | `aws_route_table` | 1 | `aws_s3_bucket_ownership_controls` |
| 1 | `aws_db_instance` | 1 | `aws_s3_bucket` |
| 1 | `aws_db_subnet_group` | 1 | `aws_iam_role` |
| 1 | `aws_vpc` | 1 | `aws_iam_role_policy_attachment` |
| 1 | `aws_internet_gateway` | 1 | `aws_iam_policy_document` (data source) |
| 1 | `aws_default_security_group` | 1 | `aws_ecs_task_definition` |
| 1 | `aws_ecs_cluster` | 1 | `aws_ecs_service` |
| 1 | `aws_cloudwatch_log_group` | | |

All five modules are used. The Checkov baseline passes 24 checks on the same folder with 0 failed.

## How long the checks take on the laptop

Each script was run 3 times in a row from the repository root with Docker Desktop running. All
runs ended with exit code 0.

| Script | Run 1 | Run 2 | Run 3 | Min | Median | Max |
|---|---:|---:|---:|---:|---:|---:|
| `validate.ps1 -Check` | 89.2 s | 105.4 s | 111.2 s | 89.2 s | 105.4 s | 111.2 s |
| `policy-check.ps1` | 69.6 s | 47.1 s | 50.4 s | 47.1 s | 50.4 s | 69.6 s |
| `plan-check.ps1` | 67.7 s | 46.7 s | 65.9 s | 46.7 s | 65.9 s | 67.7 s |

What this shows, and what it does not:

- Run times differ a lot between runs of the same script (the gap between the slowest and the
  fastest run is about 25 percent of the fastest for `validate.ps1 -Check`, 48 percent for
  `policy-check.ps1` and 45 percent for `plan-check.ps1`). One run is not a speed.
- `validate.ps1 -Check` was the slowest of the three, slower than `plan-check.ps1`, which runs
  Terraform twice and Docker. The cause was not investigated, so none is claimed.
- Nothing else was controlled: other programs may have been running on the laptop.

## How long CI takes

Run durations as shown on the GitHub Actions page. The three jobs run in parallel, so a run lasts
about as long as its slowest job. Per-job times were not captured.

| Run | Trigger | Result | Duration |
|---|---|---|---:|
| CI #1 | pull request | failed (scripts exited with the wrong code, ADR-0006) | 65 s |
| CI #2 | pull request | passed | 69 s |
| CI #3 | pull request | passed | 59 s |
| CI #4 | `main` | passed | 66 s |
| CI #5 | pull request (Dependabot) | passed | 59 s |
| CI #6 | pull request | passed | 66 s |
| CI #7 | `main` | passed | 56 s |
| CI #8 | pull request | passed | 64 s |
| CI #9 | `main` | passed | 65 s |

For the 8 passing runs: minimum 56 s, median 64.5 s, maximum 69 s.

## Do not compare the two tables directly

The laptop and CI differ in operating system, hardware, plugin cache and what runs in parallel.
The laptop scripts run one after another, and CI runs them as three parallel jobs. The tables
show how long each takes in its own place. They do not show that one is faster than the other.

## Not measured

- Time to create (`terraform apply`) or destroy the environment, and its cost. No AWS account was
  used.
- Per-job time in CI, and the CI runner's hardware.
- The full Checkov scan that feeds the Security tab.
- Time spent downloading the Conftest image the first time.

## Reproduce

From the repository root, with Docker Desktop running:

```
$env:TF_PLUGIN_CACHE_DIR = "$HOME\.terraform.d\plugin-cache"
function T($label, [scriptblock]$sb) { 1..3 | ForEach-Object { $sw = [Diagnostics.Stopwatch]::StartNew(); & $sb *> $null; $sw.Stop(); "{0}: run {1} = {2:N1} s (exit {3})" -f $label, $_, $sw.Elapsed.TotalSeconds, $LASTEXITCODE } }
T "validate -Check" { powershell -ExecutionPolicy Bypass -File .\scripts\validate.ps1 -Check }
T "policy-check" { powershell -ExecutionPolicy Bypass -File .\scripts\policy-check.ps1 }
T "plan-check" { powershell -ExecutionPolicy Bypass -File .\scripts\plan-check.ps1 }
```

The plan figures come from `.plan\dummy-env.json`, which `plan-check.ps1` writes:

```
$p = Get-Content .plan\dummy-env.json -Raw | ConvertFrom-Json; $rc = @($p.resource_changes)
$rc.Count
@($rc | Where-Object { $_.change.actions -contains 'create' }).Count
@($rc | Where-Object { $_.change.after -and $_.change.after.PSObject.Properties.Name -contains 'tags_all' }).Count
$rc | Group-Object type | Sort-Object Count -Descending
```
