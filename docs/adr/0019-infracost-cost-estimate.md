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

## Not covered

- How Infracost chooses which folders are projects in this repository (the modules, `dummy-env`, the
  violation examples), and whether it needs variables for the modules. Not known before the first run.
  The pull request that adds this workflow is its first test, and this ADR is updated with the result.
- Whether the comment appears and is correct. Not seen yet.
- Pinning the image by digest. The digest was not looked up, because the registry cannot be reached
  from where this was written.
