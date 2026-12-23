# ADR-0019: A cost estimate on pull requests, with Infracost

Status: accepted

## Context

The modules create resources that are billed by the hour (RDS, ECS, NAT). A reviewer reads the code
but does not see what a change would cost. Infracost reads Terraform files and prices the resources.
The project applies nothing and has no AWS access (ADR-0006), so the estimate must work without it.

## Decision

1. **A separate workflow, `.github/workflows/infracost.yml`**, runs `infracost/actions/diff` on pull
   requests that change `modules/**` or `examples/**`. It compares the base branch with the pull
   request and posts a comment with the monthly cost change.
2. **It needs no AWS access.** The action reads the Terraform files and asks Infracost's price list for
   the prices. The workflow has `contents: read` and `pull-requests: write`, and nothing else.
3. **It is off until it is switched on.** The job runs only if the repository variable
   `INFRACOST_ENABLED` is `true`. The secret `INFRACOST_API_KEY` holds the Infracost token. SOP-11
   says how. Without them the job is skipped.
4. **Not a required check.** It informs. A price list outage or a change of the service must not stop
   a correct change.
5. **Skipped for Dependabot and fork pull requests**, which do not receive the secret.
6. **The action is pinned to a full commit SHA** (`infracost/actions` v5.0.2, released 2026-11-30,
   more than two weeks before this decision), like the other actions (ADR-0006).

## Alternatives considered

- **The Infracost GitHub App.** Its own documentation calls it simpler. It is installed on GitHub
  and is not in the repository, so it is not reviewed in a pull request and cannot be pinned. Not
  chosen for that reason, and it can be used instead if this workflow becomes a burden.
- **Run the CLI in a job that uses a Terraform plan.** Needs a plan, which in this repository means
  provider downloads and a longer job. The estimate from the files is enough here.
- **No cost estimate.** Cheapest. Leaves the cost of a change invisible until the bill.

## Consequences

- A free Infracost account is needed. The token is a secret that can be revoked at Infracost.
- Cost data and the pull request's title, number, author and branch go to Infracost's service, and
  the action can keep a record of each pull request there. The source code is read on the runner.
  The action's own page describes how to turn the dashboard part off.
- The action runs the Docker image `ghcr.io/infracost/ci`, by default the tag `2`, which moves with
  new patch releases. It is not pinned by digest in this repository, so a new image reaches CI
  without a pull request. This is weaker than the rule for actions.
- Estimates of usage-based items (data transfer, requests, storage growth) are missing or are
  defaults. The comment is an indication and not a bill.

## What the first run showed

The pull request that added the workflow was its own first test, with the variable and the secret set.

- The `Cost estimate` job was green (30 seconds), and Infracost posted a comment on the pull request.
  The token was accepted.
- Infracost found the modules as separate projects. The comment names `modules-ecs-service`,
  `modules-network`, `modules-rds-postgres` and `modules-s3-bucket`.
- The comment said "5 projects have no cost estimate changes". This pull request changes no resource,
  so there was nothing to compare. No table of dollar amounts was shown.
- It said "35 cloud resources were detected": 23 estimated, 19 free, and 6 not supported yet (4 x
  `aws_subnet`, 1 x `aws_ecs_task_definition`, 1 x `aws_vpc`). These are the numbers as printed.
- The comment also listed "FinOps tags" findings for almost every resource, from an example tagging
  policy that wants the tags `Service` and `Environment`. It says the policy is part of a 14 day trial
  of a paid feature of Infracost Cloud. The tags do not match this repository's rule (the `Owner` tag,
  ADR-0005), so these findings are noise here. The comment names the place to change it: the Infracost
  dashboard, Governance, Tagging policies.

## Not covered

- A cost difference was not seen. The first pull request that changes a module or an example will show
  whether the comment then holds a table with amounts and whether they are plausible. This ADR is
  updated when that happens.
- What the comment looks like after the 14 day trial of the tagging policies ends.
- Pinning the image by digest. The digest was not looked up, because the registry cannot be reached
  from where this was written.
