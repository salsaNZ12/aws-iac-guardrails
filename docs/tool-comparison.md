# Checkov vs Conftest: what each tool saw in this repository

This is a measured comparison, not a feature table. Every result below was produced by running
the tool on files in this repository (or, where stated, on a rebuilt copy). Speed is not covered
here; it is measured in stage 6c.

Versions: Checkov 3.4.14, Conftest 0.71.1 (official Docker image), Terraform 1.17.2.

## What each tool reads and enforces here

| | Checkov | Conftest |
|---|---|---|
| Reads | the `.tf` files | the JSON of a plan (`terraform show -json`) |
| Needs | Python virtual environment | Terraform and Docker (the plan runs offline, ADR-0005) |
| Enforced here | 10 baseline checks (S3 public access, RDS encryption and privacy, security group basics), `policies/checkov/baseline.yaml` | 1 rule: every taggable resource has a non-empty `Owner` tag, `policies/conftest/owner_tag.rego` |
| Script | `scripts/policy-check.ps1` | `scripts/plan-check.ps1` |

## Findings

### 1. Checkov rejects what Conftest cannot see

`policy-check.ps1` rejects all three violation examples through the baseline: `rds-unencrypted`
(CKV_AWS_16, CKV_AWS_17), `s3-public` (CKV_AWS_53 to 56) and `ssh-open` (CKV_AWS_24). Conftest has
no rule for any of these. The two tools cover different ground, so neither replaces the other.

### 2. The untagged bucket is rejected by both, for different reasons

Running the baseline on `examples/violations/missing-owner-tag` gave 0 passed and 1 failed:
`CKV2_AWS_6` (no public access block). A scan with every Checkov check gave 5 passed and 7
failed, and none of the 7 concerns tags. So Checkov rejects the file, but not for the missing
`Owner` tag, because the baseline has no tag rule. Conftest rejects it for the tag. The comment
in the example file said the baseline "cannot see" it; that was imprecise and is corrected.

### 3. Checkov can check tags, including through `merge()`

A custom check (`tags.Owner` must exist, see "Reproduce") was run with Checkov 3.4.14:

| Folder | Result |
|---|---|
| `examples/violations/missing-owner-tag` | 1 failed |
| `modules/s3-bucket` (tags built with `merge()` that includes `Owner`) | 1 passed |
| `examples/dummy-env` | no result printed |

On a rebuilt copy of the module (not on this repository), a module whose `merge()` had no
`Owner` was also rejected when the module folder itself was scanned. ADR-0005 first said a Checkov tag check "cannot see through
`merge()`". The test does not support that, and the ADR is corrected.

### 4. A tag built with `merge()` inside a module call stayed silent in Checkov

`dummy-env` creates its resources through the modules, and scanning that folder with the custom
check printed nothing, neither a pass nor a failure. That is a blind spot for exactly the kind of
tag this repository builds.

A rebuilt copy (not this repository, same Checkov version) narrowed it down. Scanned through the
folder that calls the module, a module with literal tags and no `Owner` was reported as failed
(`module.lit.aws_s3_bucket.this`), but a module whose tags come from `merge()` with module inputs
again produced nothing. Checkov's built-in check `CKV2_AWS_6` did report resources inside
modules (`module.good.aws_s3_bucket.this`), so Checkov does look inside module calls. Why the
`merge()` case stays silent was not investigated, and no explanation is claimed.

Conftest reads the final values from the plan, and its rule (`has_owner`) requires a non-empty
value after trimming spaces. Whether it also catches a caller that passes `owner = ""` is read
from the rule, not run (see "Not proven").

### 5. Some facts exist only in the plan

When a resource has no tags and the provider has no `default_tags`, the plan marks `tags_all` as
unknown. The first version of the Owner rule treated that as a warning and let the untagged bucket
through. `examples/violations/missing-owner-tag` exposed it, and the rule was fixed (ADR-0005).
This kind of behaviour is only visible on a plan.

## When to use which

These are conclusions drawn from the findings above, not extra measurements.

- **Checkov** for configuration mistakes visible in the files themselves (open ports, missing
  encryption, public buckets). It is fast to set up and needs no Terraform run.
- **Conftest** for rules about final values: tags, names, or anything built from inputs and
  decided only in the plan.
- **Both**, as here. Running both does not duplicate work, since they check different things.

## Not proven

- The custom Checkov check was tested only on S3 buckets.
- The empty-owner case (finding 4) comes from reading the Rego rule. It was not run as a test
  case, and no plan with `owner = ""` was produced.
- Other tools (Trivy, terraform-compliance, OPA run directly) were not tested.
- The rebuilt-module tests in findings 3 and 4 ran on a copy, not on this repository. That
  includes the `module.lit` result and the `CKV2_AWS_6` observation.
- Why a tag built with `merge()` stays silent in a module call (finding 4).
- Nothing here measures speed or cost. See stage 6c.

## Reproduce

Run from the repository root. The custom check is kept outside the repository on purpose.

```
New-Item -ItemType Directory -Force D:\checkov-tag-test | Out-Null
$y = @'
metadata:
  id: "CKV2_CUSTOM_1"
  name: "Owner tag is present"
  category: "GENERAL_SECURITY"
definition:
  cond_type: attribute
  resource_types:
    - aws_s3_bucket
  attribute: tags.Owner
  operator: exists
'@
[System.IO.File]::WriteAllText("D:\checkov-tag-test\owner.yaml", $y)
foreach ($d in "examples\violations\missing-owner-tag","modules\s3-bucket","examples\dummy-env") {
  Write-Host "== $d =="
  .\.venv\Scripts\python -m checkov.main -d $d --framework terraform `
    --external-checks-dir D:\checkov-tag-test --check CKV2_CUSTOM_1 --compact --quiet
}
```

The baseline and full-scan numbers in finding 2 come from:

```
.\.venv\Scripts\python -m checkov.main -d examples\violations\missing-owner-tag --config-file policies\checkov\baseline.yaml --compact --quiet
.\.venv\Scripts\python -m checkov.main -d examples\violations\missing-owner-tag --framework terraform --compact --quiet
```
