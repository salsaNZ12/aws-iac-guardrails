# ADR-0004: The policy baseline is a short allowlist

Status: accepted

## Context

Checkov ships hundreds of rules for AWS. Running all of them against a deliberately small set of
modules produces many findings (flow logs, enhanced monitoring, cross-region replication, KMS
everywhere). A check that always fails is ignored, and a long list of exceptions hides the few
rules that matter.

## Decision

1. **The baseline is an allowlist** in `policies/checkov/baseline.yaml`. Only the listed Checkov
   checks decide pass or fail. The first version covers the three themes of the project:
   public S3 buckets, unencrypted or public databases, and open security groups.
2. **The rest is a visible backlog, not hidden.** A full scan still works and shows everything
   else. Those findings are hardening ideas, not failures, until a rule is added to the baseline.
3. **Every rule is tested both ways.** `examples/dummy-env` must pass. Each folder in
   `examples/violations` must be rejected, and `expected-checks.txt` in that folder names the
   checks that must fail. `scripts/policy-check.ps1` runs all of it.
4. **The `Owner` tag rule is not a Checkov rule.** Checkov reads the files and cannot compute tags
   that are built with `merge()` inside a module. The rule is checked on the Terraform plan with
   Conftest instead (stage 4b), where tags are already computed.

## Alternatives considered

- **Run every Checkov rule and skip the unwanted ones.** This looks stricter, but it needs a long
  skip list, and each skip needs a reason and an owner. Starting from a short allowlist is easier
  to explain and to grow.
- **Write all rules as custom policies.** More control, but it repeats rules Checkov already
  maintains, and it hides how the built-in ones behave.
- **Only check the modules, not an environment.** The modules show intent, but the environment shows
  the result of using them, and that is what customers receive.

## Consequences

- A rule that is not in the list is not enforced, so the list must be reviewed on purpose. Checkov
  rule IDs can change between versions, and the version is pinned in `requirements-dev.txt`.
- Passing the baseline does not mean the environment is secure. It means a small set of known
  mistakes is not present.
