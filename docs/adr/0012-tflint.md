# ADR-0012: Linting with TFLint, from a pinned image

Status: accepted

## Context

`terraform validate` only proves that the code is valid Terraform. It does not find a variable that
nothing uses, a variable with no type, syntax that is deprecated, or an AWS value that does not
exist (for example an instance type that AWS does not offer). Checkov and Conftest (ADR-0004,
ADR-0005) judge security, not code quality. A linter fills that gap, and it needs no AWS account.

## Decision

1. **Use TFLint v0.66.0** with two rule sets, set in `.tflint.hcl`: the built-in `terraform` rules
   with the `recommended` preset, and the AWS plugin (`tflint-ruleset-aws` v0.50.0).
2. **Run TFLint from the official Docker image, pinned by digest** (the digest is in
   `scripts/lint.ps1`). This is the same pattern as Conftest, terraform-docs and gitleaks, so the
   laptop and CI run the same binary.
3. **One script for both places**: `scripts/lint.ps1`. It starts one container, downloads the plugin
   (`tflint --init`), then lints each folder in `modules/` and `examples/dummy-env` and keeps the
   exit codes apart: found problems, TFLint failed, plugin download failed.
4. **`examples/violations` is not linted.** Those files are wrong on purpose, and the policy checks
   already judge them. Linting them would only report a missing `required_version` that is there
   by design.
5. **Warnings fail the check** (`--minimum-failure-severity=warning`). A linter that only prints
   notices is not read.
6. **Where it runs**: a `tflint` pre-commit hook on push only (it needs Docker and internet access, as
   `module-docs` needs Docker), and a separate CI job, `TFLint`. The generic-hooks step in the Checkov
   job skips `tflint` through `SKIP`, as it does for the other local hooks.
7. **The built-in token is passed to the container in CI** (`GITHUB_TOKEN`, read-only contents), only to
   avoid GitHub's anonymous rate limit when the plugin is downloaded.

## Consequences

- The AWS plugin is downloaded from GitHub every time the script runs. It cannot be pinned by
  digest like the images. It is pinned by version in `.tflint.hcl`, and TFLint checks the
  signature of plugins that come from `terraform-linters`. A run without internet access fails with a
  clear message.
- Two things are pinned by hand and Dependabot reads neither: the image digest and the plugin
  version. SOP-6 has the steps. The age rule from SOP-3 applies to both.
- `TFLint` is a new CI job. It only blocks a merge once it is added to the required checks of the
  `protect-main` ruleset, which is a setting on GitHub and not a file in this repository.
- A new plugin version can add rules, so a new finding in unchanged code is possible.
- The whole run costs a plugin download, so it is slower than a plain script. It is not run on
  every commit for that reason.

## Not covered

- **Deep checking.** The AWS plugin can ask the AWS API whether a value really exists. That needs
  credentials, and the project runs without an AWS account, so it stays off.
- **Rules for naming and documentation.** The `recommended` preset is used as it is. Stricter rules
  (naming convention, documented variables and outputs) are not on. The module READMEs are
  generated from the descriptions (ADR-0009), so they are partly covered already.
- What was tested. The built-in rules were run with the real TFLint v0.66.0 on every module and
  on `examples/dummy-env`, and found nothing. `scripts/lint.ps1` was tried on Linux with PowerShell
  7, with the real TFLint binary and a stand-in for the `docker` command: a clean run, a run with a
  finding, a failed plugin download, a TFLint crash and Docker not running all behave as intended.
  **Not tried in the place where it was written:** the Docker image itself (including that it has
  a shell), the AWS plugin rules on this code, the script in Windows PowerShell 5.1, and the
  `TFLint` CI job. These are verified by the first run on the maintainer's laptop and by the pull
  request that adds them.

## Alternatives considered

- **The `terraform-linters/setup-tflint` GitHub Action**: pinned by SHA like our other actions, but it
  would run a different code path from the laptop. The script keeps one path. Rejected for now.
- **The `tflint-bundle` image**: deprecated by its maintainers in favour of plugin management through
  `.tflint.hcl`. Rejected.
- **Installing TFLint on each laptop**: not pinned, and different versions on different machines.
  Rejected, as for the other tools.
- **`antonbabenko/pre-commit-terraform`**: see ADR-0010. Rejected for the same reason.
