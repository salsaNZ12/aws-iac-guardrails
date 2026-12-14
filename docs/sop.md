# Standard operating procedures

How to make the changes this repository expects, step by step. Every change goes through a pull
request, and the three required checks (Terraform validate, which also runs the module tests,
Checkov policy check, and Conftest plan check) must be green before merge. If a check is red, see the
[policy-check playbook](playbook-policy-check.md).

All commands are PowerShell, run from the repository root. None of them needs an AWS account.

## SOP-1: Add a new module

1. **Start from a fresh branch.**

   ```
   git switch main; git pull; git switch -c feat/module-<name>
   ```

2. **Create `modules/<name>/`** with the same files as the existing modules (copy the layout of
   `modules/s3-bucket`): `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf` and `README.md`.
   Do not commit `.terraform/` or `.terraform.lock.hcl`; `.gitignore` already excludes them.

3. **Make the safe choice the default.**
   - Options that weaken security (public access, no encryption, open ports) are either absent or
     rejected by a `validation` block in `variables.tf`.
   - Every resource that can carry tags must end up with a non-empty `Owner` tag. Build the tags the
     way the existing modules do (see `modules/s3-bucket/main.tf`). The Conftest rule checks the
     result on the plan (ADR-0005).
   - Do not hard-code account IDs, regions, secrets or access keys.

4. **Document the module** in its `README.md`: what it creates, its inputs and outputs, and one
   usage example.

5. **Write the module's tests** in `modules/<name>/tests/<name>.tftest.hcl` (copy the layout of
   `modules/s3-bucket/tests`). They use a mocked AWS provider, so they need no account (ADR-0008).
   Cover three things: the safe defaults, each option reaching the resource it should, and every
   `validation` block refusing a bad value (`expect_failures`). Assert only values the module sets
   itself. A value AWS computes (an ARN, an ID, a default key) is unknown at plan time, and the test
   stops with `Unknown condition value`.

6. **Use the module in `examples/dummy-env`.** This step is required, not optional. The Owner tag
   rule only checks resources that appear in a plan (ADR-0005, Consequences), so a module that no
   environment uses is never checked.

7. **Run the checks locally.** Docker Desktop must be running for the last one.

   ```
   $env:TF_PLUGIN_CACHE_DIR = "$HOME\.terraform.d\plugin-cache"
   .\scripts\validate.ps1 -Check
   .\scripts\test-modules.ps1
   .\scripts\policy-check.ps1
   .\scripts\plan-check.ps1
   ```

   Expected endings: `All modules are valid.`, `All module tests passed.`,
   `All policy checks behave as expected.` and `All plan checks behave as expected.` The `validate`
   output must contain a `== validate: <name> ==` line for the new module, and the test output a
   `== test: <name> ==` line. If either is missing, the script is not covering the module yet and
   the script must be fixed in the same pull request. If `-Check` reports unformatted files
   (this includes the `.tftest.hcl` files), run `.\scripts\validate.ps1` once and commit the result.

8. **Commit and open a pull request.** Use Conventional Commits, for example
   `feat(modules): add <name> module`. Add a line to `CHANGELOG.md`. In the pull request, say what
   was run and what was not (nothing is applied, so "not applied to AWS" is the honest default).

9. **Merge only when the three required checks are green.**

## SOP-2: Add a rule to the Checkov baseline

The baseline (`policies/checkov/baseline.yaml`) is an allowlist: only the check IDs listed there
decide pass or fail. Everything else Checkov knows is a backlog that is visible in the Security tab
but not enforced (ADR-0004).

1. **Decide whether the rule belongs in the baseline.** A new enforced rule changes what every
   module must satisfy, so write or update an ADR in `docs/adr/` first, with the reason and the
   alternatives.

2. **Add the check ID** to `policies/checkov/baseline.yaml`, under a fitting group, with a short
   comment saying what it enforces.

3. **Run `.\scripts\policy-check.ps1`.** `dummy-env` must still pass. If it fails, fix the module or
   the example. Do not take the new check out of the baseline to make it pass.

4. **Add a violation example** in `examples/violations/<name>/`:
   - `main.tf`: the smallest configuration that breaks the rule (copy the style of
     `examples/violations/s3-public`).
   - `expected-checks.txt`: the check IDs that must fail, one per line.

5. **Run `.\scripts\policy-check.ps1` again.** The new example must print
   `PASS <name>: rejected by <check IDs>`. A rule without a violation example is not finished,
   because nothing proves it can fail.

6. **Commit and open a pull request** as in SOP-1, steps 8 and 9.

## SOP-3: Update CI dependencies (Dependabot pull requests)

Actions in `.github/workflows/ci.yml` are pinned to a full commit SHA, with the version in a
comment (ADR-0006). Dependabot opens the update pull requests.

1. Open the pull request and check that all three required checks are green.
2. Check the age of the release. This repository only takes versions that are at least two weeks
   old, because a new release can be withdrawn or turn out to be malicious.
3. Merge when both conditions hold. Otherwise leave the pull request open.

## Rules that apply to every change

- No `*.tfstate`, `*.tfvars`, `.env` or access keys in Git, ever.
- Never merge with a red required check, and never remove a required check to get a merge through.
- Numbers and claims in documents must come from something that was actually run.
- Every policy decision gets an ADR, written when the decision is made.
- A change to a module default or input changes that module's test in the same pull request.
