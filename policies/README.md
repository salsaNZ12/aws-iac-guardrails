# Policies

## Checkov baseline

`checkov/baseline.yaml` lists the Checkov checks that must pass. See
[ADR-0004](../docs/adr/0004-policy-baseline.md) for why it is a short allowlist.

| Theme | Checks |
|---|---|
| S3 buckets are not public | `CKV2_AWS_6`, `CKV_AWS_53`, `CKV_AWS_54`, `CKV_AWS_55`, `CKV_AWS_56` |
| RDS is encrypted and private | `CKV_AWS_16`, `CKV_AWS_17` |
| Security groups | `CKV_AWS_23` (descriptions), `CKV_AWS_24` (no open SSH), `CKV_AWS_25` (no open RDP) |

Coming in stage 4b: a Conftest (Rego) rule that every resource in the plan has an `Owner` tag.

## How the rules are tested

```
.\scripts\policy-check.ps1
```

- `examples/dummy-env` must pass with no failed checks.
- Each folder in `examples/violations` is a configuration that is wrong on purpose. It must be
  rejected, and the checks listed in its `expected-checks.txt` must be among the failures.

## See everything Checkov finds (not enforced)

```
.\.venv\Scripts\python -m checkov.main -d examples\dummy-env --framework terraform --compact --quiet
```

That output is the hardening backlog: useful reading, but not part of pass or fail.
