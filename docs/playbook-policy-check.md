# Playbook: a policy check failed

Use this when CI is red on a pull request, or when `policy-check.ps1` or `plan-check.ps1` fails on
your machine. The scripts are the same ones CI runs, so a local failure and a CI failure mean the
same thing.

## First rule

**Do not make a check pass by weakening the check.** Do not delete a rule, remove an ID from the
baseline, or edit an `expected-*.txt` file just to get green. Fix the configuration, or write
down a decision (see "When the rule is wrong").

## Step 1: find which check failed

On the pull request, open the failed check, then the step with the red cross, and read the
**last lines** of the log. Each script prints `PASS` or `FAIL` per item, then a summary.

| Red check in CI | Script behind it | Where to look |
|---|---|---|
| `Terraform validate` | `scripts/validate.ps1 -Check`, `scripts/test-modules.ps1`, `scripts/docs.ps1 -Check` | Playbook A |
| `Checkov policy check` | `scripts/policy-check.ps1` and `pre-commit run --all-files` | Playbook B |
| `Conftest plan check` | `scripts/plan-check.ps1` | Playbook C |

To reproduce on your machine, run the same script from the repository root (Docker Desktop must
be running for C):

```
.\scripts\validate.ps1 -Check
.\scripts\test-modules.ps1
.\scripts\docs.ps1 -Check
.\.venv\Scripts\pre-commit run --all-files
.\scripts\policy-check.ps1
.\scripts\plan-check.ps1
```

## Playbook A: `Terraform validate`

| Symptom | Likely cause | Action |
|---|---|---|
| The log lists unformatted files | A file is not in `terraform fmt` style. CI only reports it, it does not rewrite files. | Run `.\scripts\validate.ps1` (it formats), commit the result. |
| `Error:` from `terraform validate` with a file and line | A real mistake in the configuration | Fix that line. Run `validate.ps1` again. |
| `terraform init` fails, provider download errors | Network problem, or a new provider release | Re-run the check once. If it fails again on code you did not change, see "Known causes outside your code". |

| A test fails in `test-modules.ps1` output (`fail`, with a run name and an assertion message) | A module default or input changed and its test in `modules/<name>/tests/` was not updated, or the change is a real regression | Decide which is right. If the new behaviour is intended, change the test in the same pull request. If not, fix the module. |
| `FAIL  <module> README is out of date` from `docs.ps1 -Check` | A variable, output or resource changed and the generated tables were not rewritten | Run `.\scripts\docs.ps1` and commit the changed README. |

## Playbook B: `Checkov policy check`

The baseline is an allowlist in `policies/checkov/baseline.yaml`. Only the checks listed there
decide pass or fail. (Reason: ADR-0004.)

| Symptom in the log | Meaning | Action |
|---|---|---|
| `FAIL  N failed checks:` under `dummy-env must pass`, with lines `CKV_...  <resource>  <file>` | A resource in `dummy-env` or a module it uses breaks a baseline rule | Read the check ID in the baseline file (each ID has a comment saying what it requires). Fix the resource named on that line. Never remove the ID. |
| `FAIL  <name>: not rejected by CKV_...` under `violations must be rejected` | An example that is **supposed to fail** no longer fails that check. A rule has become weaker, or someone changed the example. | Treat as serious. Find which change made the rule stop firing (a baseline edit, a Checkov version change, an edit to the example). Restore the behaviour. |
| `Checkov wrote no result file for ...` | Checkov crashed or is not installed | Run Checkov by hand on that folder and read the error. Locally, check the `.venv` (README). |
| `FAIL  EXC-... is stale` | An exception was not needed in this run: the problem it covered is gone | Delete that entry from `policies/exceptions.json`. |
| `FAIL  EXC-... expired on ...` or another `EXC-...` error | The exception file is invalid or an exception ran out | See "Policy exceptions" below. |
| `FAIL  inline Checkov skip at ...` | A `#checkov:skip` comment is in `modules/` or `examples/` | Remove it. Use `policies/exceptions.json`, or fix the cause. |
| `FAIL  ... exception tests failed` | The exceptions mechanism itself is broken | You changed `scripts/exceptions*.ps1`. Fix the code or the test. |
| The step "Pre-commit hooks" fails and prints a diff (`trailing-whitespace`, `end-of-file-fixer`) | A file has trailing spaces or no final newline. CI only reports it. | Run `.\.venv\Scripts\pre-commit run --all-files` on your laptop (it fixes the files), then commit. |
| The step "Pre-commit hooks" fails on `detect-private-key` or `check-added-large-files` | A private key block or a file over 500 KB was committed | Remove it from the commit and from history before pushing. If a key was ever pushed, treat it as leaked and replace it. |

The step `Full scan for the Security tab` never fails the build (`--soft-fail`). Its findings are
the hardening backlog, not a failure. If only the upload step fails on a pull request from a fork,
that is expected: forks get a read-only token.

## Playbook C: `Conftest plan check`

This job runs three things in order. Find which one printed `FAIL` or an error.

| Part | Symptom | Action |
|---|---|---|
| Rego unit tests | The script stops after the unit tests, with failing test names | You changed `policies/conftest/*.rego` or its tests. Fix the rule or the test, whichever is wrong. Run `conftest verify` through the script again. |
| `dummy-env plan must pass` | Lines like `<address>: the Owner tag is missing or empty` | A resource in the plan has no non-empty `Owner`. Fix the module (the tag input or the `merge()`), not the rule. |
| `dummy-env plan must pass` | `terraform init` or `plan` error | Read the Terraform error. A common cause is a module input that now needs a value; add it in `dummy-env`. |
| `violations must be rejected` | `FAIL <name>: exit code 0, missing messages: ...` | The example is no longer rejected, or rejected with a different message. Same seriousness as in B: find the change that weakened the rule. |
| `FAIL  EXC-... is stale` or an `EXC-...` error | Same as in Playbook B | See "Policy exceptions" below. |
| A `WARN` line | `tags are not known at plan time` | The tag value depends on something only known after apply, so the rule cannot decide. It is a warning, not a failure. If it shows up for a resource that should be checkable, make its tag value known at plan time. |

## Known causes outside your code

- **Modules are not locked to a provider version.** The environments in `examples/` are (ADR-0013),
  but the modules are validated and tested against the newest AWS provider their `~> 6.0`
  constraint allows, so a new provider release can turn `Terraform validate` red on code nobody
  changed. Re-run once. If it stays red and your diff is unrelated, compare with the last green
  run on `main` and write down what you found. This is the early warning that the choice was made
  for.
- **`Check the provider lock files` fails.** An environment in `examples/` has no
  `.terraform.lock.hcl`, or its constraint changed without the file. See SOP-7.
- **Network timeouts to GitHub** on `git pull` or `git push`. Retry later or change network. This
  never changes what is committed locally.
- **Scripts must end with an explicit `exit 0`.** CI runs them under `pwsh`, which otherwise
  returns the exit code of the last command, and that command is an example that is meant to fail
  (found in the first CI run, see ADR-0006). Do not remove those lines.
- **An exception expired.** CI turns red on a branch nobody changed, with a line like
  `EXC-0001: expired on 2026-12-04`. That is the design (ADR-0007). See "Policy exceptions".

## When the rule is wrong

Sometimes the configuration is fine and the rule is too strict, or has a bug. (Example: the first
Owner tag rule let a bucket with no tags pass with only a warning. The `missing-owner-tag` example
found it. See ADR-0005.)

1. Add or change an example in `examples/violations/` that shows the problem first.
2. Fix the rule so the example behaves as expected.
3. Record the decision in an ADR, with the reason and what was considered.

## Policy exceptions

An exception lets one check pass for one resource for a limited time. It is for a real, known gap
that cannot be fixed in this pull request. It is not a way to get a green build. The rules are in
ADR-0007, and CI enforces them.

### What CI enforces

- All exceptions are in `policies/exceptions.json`, for Checkov and for Conftest.
- One entry covers one rule on one resource, written exactly as the tool reports it. No wildcards.
- At most 90 days. An exception is valid through its `expires` date, and CI fails the day after.
  CI warns 14 days before.
- Every field below is required. A missing or malformed field fails CI.
- Only `examples/dummy-env` results are excused. `examples/violations` must stay rejected.
- Every use is printed in the log as an `EXCEPT` line, with the risk, the owner and the expiry.
- An exception that was not needed in a run is stale and fails CI. Remove it.
- `#checkov:skip` comments in `modules/` and `examples/` fail CI. Use the file instead.

### Ask for one

1. Try to fix the cause first. An exception is the second choice.
2. Add an entry to `policies/exceptions.json` (the values here are made up):

```json
{
  "id": "EXC-0001",
  "tool": "checkov",
  "rule": "CKV_AWS_17",
  "resource": "module.database.aws_db_instance.this",
  "owner": "platform-team",
  "reason": "Throwaway demo database, replaced by a private one in the next module release.",
  "risk": "low",
  "created": "2026-12-14",
  "expires": "2027-02-14",
  "approved_by": "security-reviewer",
  "reference": "https://github.com/salsaNZ12/aws-iac-guardrails/issues/12"
}
```

| Field | Meaning |
|---|---|
| `id` | `EXC-` and four digits, never reused |
| `tool` | `checkov` or `conftest` |
| `rule` | Checkov: the check id, such as `CKV_AWS_17`. Conftest: `owner-tag` |
| `resource` | Checkov: the name in the failed-check line, such as `module.database.aws_db_instance.this`. Conftest: the address before the colon in the failure message |
| `owner` | The team or person who will fix it |
| `reason` | Why it cannot be fixed now. At least 20 characters |
| `risk` | `low`, `medium` or `high` |
| `created`, `expires` | `yyyy-MM-dd`, at most 90 days apart |
| `approved_by` | The person who accepted the risk |
| `reference` | The issue or ADR that tracks the real fix |

3. Run the scripts. The log must show a line such as
   `EXCEPT EXC-0001  CKV_AWS_17  module.database.aws_db_instance.this  (risk low, owner ..., expires ...)`.
4. In the pull request, say what the risk is and when it will be fixed, and ask for a review from
   someone other than the owner when there is one.

### When it expires

CI turns red even on a branch nobody changed. Fix the cause and delete the entry. If the cause
cannot be fixed yet, add a **new** entry (new id, today's `created` date, a fresh reason, a new
approval) and delete the old one. Do not just move the old `expires` date: Git history should show
each decision. CI cannot detect that mistake, so the reviewer has to.

### When it is stale

The problem is gone, so the entry is no longer needed. Delete it. This is also the check that
tells you the fix worked.

### Limits

- `approved_by` is a name in a file. This repository has one maintainer, so owner and approver can
  be the same person. With more maintainers, require a review of `policies/exceptions.json`
  through CODEOWNERS and the ruleset.
- Only `dummy-env` results of Checkov and Conftest are covered.
- If the Conftest JSON output cannot be read, no exception is applied and the failure stands.

## Escalate when

- the failure also happens on `main` with no recent change, and a re-run does not help, or
- you cannot tell whether the rule or the configuration is wrong.

Open an issue with the log lines, the pull request link and what you already tried.
