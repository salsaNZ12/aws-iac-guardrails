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
| `Terraform validate` | `scripts/validate.ps1 -Check` | Playbook A |
| `Checkov policy check` | `scripts/policy-check.ps1` | Playbook B |
| `Conftest plan check` | `scripts/plan-check.ps1` | Playbook C |

To reproduce on your machine, run the same script from the repository root (Docker Desktop must
be running for C):

```
.\scripts\validate.ps1 -Check
.\scripts\policy-check.ps1
.\scripts\plan-check.ps1
```

## Playbook A: `Terraform validate`

| Symptom | Likely cause | Action |
|---|---|---|
| The log lists unformatted files | A file is not in `terraform fmt` style. CI only reports it, it does not rewrite files. | Run `.\scripts\validate.ps1` (it formats), commit the result. |
| `Error:` from `terraform validate` with a file and line | A real mistake in the configuration | Fix that line. Run `validate.ps1` again. |
| `terraform init` fails, provider download errors | Network problem, or a new provider release | Re-run the check once. If it fails again on code you did not change, see "Known causes outside your code". |

## Playbook B: `Checkov policy check`

The baseline is an allowlist in `policies/checkov/baseline.yaml`. Only the checks listed there
decide pass or fail. (Reason: ADR-0004.)

| Symptom in the log | Meaning | Action |
|---|---|---|
| `FAIL  N failed checks:` under `dummy-env must pass`, with lines `CKV_...  <resource>  <file>` | A resource in `dummy-env` or a module it uses breaks a baseline rule | Read the check ID in the baseline file (each ID has a comment saying what it requires). Fix the resource named on that line. Never remove the ID. |
| `FAIL  <name>: not rejected by CKV_...` under `violations must be rejected` | An example that is **supposed to fail** no longer fails that check. A rule has become weaker, or someone changed the example. | Treat as serious. Find which change made the rule stop firing (a baseline edit, a Checkov version change, an edit to the example). Restore the behaviour. |
| `Checkov wrote no result file for ...` | Checkov crashed or is not installed | Run Checkov by hand on that folder and read the error. Locally, check the `.venv` (README). |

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
| A `WARN` line | `tags are not known at plan time` | The tag value depends on something only known after apply, so the rule cannot decide. It is a warning, not a failure. If it shows up for a resource that should be checkable, make its tag value known at plan time. |

## Known causes outside your code

- **Provider versions are not locked.** The lock file is ignored by Git (ADR-0006), so a new AWS
  provider release can turn CI red on code nobody changed. Re-run once. If it stays red and your
  diff is unrelated, compare with the last green run on `main` and write down what you found.
- **Network timeouts to GitHub** on `git pull` or `git push`. Retry later or change network. This
  never changes what is committed locally.
- **Scripts must end with an explicit `exit 0`.** CI runs them under `pwsh`, which otherwise
  returns the exit code of the last command, and that command is an example that is meant to fail
  (found in the first CI run, see ADR-0006). Do not remove those lines.

## When the rule is wrong

Sometimes the configuration is fine and the rule is too strict, or has a bug. (Example: the first
Owner tag rule let a bucket with no tags pass with only a warning. The `missing-owner-tag` example
found it. See ADR-0005.)

1. Add or change an example in `examples/violations/` that shows the problem first.
2. Fix the rule so the example behaves as expected.
3. Record the decision in an ADR, with the reason and what was considered.

## Policy exceptions

**There is no exception mechanism yet.** An exception with an owner, a reason and an expiry date
that CI enforces is planned for after the first version. Until it exists:

- do not silence a check in the code to get green, and
- if a rule truly cannot apply, change the rule through the steps in "When the rule is wrong", in
  a pull request that a reviewer can read.

## Escalate when

- the failure also happens on `main` with no recent change, and a re-run does not help, or
- you cannot tell whether the rule or the configuration is wrong.

Open an issue with the log lines, the pull request link and what you already tried.
