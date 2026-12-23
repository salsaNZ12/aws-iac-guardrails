# ADR-0020: A manual AWS sign-in check with OIDC, and still no apply from CI

Status: accepted

## Context

CI has no AWS access (ADR-0006), which is why it can run on every pull request without risk. A common
next step is to let a pipeline apply changes. That is not wanted here: `terraform apply` creates
resources that are billed by the hour, and nothing in this project needs it.

Still, one question is worth answering: could this repository sign in to AWS without a stored access
key, if it ever had to? GitHub can prove its identity to AWS with OpenID Connect (OIDC), and AWS then
hands out credentials that last minutes.

## Decision

1. **One manual workflow, `.github/workflows/aws-oidc-check.yml`.** It starts only on request and only
   from `main`. It is not part of any pull request check.
2. **The AWS role has no permission policy.** The check asks AWS who it is (`sts:GetCallerIdentity`,
   which needs no permission) and prints the role's name. The role can do nothing else in the account.
3. **The trust policy is narrow.** It names the GitHub identity provider, the audience
   `sts.amazonaws.com`, and the exact `sub` claim of a run from `main` of this repository. The `sub`
   is read from the first step of the workflow, not guessed, because GitHub changed its format for new
   repositories in July 2026 (it then includes owner and repository IDs).
4. **The role's ARN is a secret** (`AWS_OIDC_ROLE_ARN`), so the account number stays out of the logs. The
   workflow also asks the action to mask the account number.
5. **No access key is stored in GitHub, ever.** SOP-12 says how to set it up and how to remove it.
6. **Nothing is applied.** Apply stays something a person does, on purpose, with the cost checked first
   (README, "Cost and safety"). This ADR amends ADR-0006: the checks that run on pull requests still
   have no AWS access, and one manual workflow can assume a role that has no permissions.

## Alternatives considered

- **An access key in a GitHub secret.** Simpler and much worse: the key lasts until someone rotates it
  and works from anywhere. Rejected.
- **Apply from CI, with a protected environment and an approval.** Solves a problem this project does
  not have, and puts billed resources in the pipeline. Rejected.
- **A role with read-only permissions (for example to read an existing environment).** More to show,
  and more to lose. The point here is the sign-in, and a role with no permissions proves it.
- **Do nothing.** Cheapest. Leaves the question open.

## Consequences

- The README and CONTRIBUTING no longer say that "CI has no AWS access" without qualification.
- The AWS side (an identity provider and a role) is made by hand in the console. Both are free. They are
  not in this repository's Terraform, so they are not checked by it.
- The trust policy must be changed if the repository is renamed or moved, because the `sub` changes.
- The action `aws-actions/configure-aws-credentials` is pinned like the other actions, and Dependabot
  updates it.

## What the first runs showed

- Run 1 (before the secret existed): step 1 printed the claims, and the two AWS steps were skipped, as
  designed. The `sub` was in the newer format, with IDs after an `@`
  (`repo:<owner>@<owner id>/<repo>@<repo id>:ref:refs/heads/main`). The older format would not have matched.
- Run 2 (after the role and the secret existed, from `main`): the job succeeded. `Assume the AWS role`
  printed `Assuming role with OIDC` and `Authenticated as assumedRoleId <id>:github-oidc-check`. The id is the
  role id of the role that was created, so that role was the one assumed.
- The last step (`aws sts get-caller-identity`) printed only `***`. GitHub masked the whole line, not just
  the account number, so the log does not show the role's ARN. The role name is visible in the step before.
- `curl`, `jq` and `python3` were all present on the runner, because step 1 uses them and it worked.
- The role had no attached and no inline policy (`list-attached-role-policies` and `list-role-policies`
  both returned empty lists) when it was used.
- The identity provider already existed in the account (created earlier the same day from the console), with
  the audience `sts.amazonaws.com`. It was reused. The role was created with the AWS CLI in CloudShell, with
  the trust policy of SOP-12, not in the console.

## Not covered

- Only `main` was tried. That a run from another branch or from a pull request is refused was not tried.
- Whether the AWS console asks for a thumbprint when the identity provider is created. Not checked: the
  provider in this account was already there.
- Nothing was applied, and the role was never given a permission, so nothing shows what a role with
  permissions could do.
