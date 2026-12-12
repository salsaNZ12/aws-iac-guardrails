# ADR-0001: Tool choices

Status: accepted

## Context

The project needs a way to describe AWS infrastructure as reusable modules, and a way to reject
unsafe configurations before they are applied. It should use open-source tools, run on a laptop
without an AWS account for the policy part, and stay small enough for one person to explain.

## Decision

- **Terraform (HCL)** for the modules.
- **Checkov** to scan the `.tf` files directly.
- **Conftest with Open Policy Agent (Rego)** to check the JSON form of a Terraform plan, and to
  hold custom rules such as "every resource has an `Owner` tag".
- Conftest runs from its official Docker image on Windows, and Checkov runs from a Python virtual
  environment with a pinned version.

## Alternatives considered

- **OpenTofu** instead of Terraform. It is an open-source fork of Terraform hosted by the Linux
  Foundation. Terraform was already used in a previous project by the same author, so it is the
  starting point. Compatibility with OpenTofu is a later check, not a promise made here.
- **Pulumi or the AWS CDK** (general-purpose languages) instead of HCL. They are good tools, but
  this project is meant to show declarative modules and a review-friendly plan, so HCL fits better.
- **CloudFormation**. AWS-only and less common for reusable cross-team modules.
- **Sentinel** instead of OPA. It integrates well with HCP Terraform and Terraform Enterprise, but
  it belongs to that product line, and OPA runs anywhere without a paid platform.
- **Writing every rule as a custom Checkov policy.** Possible, and Checkov already ships built-in
  AWS rules. Using Conftest for custom rules keeps the two tools doing different jobs, which also
  makes the later tool comparison meaningful.

## Consequences

- Two policy tools mean two places to look. The comparison of what each one catches is a planned
  deliverable, so the overlap is intentional.
- Running Conftest needs Docker locally. A native install can replace it later.
- Pinning Checkov in `requirements-dev.txt` makes results repeatable, but the pin must be updated
  on purpose (Dependabot is planned).
- This ADR does not claim these are the best tools in general, only that they fit this project's
  size and goals.
