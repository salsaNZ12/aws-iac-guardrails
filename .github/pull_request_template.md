## What and why
<!-- What does this change, and why? One short paragraph. -->

## Changed
<!-- The files or behaviour that changed. -->

## How it was tested
<!-- The commands you ran and what they printed. Example:
- `.\scripts\validate.ps1 -Check`
- `.\scripts\policy-check.ps1`
- `.\scripts\plan-check.ps1`
-->

## Not tested
<!-- What you could not run or did not check. Write "nothing" only if that is true. -->

## Checklist
- [ ] No secrets, `*.tfstate`, `*.tfvars` or `.env` in the change
- [ ] `CHANGELOG.md` updated under `[Unreleased]`
- [ ] An ADR was added or updated if a decision with alternatives was made
- [ ] No inline `#checkov:skip`. Any exception is in `policies/exceptions.json`
