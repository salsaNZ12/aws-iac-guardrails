# aws-iac-guardrails

[![CI](https://github.com/salsaNZ12/aws-iac-guardrails/actions/workflows/ci.yml/badge.svg)](https://github.com/salsaNZ12/aws-iac-guardrails/actions/workflows/ci.yml)

A small library of reusable Terraform modules for AWS, plus policy-as-code guardrails that check a
configuration **before** it is applied.

> **Status: first version done, tried once on real AWS.** The five modules (network, security-group,
> rds-postgres, s3-bucket, ecs-service) exist, with a Checkov baseline, a Conftest rule for the Owner tag,
> module tests, and CI that runs them on every pull request. Three of them (network, security-group,
> s3-bucket) were applied once to a real AWS account and destroyed again (ADR-0021). The other two never
> were. The roadmap boxes below are checked only when the work exists and has been run.

[![The guardrails scorecard page](docs/images/scorecard.png)](https://salsanz12.github.io/aws-iac-guardrails/)

*The scorecard page, which CI builds from the repository's own files. This is a screenshot of 2026-12-25; the live page is rebuilt on every merge.*

## Why this exists

When infrastructure is built by hand or with one-off commands, every environment ends up a little
different. That makes troubleshooting slower and lets security mistakes (an open storage bucket,
an unencrypted database, a resource nobody owns) live until an incident or an audit finds them.

This project explores a simple answer:

1. **Standard modules** with safe defaults, so an environment is assembled from known parts.
2. **Policy checks before apply**, so a mistake is rejected when it is written, not after it runs.
3. **Written procedures** (SOP and playbook) so someone else can repeat the work.

It is a personal learning and portfolio project. It is not a product, and it makes no claim
about production readiness.

## Intended workflow

```mermaid
flowchart LR
  A[Write or call a module] --> B[terraform plan]
  B --> C{Policy check}
  C -- pass --> D[terraform apply]
  C -- fail --> E[Fix the configuration]
  E --> A
```

Planned checks (examples for the first version):

- An S3 bucket must not be public.
- An RDS instance must be encrypted.
- Every resource must carry an `Owner` tag.

## Layout

```
modules/     reusable Terraform modules (network, security-group, rds-postgres, s3-bucket, ecs-service)
policies/    Checkov and Conftest (Rego) rules
examples/    dummy-env (must pass) and violations (must be rejected)
scripts/     one command for fmt, validate, plan and policy check
docs/        SOP, policy-check playbook, tool comparison, ADRs
```

## Roadmap

- [x] 1. Repository scaffold, README, LICENSE, ADR for tool choices
- [x] 2. Modules: network and security-group
- [x] 3. Modules: RDS, S3 and ECS
- [x] 4. Checkov and Conftest rules, with `violations/` examples that must be rejected
- [x] 5. CI, with scan results shown in the GitHub Security tab
- [x] 6. SOP, playbook, tool comparison report, and measuring `dummy-env`

After the first version: policy exceptions that expire (ADR-0007), module tests that need no AWS
account (ADR-0008), and the comparison of static scanning against plan scanning
([docs/tool-comparison.md](docs/tool-comparison.md)) are done, and so are:

- the [scorecard page](https://salsanz12.github.io/aws-iac-guardrails/), which CI builds from the
  repository's own files (ADR-0015);
- a CI job that runs the plan check with OpenTofu (ADR-0016);
- a mapping from the baseline checks to the CIS AWS Foundations Benchmark (ADR-0017);
- a pull request comment with the monthly cost change, from Infracost (ADR-0019);
- a manual check that GitHub can sign in to AWS without a stored key (ADR-0020);
- one apply and destroy of three modules on real AWS, with the result checked from AWS itself (ADR-0021).

Decided against: publishing the modules on the Terraform Registry and a documentation site (ADR-0018).

## Tools

| Purpose | Tool |
|---|---|
| Infrastructure as code | Terraform. CI also runs the plan check with OpenTofu, as a check that is not required (ADR-0016) |
| Policy check on `.tf` files | [Checkov](https://www.checkov.io/) |
| Policy check on the plan | [Conftest](https://www.conftest.dev/) (Open Policy Agent, Rego) |
| Secret scan | [gitleaks](https://github.com/gitleaks/gitleaks), from its Docker image (ADR-0011) |
| Provider versions | `.terraform.lock.hcl` in each environment under `examples/`, made by `scripts/lock-providers.ps1` (ADR-0013) |
| Lint | [TFLint](https://github.com/terraform-linters/tflint) with the AWS rule set, from its Docker image (ADR-0012) |
| Cost estimate | [Infracost](https://www.infracost.io/), a comment on pull requests, optional (ADR-0019) |

Everything is open source. The reasons and the alternatives are in
[ADR-0001](docs/adr/0001-tool-choices.md).

## Set up on Windows (PowerShell)

Needs Git, Terraform, Python 3.11 or newer, and Docker Desktop.

```
python -m venv .venv
.\.venv\Scripts\pip install -r requirements-dev.txt
.\.venv\Scripts\python -m checkov.main --version
.\.venv\Scripts\pre-commit install
docker run --rm openpolicyagent/conftest --version
```

`pre-commit install` adds Git hooks: whitespace, YAML, private-key and large-file checks,
`terraform fmt` and a secret scan (needs Docker Desktop) before each commit, and the module-docs
check and the TFLint lint before each push. Run all of them by hand with `.\.venv\Scripts\pre-commit run --all-files`.
CI runs the same checks, so the hooks are a convenience, not the gate. See
[ADR-0010](docs/adr/0010-pre-commit-hooks.md) and
[ADR-0011](docs/adr/0011-secret-scanning-with-gitleaks.md) and
[ADR-0012](docs/adr/0012-tflint.md).

Check that the modules and the example environment are formatted and valid (no AWS account needed):

```
.\scripts\validate.ps1          # formats the files
.\scripts\validate.ps1 -Check   # only reports unformatted files (what CI runs)
```

Run the module tests (a mocked AWS provider, so no AWS account is needed):

```
.\scripts\test-modules.ps1                  # every module
.\scripts\test-modules.ps1 -Module network  # one module
```

Generate the tables in the module READMEs from the code (needs Docker Desktop, no AWS account):

```
.\scripts\docs.ps1           # rewrite the tables
.\scripts\docs.ps1 -Check    # only report a README that is out of date (what CI runs)
```

Lint the Terraform code with TFLint (needs Docker Desktop and internet access, because the AWS
plugin is downloaded on each run; no AWS account). It checks every module and `examples/dummy-env`:

```
.\scripts\lint.ps1
```

Scan for secrets such as access keys (needs Docker Desktop, no AWS account). The script proves the
scanner works with a fake key first, then scans every tracked and new file:

```
.\scripts\secrets-check.ps1
```

Run the policy checks (no AWS account needed). The example environment must pass, and every
example in `examples/violations` must be rejected:

```
.\scripts\policy-check.ps1   # Checkov baseline, reads the files
.\scripts\plan-check.ps1     # Conftest Owner tag rule, reads an offline plan (needs Docker)
```

Checkov runs from the virtual environment. Conftest runs from its official Docker image, because
it has no package in winget. Terraform 1.17.2 was used while writing this.

## Versions

The repository has one version, a Git tag such as `v0.1.0` (ADR-0014). All modules are released
together, and the changelog says what changed. Pin a module to a tag:

```hcl
module "bucket" {
  source = "git::https://github.com/salsaNZ12/aws-iac-guardrails.git//modules/s3-bucket?ref=v0.1.0"
  # inputs as in the module README
}
```

`0.x` means the interface may still change. A change that can break a user is marked **Breaking:**
in [CHANGELOG.md](CHANGELOG.md).

## Documentation

- [SOP](docs/sop.md): how to add a module, add a rule to the Checkov baseline, update CI dependencies and provider locks, and make a release.
- [Scorecard page](https://salsanz12.github.io/aws-iac-guardrails/): which module passes which Checkov baseline check, the active policy exceptions and the locked provider versions, rebuilt from the repository's files on every merge to `main` and every Monday.
- [Decisions (ADRs)](docs/adr): why each tool and rule was chosen, with the alternatives, ADR-0001 to ADR-0020.
- [CIS mapping](docs/cis-mapping.md): which CIS AWS Foundations Benchmark recommendation each baseline check relates to, and what the baseline does not reach. Informational, not a compliance claim (ADR-0017).
- [Policy-check playbook](docs/playbook-policy-check.md): what to do when a check is red.
- [Checkov vs Conftest](docs/tool-comparison.md): what each tool saw in this repository, measured.
- [Measurements](docs/measurements.md): what `dummy-env` contains, and how long the checks take.
- Module READMEs: each module's Requirements, Inputs, Outputs and Resources tables are generated from
  its code with [terraform-docs](https://terraform-docs.io/) (ADR-0009).
- [Contributing](CONTRIBUTING.md): how a change is made and checked.
- [Security policy](SECURITY.md): how to report a problem.

## Cost and safety

- Writing modules and running policy checks on `.tf` files needs no AWS account and costs nothing.
- Running `terraform apply` creates real resources, and some are billed by the hour. Nothing in CI
  applies anything. The one time modules were applied (ADR-0021, SOP-13) it was by hand, from AWS
  CloudShell, with no access key, and followed this rule: apply, verify, destroy in the same session.
  `rds-postgres`, `ecs-service` and any NAT gateway have an hourly charge and were not applied.
- The Infracost comment on pull requests estimates cost from the code. It runs only when switched on, and needs a token from the Infracost account (SOP-11). It is an estimate, not a bill.
- Never commit `*.tfstate`, `*.tfvars`, `.env` or any access key. The `.gitignore` blocks the usual
  files, but it does not replace care.

## Known limitations

- The policy baseline is small on purpose (S3 not public, RDS encrypted and private, security group
  basics). Everything else Checkov knows is a backlog, not enforced.
- The five modules are checked with `terraform validate`, the Checkov baseline, and the Conftest
  rule on an offline plan of `examples/dummy-env`. `network`, `security-group` and `s3-bucket` were
  also applied once to a real AWS account and destroyed (ADR-0021). `rds-postgres` and `ecs-service`
  have not been planned or applied against a real AWS account.
- The module tests use a mocked AWS provider. They prove the module's own logic, not that AWS
  accepts the result. The IAM policy documents the modules build are not asserted (ADR-0008).
- The secret scan reads the files as they are now. It does not search Git history, so a secret that
  was committed and later deleted is not found (ADR-0011).
- TFLint downloads its AWS plugin on each run, so the plugin is pinned by version in `.tflint.hcl`,
  not by digest, and the lint needs internet access (ADR-0012). `examples/violations` is not linted.
- The scorecard page shows what the Checkov baseline and the repository's files say. It does not show the Owner tag rule (it needs Terraform and Docker) or test results, and its numbers can be a week old (ADR-0015).
- The Infracost comment is an estimate: on its first run 6 of the 35 resources it found had no price (subnets, a task definition and a VPC), and the token it needs expires and must be renewed (ADR-0019).
- The OpenTofu job runs only the plan check. OpenTofu 1.13.11 rejects `override_during` in the `ecs-service` test, so the module tests are not run with it (ADR-0016).
- The CIS mapping is informational. It is not a compliance claim (ADR-0017).
- AWS only. Multi-cloud is out of scope.
- CI runs the same checks on every pull request, but nothing is applied and the pull request checks have no AWS access. A workflow that is started by hand can sign in to AWS with a role that has no permissions, to show that OIDC works without a stored key (ADR-0020). The environments in `examples/` have their provider versions locked; the modules do not, on purpose, so a new provider release can still make the module checks fail on unchanged code (ADR-0013).
- Real AWS was tried once, for three modules, in one region (`ap-southeast-2`). Nothing was run over time
  or under load, and `rds-postgres` and `ecs-service` are not tested there (ADR-0021).

## License

[MIT](LICENSE)
