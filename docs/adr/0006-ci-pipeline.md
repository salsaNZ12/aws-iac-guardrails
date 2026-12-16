# ADR-0006: CI runs the same scripts as the laptop, with pinned actions and no AWS access

Status: accepted

## Context

The checks (`validate`, `policy-check`, `plan-check`) already run on a laptop. CI must run them on
every pull request and on `main`, and must not become a second, slightly different implementation.
CI is also an attack surface: in March 2026 a widely used scanning action had its version tags
replaced with malicious code (see the history of `trivy-action`), and every pipeline that referred
to a tag was exposed.

## Decision

1. **One script per check, shared by laptop and CI.** The workflow only installs tools and calls
   `scripts/validate.ps1 -Check`, `scripts/policy-check.ps1` and `scripts/plan-check.ps1`. PowerShell
   is preinstalled on GitHub's Ubuntu runners, so the same files run on Windows and Linux. `-Check`
   makes formatting a failure in CI instead of silently rewriting files.
   Scripts end with an explicit `exit 0`: the `shell: pwsh` step of GitHub Actions exits with the
   exit code of the last external command, and the last command of a check is a violation example
   that is supposed to fail (found on the first CI run, when both scripts printed success and
   still failed the job).
2. **Three jobs, in parallel:** `Terraform validate`, `Checkov policy check`, `Conftest plan check`.
   They are independent, so one failure does not hide the others. These job names are the ones
   the branch ruleset should require.
3. **Actions are pinned to a full commit SHA**, with the version in a comment. Tags can be moved,
   SHAs cannot. Versions were chosen at least two weeks old. Dependabot opens a pull request for
   each update, and CI runs on it before it can be merged.
4. **Least privilege.** The workflow default is `contents: read`. Only the Checkov job also gets
   `security-events: write`, to upload results. Checkout does not keep the token
   (`persist-credentials: false`). No job has AWS credentials, and nothing is applied. Plans use
   the mock credentials from ADR-0005.
5. **Scan results in the Security tab.** After the baseline check, a second Checkov run scans
   `modules/` with every check and writes SARIF. It uses `--soft-fail`: it shows the hardening
   backlog and never fails the build. Only `modules/` is scanned, so the violation examples
   (wrong on purpose) do not appear as real alerts. Pull requests from forks cannot upload.
6. **Pinned tools.** Terraform 1.17.2, Checkov 3.4.14 (`requirements-dev.txt`) and the Conftest
   image by digest (v0.71.1), the same versions used while writing the rules.

## Alternatives considered

- **Separate bash steps in the workflow.** Simple, but every rule would exist twice, and the
  two copies would drift.
- **The Checkov GitHub Action.** Convenient, but it is one more third-party action in the
  pipeline. A pinned version from PyPI gives the same result with less to trust.
- **Apply from CI with OIDC.** The right next step for a real platform, but it touches an AWS
  account and costs money. Out of scope for the first version.

## Consequences

- **Provider versions are not locked.** `.terraform.lock.hcl` is ignored by Git, so each run
  resolves the newest AWS provider allowed by `~> 6.0`. A new provider release can make CI fail
  (a deprecation, a new validation) on code that did not change. That is a known trade-off, and it
  is how the `aws_region.id` warning was found. Committing the lock file is the alternative.
  *Changed by ADR-0013: the environments in `examples/` are now locked. The modules still are not.*
- Running Conftest in CI needs Docker Hub to be reachable. A pull-rate limit would show up as a
  failed `plan-check` job, not as a policy failure.
- A required status check must have run at least once before GitHub lets it be selected in a
  ruleset, so the ruleset is updated after the first green run.
