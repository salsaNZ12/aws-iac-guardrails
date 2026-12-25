# Standard operating procedures

How to make the changes this repository expects, step by step. Every change goes through a pull
request, and the three required checks (Terraform validate, which also runs the module tests,
Checkov policy check, and Conftest plan check) must be green before merge. The `Secret scan` and
`TFLint` jobs run on every pull request too; they block a merge once they are added to the required
checks of the `protect-main` ruleset. If a check is red, see the
[policy-check playbook](playbook-policy-check.md).

All commands are PowerShell, run from the repository root. None of them needs an AWS account.

## SOP-1: Add a new module

1. **Start from a fresh branch.**

   ```
   git switch main; git pull; git switch -c feat/module-<name>
   ```

2. **Create `modules/<name>/`** with the same files as the existing modules (copy the layout of
   `modules/s3-bucket`): `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf` and `README.md`.
   Do not commit `.terraform/` or a `.terraform.lock.hcl` inside a module; `.gitignore` already
   excludes them. Only the environments in `examples/` have a lock file (ADR-0013).

3. **Make the safe choice the default.**
   - Options that weaken security (public access, no encryption, open ports) are either absent or
     rejected by a `validation` block in `variables.tf`.
   - Every resource that can carry tags must end up with a non-empty `Owner` tag. Build the tags the
     way the existing modules do (see `modules/s3-bucket/main.tf`). The Conftest rule checks the
     result on the plan (ADR-0005).
   - Do not hard-code account IDs, regions, secrets or access keys.

4. **Document the module** in its `README.md`: what it creates, its safe defaults, and one usage
   example. Do not write the Requirements, Inputs, Outputs and Resources tables by hand. End the
   README with the two marker lines from another module (`<!-- BEGIN_TF_DOCS -->` and
   `<!-- END_TF_DOCS -->`) and run `.\scripts\docs.ps1`, which fills them from the code (ADR-0009).
   Write good `description` texts in `variables.tf` and `outputs.tf`, because they become the tables.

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
   .\scripts\docs.ps1 -Check
   .\scripts\lint.ps1
   .\scripts\secrets-check.ps1
   .\scripts\policy-check.ps1
   .\scripts\plan-check.ps1
   ```

   Expected endings: `All modules are valid.`, `All module tests passed.`,
   `All module READMEs are up to date.`, `No lint problems found.`, `No secrets found.`,
   `All policy checks behave as expected.` and `All plan checks behave as expected.` If `docs.ps1 -Check` says a README is out of date, run
   `.\scripts\docs.ps1` once and commit the result. The `validate`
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

   Add a line for the new check to `docs/cis-mapping.md`, with the CIS recommendation it relates to
   (ADR-0017), or "none" if there is no such recommendation.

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

Hook revisions in `.pre-commit-config.yaml` are pinned to a full commit SHA the same way; Dependabot
opens those pull requests too. Actions in `.github/workflows/ci.yml` are pinned to a full commit SHA, with the version in a
comment (ADR-0006). Dependabot opens the update pull requests.

1. Open the pull request and check that all three required checks are green.
2. Check the age of the release. This repository only takes versions that are at least two weeks
   old, because a new release can be withdrawn or turn out to be malicious.
3. Merge when both conditions hold. Otherwise leave the pull request open.

## SOP-4: Update the terraform-docs image

The image in `scripts/docs.ps1` is pinned by digest (ADR-0009). Dependabot does not read it, so this
is done by hand, when a new release is wanted.

1. Pick a release that is at least two weeks old, as in SOP-3.
2. Check that the tag exists and read its digest on your laptop (Docker Desktop must be running):

   ```
   docker pull quay.io/terraform-docs/terraform-docs:<version>
   ```

   The line `Digest: sha256:...` is the digest to use. The `-amd64` and `-arm64` tags are for one
   architecture only. Use the plain version tag.
3. Put the new digest in `$image` in `scripts/docs.ps1`, and the version in the comment above it.
4. Run `.\scripts\docs.ps1` and read the diff. A new version can change the layout of the tables,
   and that change belongs in the same pull request.
5. Open the pull request as in SOP-1, steps 8 and 9.

## SOP-5: Update the gitleaks image

The image in `scripts/secrets-check.ps1` is pinned by digest (ADR-0011). Dependabot does not read
it, so this is done by hand, when a new release is wanted.

1. Pick a release that is at least two weeks old, as in SOP-3. To list the tags, run
   `git ls-remote --tags --refs https://github.com/gitleaks/gitleaks "v8.*"`. Git sorts them as
   text, not by version, and the list contains test tags such as `v8.15.1-test`, so find the
   highest version number yourself.
2. Read the digest and check the version on your laptop (Docker Desktop must be running):

   ```
   docker pull ghcr.io/gitleaks/gitleaks:<version>
   docker inspect --format "{{index .RepoDigests 0}}" ghcr.io/gitleaks/gitleaks:<version>
   docker run --rm ghcr.io/gitleaks/gitleaks:<version> version
   ```

   The `sha256:...` part of the second line is the digest. The third line must print the version
   you asked for.
3. Put the new digest in `$image` in `scripts/secrets-check.ps1`, and the version in the comment
   above it.
4. Run `.\scripts\secrets-check.ps1`. Both self-test lines must say `PASS`, and the scan must find
   nothing. A new version can change what the default rules match, so a new finding in an old
   file is possible: deal with it as in "If the secret scan reports something" in
   [CONTRIBUTING.md](../CONTRIBUTING.md), do not hide it.
5. Open the pull request as in SOP-1, steps 8 and 9.

## SOP-6: Update TFLint and its AWS plugin

TFLint has two parts, pinned in two places (ADR-0012). Dependabot reads neither, so this is done by
hand, when a new release is wanted. Both need a release that is at least two weeks old (SOP-3).

**The TFLint image** (`$image` in `scripts/lint.ps1`):

1. List the tags and find the highest version number yourself (Git sorts them as text):

   ```
   git ls-remote --tags --refs https://github.com/terraform-linters/tflint | ForEach-Object { ($_ -split "`t")[1] -replace 'refs/tags/','' } | Where-Object { $_ -match '^v\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.TrimStart('v') } | Select-Object -Last 5
   ```
2. Read the digest and check the version on your laptop (Docker Desktop must be running):

   ```
   docker pull ghcr.io/terraform-linters/tflint:<version>
   docker inspect --format "{{index .RepoDigests 0}}" ghcr.io/terraform-linters/tflint:<version>
   docker run --rm ghcr.io/terraform-linters/tflint:<version> --version
   ```

   The `sha256:...` part of the second line is the digest. The third line must print the version
   you asked for.
3. Put the new digest in `$image` in `scripts/lint.ps1`, and the version in the comment above it.

**The AWS plugin** (`version` in `.tflint.hcl`): list the tags of
`https://github.com/terraform-linters/tflint-ruleset-aws` the same way, and put the new version
(without the `v`) in the `aws` plugin block.

Then run `.\scripts\lint.ps1`. It must end with `No lint problems found.` A new version can add
rules, so a new finding in old code is possible: fix the code, or turn the rule off in
`.tflint.hcl` with a comment that says why. Open the pull request as in SOP-1, steps 8 and 9.

## SOP-7: Update the provider lock files

The environments in `examples/` keep their provider versions in `.terraform.lock.hcl` (ADR-0013).
Modules have no lock file. A provider moves only in a pull request, in one of two ways.

**A Dependabot pull request** (the `terraform` entry in `.github/dependabot.yml`): handle it as
SOP-3. It opens only for releases that are at least 14 days old.

**By hand**, for example after a new constraint in `versions.tf`, or to create the file for a new
environment (a new folder in `examples/violations` needs one only if it has an
`expected-messages.txt`, because only then does `plan-check.ps1` plan it):

1. Start from a fresh branch: `git switch main; git pull; git switch -c chore/provider-lock`
2. Run `.\scripts\lock-providers.ps1 -Upgrade` to move to the newest version the constraint allows,
   or without `-Upgrade` to only create missing files. It needs internet access. After a changed
   constraint always use `-Upgrade`, because Terraform refuses to keep a locked version that the
   new constraint does not allow.
3. Run `git --no-pager diff --stat`. Only `.terraform.lock.hcl` files may be listed. Read the
   `version` line of the diff, and check that the version is at least two weeks old (SOP-3).
4. Run the checks the new provider can affect: `.\scripts\lock-providers.ps1 -Check`,
   `.\scripts\validate.ps1 -Check`, `.\scripts\test-modules.ps1`, `.\scripts\policy-check.ps1`
   and `.\scripts\plan-check.ps1`.
5. Add a line to `CHANGELOG.md`, and open the pull request as in SOP-1, steps 8 and 9.

If `lock-providers.ps1 -Check` fails in CI, the cause is one of two things: an environment has no
lock file (a new folder in `examples/`), or a constraint in `versions.tf` changed without the lock
file. Run the script as in step 2 and commit the result.

## SOP-8: Make a release

Versions follow ADR-0014: one SemVer tag for the whole repository, made on `main` after a pull
request. Replace `X.Y.Z` with the new version.

1. Start from a fresh branch: `git switch main; git pull; git switch -c release/vX.Y.Z`
2. In `CHANGELOG.md`:
   - rename `## [Unreleased]` to `## [X.Y.Z] - <today, YYYY-MM-DD>`, and add a new empty
     `## [Unreleased]` above it;
   - update the two links at the bottom (`[Unreleased]` compares `vX.Y.Z...HEAD`, and the new
     version links to its release);
   - check that every change that can break a user starts with **Breaking:**. If one does and the
     version is not a new major (from `1.0.0`), the version number is wrong.
3. Open the pull request as in SOP-1, steps 8 and 9, with the title `chore(release): vX.Y.Z`.
4. After the merge: `git switch main; git pull`. Check that `git log -1 --oneline` is the merge of the
   release pull request (its title is "Merge pull request #N from ...release/vX.Y.Z"), then make the
   tag and push it:

   ```
   git tag -a vX.Y.Z -m "vX.Y.Z"
   git push origin vX.Y.Z
   ```
5. On GitHub: Releases, Draft a new release, choose the tag, and paste the section of that version
   from `CHANGELOG.md` as the text. Publish.
6. Try the tag from outside the repository. In an empty folder, make a `main.tf` that calls one
   module with `source = "git::https://github.com/salsaNZ12/aws-iac-guardrails.git//modules/s3-bucket?ref=vX.Y.Z"`
   and run `terraform init -backend=false`. It must download the module. Do not run `apply`.
7. Never move or delete a tag. If a release is wrong, fix it in a new patch version.

## SOP-9: The scorecard page

The page is built by `scripts/scorecard.py` and published by `.github/workflows/scorecard.yml`
(ADR-0015). It needs no upkeep: it reads the files of the repository.

The page is at https://salsanz12.github.io/aws-iac-guardrails/.

**Switch Pages on, once.** On GitHub: Settings, Pages, Source: **GitHub Actions**. Until this is
done, the `Deploy scorecard` job fails and the page does not exist. Nothing else in CI is affected.

**Build it on the laptop** to see a change before the pull request (Checkov is in the virtual
environment; Docker and Terraform are not needed):

```
.\.venv\Scripts\python scripts\scorecard.py --out site
```

Open `site\index.html` in a browser. The `site` folder is ignored by Git.

**If the `Build scorecard` job fails on a pull request**, the generator could not read something:
run the command above and read the error. A new check in `policies/checkov/baseline.yaml` needs a
comment of the form `# description` after its id, because the page takes the description from it.

**If the page is out of date**, run the workflow by hand: Actions, Scorecard, Run workflow, on
`main`. It also runs every Monday.

**Updating the two Pages actions** is a Dependabot pull request: handle it as SOP-3.

## SOP-10: Update the OpenTofu version

The `OpenTofu compatibility` job (ADR-0016) installs the version in `TOFU_VERSION` at the top of
`.github/workflows/ci.yml`. Dependabot updates the action that installs it, but not this version, so it
is changed by hand, when a new release is wanted.

1. Pick a release that is at least two weeks old (SOP-3). List the tags and find the highest version
   yourself, because Git sorts them as text:

   ```
   git ls-remote --tags --refs https://github.com/opentofu/opentofu | ForEach-Object { ($_ -split "`t")[1] -replace 'refs/tags/','' } | Where-Object { $_ -match '^v\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.TrimStart('v') } | Select-Object -Last 5
   ```
2. Put the version, without the `v`, in `TOFU_VERSION`, and say in the pull request why.
3. The job must be green. A new release can change a message or a format that a script reads. If it
   fails, the log says which: fix the script, or stay on the old version and write down why.
4. Open the pull request as in SOP-1, steps 8 and 9, and add a line to `CHANGELOG.md`.

## SOP-11: Switch on the Infracost cost comment

The workflow `.github/workflows/infracost.yml` (ADR-0019) is skipped until both of these exist. It needs
no AWS access.

1. Sign up for a free Infracost account (no credit card) and create a token for the CLI, as the
   page https://www.infracost.io/docs/integrations/github_actions/ describes. Keep the token secret.
2. In the repository: Settings, Secrets and variables, Actions, tab Secrets, New repository secret.
   Name `INFRACOST_API_KEY`, value the token.
3. Same page, tab Variables, New repository variable. Name `INFRACOST_ENABLED`, value `true`.
4. Open a pull request that changes a file in `modules/` or `examples/`. The `Cost estimate` job runs
   and posts a comment. If it fails, read the log; do not make it a required check.
5. To switch it off, set `INFRACOST_ENABLED` to anything else, or delete the variable. To rotate the
   token, create a new one at Infracost, replace the secret and revoke the old one.

Updating the action is a Dependabot pull request: handle it as SOP-3.

## SOP-12: Try the AWS sign-in without a key (OIDC)

The workflow `.github/workflows/aws-oidc-check.yml` (ADR-0020) proves that GitHub can sign in to AWS
with no stored key. Everything here is free: an IAM identity provider, an IAM role and `sts` calls have
no charge. Nothing is created that is billed, and nothing is applied.

1. **See the token's claims.** On GitHub: Actions, AWS OIDC check, Run workflow, branch `main`. Open the
   run. The step `Show the claims of the OIDC token` prints `sub`, `aud`, `repository_id` and more. Copy the
   value of `sub`: it is either `repo:salsaNZ12/aws-iac-guardrails:ref:refs/heads/main` or, for the newer
   format, one that has IDs after an `@` (this repository prints the newer format). Use exactly what is
   printed.
2. **Add the identity provider in AWS** (once per account). Console: IAM, Identity providers, Add provider,
   type OpenID Connect, provider URL `https://token.actions.githubusercontent.com`, audience
   `sts.amazonaws.com`. Do not use a user's access key for any of this.
3. **Create the role.** IAM, Roles, Create role, type Web identity, provider
   `token.actions.githubusercontent.com`, audience `sts.amazonaws.com`. Add **no permission policy**. Name it
   `github-oidc-check`. Then edit the trust policy so the `Condition` is exactly this, with the `sub` you
   copied in step 1:

   ```
   "Condition": {
     "StringEquals": {
       "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
       "token.actions.githubusercontent.com:sub": "<the sub from step 1>"
     }
   }
   ```
4. **Give GitHub the role.** Settings, Secrets and variables, Actions, Secrets, New repository secret. Name
   `AWS_OIDC_ROLE_ARN`, value the role's ARN (IAM, Roles, `github-oidc-check`, copy the ARN).
5. **Run the workflow again.** The step `Assume the AWS role` runs and prints
   `Authenticated as assumedRoleId <id>:github-oidc-check`. The last step may print only `***`, because
   GitHub can mask the whole line; the role name in the step before is the proof.
6. **Remove it when it is no longer wanted.** Delete the secret on GitHub, then delete the role and the
   identity provider in IAM. A role with no permissions is harmless, but there is no reason to keep one.

If step 5 fails with "Not authorized to perform sts:AssumeRoleWithWebIdentity", the `sub` in the trust
policy does not match the one printed in step 1. Compare them character by character.

Updating the action is a Dependabot pull request: handle it as SOP-3.

## SOP-13: Apply a module without an hourly charge, then destroy it

This is how the trial of ADR-0021 was done. It is by hand, from AWS CloudShell, and never from CI. Use it
only for modules whose resources have no hourly or monthly charge (a VPC without a NAT gateway,
subnets, route tables, a security group, an empty S3 bucket). Never use it for `rds-postgres`,
`ecs-service` or a NAT gateway without reading the cost first (ADR-0019) and writing a new decision.

1. **Before anything is created.** Check that a budget alert exists (Billing, Budgets), that the account
   rules allow the trial (an AWS Organization can deny services or regions), and that no access key is
   needed. Pick the region the account allows.
2. **Open CloudShell in that region** (console, top right). Do not create a VPC environment for it.
3. **Install Terraform with a checksum check.** Use the version the repository was written with:

   ```
   mkdir -p ~/bin && cd /tmp
   curl -sSLO https://releases.hashicorp.com/terraform/X.Y.Z/terraform_X.Y.Z_linux_amd64.zip
   curl -sSLO https://releases.hashicorp.com/terraform/X.Y.Z/terraform_X.Y.Z_SHA256SUMS
   grep linux_amd64.zip terraform_X.Y.Z_SHA256SUMS | sha256sum -c -
   unzip -o terraform_X.Y.Z_linux_amd64.zip -d ~/bin
   export PATH=$HOME/bin:$PATH
   ```

   The line with `sha256sum` must print `OK`. Check first that `uname -m` prints `x86_64`.
4. **Write a small configuration** in `~/trial` that calls the modules from a release tag, never from a
   branch. Keep the provider files in `/tmp` (`export TF_DATA_DIR=/tmp/tfdata`) so the small home folder
   keeps only the configuration and the state. Example (change the region, the zones and the owner):

   ```
   variable "suffix" { type = string }
   provider "aws" { region = "REGION" }

   module "network" {
     source             = "git::https://github.com/salsaNZ12/aws-iac-guardrails.git//modules/network?ref=vX.Y.Z"
     name               = "trial"
     owner              = "trial-owner"
     availability_zones = ["REGIONa", "REGIONb"]
   }

   module "bucket" {
     source        = "git::https://github.com/salsaNZ12/aws-iac-guardrails.git//modules/s3-bucket?ref=vX.Y.Z"
     bucket_name   = "aws-iac-guardrails-trial-${var.suffix}"
     owner         = "trial-owner"
     force_destroy = true
   }
   ```

   Add the `terraform` block with the provider version of the examples, and `module.network.vpc_id` for
   a security group. Then run `terraform init` and `terraform validate`.
5. **Plan and read it.** Run `terraform plan -out=trial.tfplan -var "suffix=$RANDOM"`. Check the number of
   resources, that there is no NAT gateway, Elastic IP, instance, database or load balancer, that every
   resource has the `Owner` tag, and that nothing opens a port to `0.0.0.0/0`. Stop if anything differs.
6. **Apply the saved plan:** `terraform apply "trial.tfplan"`. If AWS or an organization rule refuses a
   step, stop and write down the error. Do not look for a way around the rule.
7. **Verify from AWS, with read-only calls** (the `aws s3api get-*` and `aws ec2 describe-*` commands).
   Compare each property the module promises (public access block, encryption, versioning, tags,
   subnets, security group rules) with what AWS reports.
8. **Destroy in the same session:** `terraform destroy -var "suffix=<the same value>"`. Read the line
   `Plan: 0 to add, 0 to change, N to destroy` and check that N equals the number that was added. Only then
   type `yes`.
9. **Prove it is empty, from AWS and not from Terraform.** `aws s3api head-bucket` must answer 404, the
   bucket list must not show the bucket, and the `describe` calls for the VPC, subnets, security groups,
   internet gateways and route tables, filtered by the trial's `Owner` tag, must all return 0.
10. **Clean up and record.** Delete `~/trial` and `~/bin` in CloudShell. Write what was and was not shown
    in an ADR. Do not write an account number or a resource ID into the repository.
11. **A day or two later,** look at Cost Explorer. Billing data lags, so the cost of the trial is not
    known on the day.

## Rules that apply to every change

- No `*.tfstate`, `*.tfvars`, `.env` or access keys in Git, ever. A key that was pushed is revoked
  first, because deleting it from the file does not remove it from Git history.
- Never merge with a red required check, and never remove a required check to get a merge through.
- Numbers and claims in documents must come from something that was actually run.
- Every policy decision gets an ADR, written when the decision is made.
- A change to a module default or input changes that module's test in the same pull request.
- A change to a variable or an output is followed by `.\scripts\docs.ps1` in the same pull request.
