# Changelog

All notable changes are listed here. The format follows Keep a Changelog.

## [Unreleased]

### Added
- ADR-0021: one apply and destroy of `network`, `security-group` and `s3-bucket` (from tag `v0.2.0`) on real AWS, from CloudShell, with what was checked and what was not. `docs/sop.md` gets SOP-13, the steps to repeat it.
- README: a screenshot of the scorecard page (`docs/images/scorecard.png`).

### Changed
- Scorecard page: the closing note no longer says that nothing was applied to an AWS account. It says that none of the page's results come from an AWS account, and points to ADR-0021 for the one trial.
- README and CONTRIBUTING: the status, the cost and safety notes and the known limitations now say that three modules were applied once to real AWS and destroyed, and that `rds-postgres` and `ecs-service` were not.

## [0.2.0] - 2026-12-23

No file under `modules/`, `examples/` or `policies/` changed since 0.1.0, so the modules behave as in 0.1.0. This release adds checks, workflows and documents around them. Nothing in it has been applied to a real AWS account.

### Added
- Scorecard page: `scripts/scorecard.py` runs the Checkov baseline on each module, on `examples/dummy-env` and on the violation examples, reads the exceptions and the provider lock files, and writes a static page (`site/index.html`, `site/scorecard.json`). `.github/workflows/scorecard.yml` builds it on every pull request and publishes it to GitHub Pages from `main` (also every Monday and on request). GitHub Pages must be switched on once (Settings, Pages, Source: GitHub Actions).
- ADR-0015: the scorecard page, built from the repository's own files. `docs/sop.md` gets SOP-9.
- CI job `OpenTofu compatibility`: runs `plan-check.ps1` (Rego tests, then plan and the Owner tag rule) with OpenTofu 1.13.11 instead of Terraform, through a link named `terraform` that points at `tofu`. It is not a required check. The first run showed that OpenTofu 1.13.11 rejects `override_during` in the `ecs-service` test, so `validate.ps1` and `test-modules.ps1` are not run with it (ADR-0016). `opentofu/setup-opentofu` v2.0.2 is pinned to its commit SHA.
- ADR-0016: CI also runs the checks with OpenTofu. `docs/sop.md` gets SOP-10 (update the OpenTofu version).
- `docs/cis-mapping.md`: a hand-written, informational table from the baseline checks to CIS AWS Foundations Benchmark v5.0.0 recommendations, with what is not covered. ADR-0017. SOP-2 gets a step to keep it current.
- ADR-0018: why the modules are not published on the Terraform Registry and why there is no documentation site, with what would change that.
- Workflow `.github/workflows/infracost.yml`: a pull request comment with the monthly cost change (Infracost, `infracost/actions/diff` v5.0.2 pinned to its commit SHA). Skipped unless the variable `INFRACOST_ENABLED` is `true` and the secret `INFRACOST_API_KEY` exists; not a required check; no AWS access. ADR-0019. `docs/sop.md` gets SOP-11.
- Workflow `.github/workflows/aws-oidc-check.yml`: a manual check that GitHub can sign in to AWS with OIDC and no stored key. It prints the claims of the OIDC token, and, when the secret `AWS_OIDC_ROLE_ARN` exists, assumes a role that has no permissions and prints its name. `aws-actions/configure-aws-credentials` v6.3.2 is pinned to its commit SHA. ADR-0020 (amends ADR-0006). `docs/sop.md` gets SOP-12.

### Changed
- README: the status line, the layout heading, the tools table, the "after the first version" list, the cost and safety notes and the known limitations now match what exists (OpenTofu job, CIS mapping, Infracost, OIDC check, ADR-0018).
- ADR-0020 and SOP-12: record the first two real runs of the AWS OIDC check (the newer `sub` format, the role assumed, the last step masked as `***`) and what is still not covered.
- README: links the scorecard page, lists it under Documentation, and notes what it does not show. ADR-0015 records what was tried on the first run.
- `.gitignore`: the `site/` folder, made by the scorecard script, is ignored.
- ADR-0007: records a trial of the exception mechanism on a real plan (a valid, an expired and a stale entry).
- `docs/sop.md`: SOP-8 step 4 says what `git log -1` shows after a merge.

## [0.1.0] - 2026-12-16

First release. Nothing in it has been applied to a real AWS account.

### Added
- Repository scaffold: README, MIT license, `.gitignore`, `.gitattributes`, pinned
  `requirements-dev.txt`.
- ADR-0001: choice of Terraform, Checkov and Conftest, with the alternatives considered.
- Module `network`: VPC with public and private subnets, no NAT gateway, locked default security group.
- Module `security-group`: starts closed, rules as separate resources, rejects `0.0.0.0/0` except for ports 80 and 443.
- `scripts/validate.ps1`: formats the Terraform files and validates every module.
- ADR-0002: module design rules.
- Module `rds-postgres`: encrypted, private, backed up; the administrator password is managed by RDS in Secrets Manager.
- Module `s3-bucket`: all public access blocked, encrypted, TLS required, versioning on by default.
- Module `ecs-service`: Fargate service that rejects the `latest` tag, with a read-only root filesystem and a least-privilege execution role.
- ADR-0003: defaults for the database, bucket and service modules.
- Checkov policy baseline (`policies/checkov/baseline.yaml`): S3 not public, RDS encrypted and private, security group basics.
- `examples/dummy-env` (must pass) and `examples/violations` (must be rejected), with `expected-checks.txt` per violation.
- `scripts/policy-check.ps1`: runs the baseline against the example and the violations.
- `scripts/validate.ps1` also validates `examples/dummy-env`.
- ADR-0004: the policy baseline is a short allowlist.
- Conftest rule `policies/conftest/owner_tag.rego`: every taggable resource in a plan has an Owner tag, with Rego unit tests.
- `scripts/plan-check.ps1`: plans the example environment and the violation offline and checks the rule.
- `examples/violations/missing-owner-tag`.
- Module `network`: optional `availability_zones` input, so a plan can run without AWS access.
- ADR-0005: the Owner tag rule runs on the plan, with Conftest.
- GitHub Actions workflow `.github/workflows/ci.yml`: Terraform validate, Checkov policy check and Conftest plan check, with Checkov scan results uploaded to the Security tab.
- `.github/dependabot.yml`: weekly updates for pinned GitHub Actions and Checkov.
- ADR-0006: CI runs the same scripts as the laptop, with pinned actions and no AWS access.
- `docs/sop.md`: how to add a module, add a rule to the Checkov baseline, and update CI dependencies.
- `docs/playbook-policy-check.md`: what to do when a required check is red.
- `docs/tool-comparison.md`: Checkov vs Conftest, measured on this repository.
- `docs/measurements.md`: what `examples/dummy-env` contains, and how long the scripts and CI take.
- Policy exceptions: `policies/exceptions.json` (empty), `scripts/exceptions.ps1` and `scripts/exceptions-selftest.ps1`. An exception covers one rule on one resource, names an owner, a reason and an approver, and ends within 90 days. CI fails on expired, stale or invalid entries.
- ADR-0007: policy exceptions are time-boxed and enforced by CI.
- `SECURITY.md`, `CONTRIBUTING.md`, `.github/CODEOWNERS` and a pull request template.
- Module tests: `modules/*/tests/*.tftest.hcl` run `terraform test` with a mocked AWS provider (no AWS account), and `scripts/test-modules.ps1` runs them. CI runs them in the `Terraform validate` job.
- ADR-0008: modules are tested with `terraform test` and a mocked provider.
- Generated module docs: `.terraform-docs.yml` and `scripts/docs.ps1` fill the Requirements, Inputs, Outputs and Resources tables of every module README from the code with terraform-docs (pinned by digest). `docs.ps1 -Check` runs in the `Terraform validate` job and fails when a README is out of date.
- ADR-0009: module docs are generated from the code.
- Secret scan: `scripts/secrets-check.ps1` runs gitleaks from a Docker image pinned by digest. It first proves the scanner works (a fake access key built at run time must be found, a clean file must pass), then scans every tracked and new file. It runs as a `secrets-check` pre-commit hook and as the `Secret scan` job in CI.
- ADR-0011: secret scanning with gitleaks, from a pinned image.
- TFLint: `.tflint.hcl` (built-in `recommended` rules plus the AWS plugin v0.50.0) and `scripts/lint.ps1`, which runs TFLint v0.66.0 from a Docker image pinned by digest on every module and on `examples/dummy-env`. It runs as a `tflint` pre-commit hook on push and as the `TFLint` job in CI.
- ADR-0012: linting with TFLint.
- Provider lock files: the environments in `examples/` commit their `.terraform.lock.hcl`, with checksums for Windows, Linux and macOS. `scripts/lock-providers.ps1` creates and upgrades them, and `-Check` runs first in the `Terraform validate` job. Dependabot gets a `terraform` entry with a 14-day cooldown.
- ADR-0013: provider versions are locked in the environments, not in the modules.
- ADR-0014: one version for the whole repository, released with a Git tag. `docs/sop.md` gets SOP-8 (make a release), and the README a Versions section.

### Changed
- `.gitignore`: lock files stay ignored in modules, and are tracked in `examples/`.
- `docs/sop.md`: new SOP-7 (update the provider lock files), and SOP-1 and SOP-2 say where a lock file belongs. `docs/playbook-policy-check.md`, README, CONTRIBUTING and ADR-0006 describe the change.
- `scripts/validate.ps1`: new `-Check` switch (fails on unformatted files instead of rewriting them), and tool errors are printed.
- `scripts/policy-check.ps1`: finds the virtual environment's Python on Windows and on Linux.
- `scripts/plan-check.ps1`: the Conftest image is pinned by digest.
- ADR-0005: the statement that a Checkov check cannot see through `merge()` is corrected after a test.
- `examples/violations/missing-owner-tag/main.tf`: the comment now says that the Checkov baseline also rejects the file, for another reason.
- README: roadmap stage 6 checked, links to the new documents, and the known limitations updated.
- `scripts/policy-check.ps1` and `scripts/plan-check.ps1`: apply the exceptions to the `dummy-env` results, print each use, fail on stale entries, and (policy-check) reject inline `checkov:skip` comments and run the exceptions self-test.
- `docs/playbook-policy-check.md`: the policy exceptions section replaces "there is no exception mechanism yet".
- README: policy exceptions moved from planned to done.
- Module `ecs-service`: an image with no tag (for example `nginx`) is now rejected, because it is pulled as `latest`. A tag other than `latest` or a digest is accepted. Found by the module tests, which now cover it.
- `docs/sop.md`: SOP-1 gets a step for the module tests, and the checks list includes `test-modules.ps1`.
- Module READMEs: the hand-written Inputs and Outputs tables are replaced by generated ones. `docs/sop.md` gets the docs step in SOP-1 and a new SOP-4 for updating the terraform-docs image.
- Pre-commit hooks (`.pre-commit-config.yaml`, ADR-0010): whitespace, end of file, YAML, merge conflict, case conflict, private key and large file checks, `terraform fmt` on commit, and the module-docs check on push. The generic hooks also run in CI. Dependabot keeps the hook revisions up to date.
- `docs.ps1` and `plan-check.ps1` stop with a clear message when Docker Desktop is not running.
- `docs/sop.md`: SOP-1 runs the secret scan, a new SOP-5 says how to update the gitleaks image, and the rules say that a pushed secret is revoked, not only deleted.
- `.github/workflows/ci.yml`: the generic pre-commit step skips `secrets-check`, because the `Secret scan` job runs it.
- `.github/workflows/ci.yml`: the generic pre-commit step also skips `tflint`, because the new `TFLint` job runs it.
- `docs/sop.md`: SOP-1 runs the lint, and a new SOP-6 says how to update the TFLint image and the AWS plugin.

[Unreleased]: https://github.com/salsaNZ12/aws-iac-guardrails/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/salsaNZ12/aws-iac-guardrails/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/salsaNZ12/aws-iac-guardrails/releases/tag/v0.1.0
