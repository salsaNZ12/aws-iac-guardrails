# ADR-0007: Policy exceptions are time-boxed and enforced by CI

Status: accepted

## Context

A policy check that can never be waived either blocks real work or gets switched off. A check that
can be waived quietly, with no owner and no end date, slowly stops meaning anything. Until now the
playbook said there was no exception mechanism. This ADR adds one that keeps every waiver visible,
owned and temporary.

## Decision

1. **One file for both tools.** `policies/exceptions.json` holds every exception, for Checkov and
   for Conftest. The scripts `policy-check.ps1` and `plan-check.ps1` read it through
   `scripts/exceptions.ps1`.
2. **An exception covers one rule on one resource.** The resource is written exactly as the tool
   reports it (for example `module.artifacts.aws_s3_bucket.this`). Wildcards are refused, so an
   exception can never cover a whole check or a whole module.
3. **Every entry names who and why.** Required fields: `id` (`EXC-0001` style), `tool`, `rule`,
   `resource`, `owner`, `reason` (at least 20 characters), `risk` (`low`, `medium` or `high`),
   `created`, `expires`, `approved_by` and `reference` (an issue or ADR that tracks the fix).
4. **An exception is time-boxed.** At most 90 days from `created`. It is valid through the day
   named in `expires` and expired the day after. CI fails on an expired exception, and warns 14
   days before expiry. A renewal is a new entry with a new id, a new `created` date, a fresh reason
   and a new approval, so Git history shows each decision.
5. **It applies only to what must pass.** The results of `examples/dummy-env` are checked against
   the exceptions. The results of `examples/violations` are not: those examples must stay rejected.
6. **Use is visible.** Every use is printed in the CI log as an `EXCEPT` line with the id, the
   rule, the resource, the risk, the owner and the expiry date.
7. **Stale entries fail.** An exception that was not needed in a run, because the problem is
   fixed, fails CI until it is removed. Exceptions do not pile up.
8. **No other way to skip.** Inline `#checkov:skip` comments in `modules/` and `examples/` fail
   `policy-check.ps1`. They would bypass the owner, the reason and the end date.
9. **The mechanism is tested.** `scripts/exceptions-selftest.ps1` runs inside `policy-check.ps1`
   (so in CI) and checks the rules above with made-up data, so a broken rule cannot silently let
   everything through.
10. **When in doubt, the failure stands.** If the Conftest JSON output cannot be read, the original
    failure is kept and no exception is applied.

## Alternatives considered

- **Inline `#checkov:skip=...` comments.** Scattered over the code, no owner, no end date, and it
  does nothing for Conftest. Refused by decision 8.
- **Checkov's baseline file feature.** It records current failures so they are ignored later. It
  has no owner, no reason and no expiry.
- **Exceptions inside the Rego rule, as a data file.** Works for Conftest only and puts date logic
  in Rego. One mechanism in the scripts covers both tools.
- **A longer limit (180 days).** Common for accepted risks, but this repository is a library of
  modules, and a gap here should be fixed quickly. The limit can be raised in
  `scripts/exceptions.ps1` through a new ADR.

## Consequences

- **Time makes CI red.** An exception that expires turns CI red on a branch nobody changed. That
  is the purpose, and the playbook says what to do.
- **Approval is a name in a file.** `approved_by` is checked only for being present. This
  repository has one maintainer, so the owner and the approver can be the same person. With more
  maintainers, require a review of `policies/exceptions.json` through CODEOWNERS and the ruleset.
- **Renewing by editing a date is not detected.** CI checks the 90-day limit on one entry, not
  across entries. Review has to catch a renewal that reuses an id.
- **Scope is small on purpose.** Only the `dummy-env` results of the two tools are covered. Another
  tool, or another environment, needs this ADR extended.
- **The date is the UTC date of the machine that runs the check.**
- **The file is JSON, so it has no comments.** The rules live here and in the playbook.

## Tried on a real plan

On 2026-12-16, on the maintainer's laptop (Windows PowerShell 5.1, Terraform, Docker Desktop), in a
branch that was never committed. A resource without an Owner tag was added to `examples/dummy-env`
(`aws_ecr_repository.trial`; the Checkov baseline has no check for it, so only Conftest sees it),
and `plan-check.ps1` was run four times with a different exceptions file:

| Case | Exceptions file | Result |
|---|---|---|
| A | empty | `dummy-env` rejected: `aws_ecr_repository.trial: the Owner tag is missing or empty` |
| B | one valid entry for that resource | an `EXCEPT EXC-0001` line is printed, `dummy-env` passes, the script ends with success |
| C | the same entry, expired the day before | `EXC-0001: expired on ...` and the original failure stands: 2 problems |
| D | the resource removed, the entry left | `EXC-0001 is stale ... Remove the exception`: 1 problem |

What this does not show: the Checkov side was not tried on a real failure, because `dummy-env`
passes every baseline check and breaking a module on purpose to get one is not worth it. It is
covered by `exceptions-selftest.ps1` only. The same cases were not run in CI either.
