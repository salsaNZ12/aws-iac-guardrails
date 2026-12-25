# Contributing

This repository has one maintainer. These rules describe how changes are made, so that a change
can be reviewed and repeated by someone else. The procedures are in [docs/sop.md](docs/sop.md) and
the policy-check procedure is in [docs/playbook-policy-check.md](docs/playbook-policy-check.md).

## Before you start

- Open an issue or a draft pull request for anything bigger than a small fix, so the direction can
  be agreed first.
- Never commit `*.tfstate`, `*.tfvars`, `.env`, or any access key. See "Cost and safety" in the
  README.

## Set up

Follow "Set up on Windows (PowerShell)" in the [README](README.md). No AWS account is needed for
any check in this repository. Run `pre-commit install` once (it is in that section); the hooks
then run on every commit and push.

## Make a change

1. Branch from an up-to-date `main`. `main` is protected, so every change goes through a pull
   request.
2. Keep one pull request to one topic.
3. Run the checks that CI runs, from the repository root:

   ```
   .\scripts\validate.ps1 -Check
   .\scripts\test-modules.ps1
   .\scripts\docs.ps1 -Check
   .\scripts\lint.ps1
   .\scripts\secrets-check.ps1
   .\scripts\policy-check.ps1
   .\scripts\plan-check.ps1
   ```

   `.\.venv\Scripts\pre-commit run --all-files` runs the hooks by hand.

   `plan-check.ps1`, `docs.ps1`, `lint.ps1` and `secrets-check.ps1` need Docker Desktop
   (`lint.ps1` also needs internet access). If you changed a variable or an output, run
   `.\scripts\docs.ps1` (without `-Check`) first: it rewrites the tables in the module README.
4. If you change a module default or input, change its test in `modules/<name>/tests/` too.
5. Add an entry to `CHANGELOG.md` under `[Unreleased]`.
6. If you made a decision with alternatives, write an ADR in `docs/adr/` (copy the shape of an
   existing one). Write it when you decide, not afterwards.
7. Open the pull request. The template asks what changed, how it was tested, and what was not
   tested. Please fill in the last part honestly.

## Commit messages

Conventional Commits, in English, for example:

```
feat(policies): add time-boxed policy exceptions enforced by CI
fix(ci): pin the Checkov version
docs: correct the Checkov module-call finding
```

## Policy exceptions

If a policy check blocks work and the cause cannot be fixed now, do not disable the check and do
not add an inline `#checkov:skip` comment (CI rejects it). Add an entry to
`policies/exceptions.json` as described in
[ADR-0007](docs/adr/0007-policy-exceptions.md) and the playbook. An exception has an owner, a
reason, an approver, and an end date within 90 days.

## If the secret scan reports something

`secrets-check.ps1` (and the `secrets-check` hook) stops when gitleaks finds something that looks
like a secret. The output shows the file, the line and the rule, and never the value. Remove it
from the file. If it is a real key, or it was ever pushed, revoke it first: deleting the line does
not remove it from Git history. There is no allowlist. A false positive is handled by writing an
ADR that says what is allowed and why (ADR-0011), not by switching the scan off. To skip the hook
once, for example when Docker is off, run `$env:SKIP = "secrets-check"` before `git commit`. CI
scans anyway.

## If the lint reports something

`lint.ps1` (and the `tflint` hook, which runs on push) prints each finding as `file:line:column`,
a severity, a message and the rule name in brackets. Fix the code. A rule is only turned off in
`.tflint.hcl`, with a comment that says why. Do not add `# tflint-ignore` comments without the same
reason next to them. If the script says the AWS plugin could not be downloaded, it is a network
problem, not a code problem: run it again. To skip the hook once, run `$env:SKIP = "tflint"`
before `git push`. CI lints anyway.

## If the provider lock check fails

The `Check the provider lock files` step (in the Terraform validate job) fails when an environment
in `examples/` has no `.terraform.lock.hcl`, or when a provider constraint changed and the file did
not. Run `.\scripts\lock-providers.ps1` (add `-Upgrade` after a changed constraint) and commit the
result. Modules have no lock file (ADR-0013). SOP-7 has the steps.

## Releases

Versions follow ADR-0014. A change that can break a user of a module (an input removed or renamed,
a new required input, a changed default, a stricter validation) gets a changelog line that starts
with **Breaking:**. SOP-8 has the steps to make a release.

## The scorecard page

`scripts/scorecard.py` builds a page from the repository's files (ADR-0015). A pull request builds it
and publishes nothing; `main` publishes it. A new Checkov baseline check needs a `# description`
comment after its id in `baseline.yaml`, because the page takes the description from there. SOP-9
has the commands.

## What CI requires

Three checks must be green before a merge: Terraform validate (which also runs the module tests and the generated-docs check),
Checkov policy check, and Conftest plan check. Two more jobs run on every pull request: Secret scan (ADR-0011, gitleaks) and TFLint (ADR-0012).
They block a merge once they are added to the required checks of the `protect-main` ruleset.
A sixth job, OpenTofu compatibility (ADR-0016), runs the plan check with OpenTofu; it reports and is not a required check.
A separate workflow, Infracost (ADR-0019), comments with the monthly cost change when a pull request changes a module or an example. It is off until the repository variable `INFRACOST_ENABLED` is set (SOP-11) and is not a required check.
Nothing in the pull request checks has AWS access, and nothing is applied. One workflow that is started by hand, AWS OIDC check (ADR-0020), can sign in to AWS with a role that has no permissions; it is off until the secret `AWS_OIDC_ROLE_ARN` exists (SOP-12). A person can apply and destroy a module without an hourly charge by hand from AWS CloudShell, with SOP-13 (ADR-0021); CI never does.
