# ADR-0010: Pre-commit hooks, with CI as the gate

Status: accepted

## Context

CI already checks formatting, validity, tests, docs and policy, but a mistake is only found after
a push, which costs a round trip. Small mistakes (trailing spaces, a missing final newline, broken
YAML, a private key pasted by accident) are cheapest to catch before the commit exists.

## Decision

1. **Use the `pre-commit` framework** with `.pre-commit-config.yaml`, installed from
   `requirements-dev.txt` (pinned to 4.7.0, like Checkov). `default_install_hook_types` installs
   both a commit hook and a push hook with one `pre-commit install`.
2. **Generic hooks** from `pre-commit/pre-commit-hooks` v6.0.0: trailing whitespace (Markdown
   line breaks kept), end of file, YAML syntax, merge-conflict markers, case conflicts, private
   keys, and files over 500 KB.
3. **Local hooks.** `terraform fmt -recursive` on commit. `docs.ps1 -Check` on push only, because
   it needs Docker Desktop and takes longer.
4. **The hook revision is pinned to a full commit SHA** with the tag in a comment, as for GitHub
   Actions (ADR-0006). Dependabot has a `pre-commit` ecosystem and opens the update pull requests.
5. **CI is the gate, hooks are a convenience.** Anyone can skip hooks (`--no-verify`) or never
   install them, so CI runs the generic hooks with `pre-commit run --all-files`. `terraform-fmt`
   and `module-docs` are skipped there (`SKIP`), because the `Terraform validate` job already runs
   both through the scripts.

## Consequences

- The generic hooks run inside the existing `Checkov policy check` job, since it already has the
  Python environment. That job name no longer describes everything it does. Renaming it would
  break the required-check setting in the `protect-main` ruleset, so the name stays and this
  ADR is the record. A separate job would be cleaner and costs another required check.
- Hooks that fix files (whitespace, end of file) change them and stop the commit; the commit is
  made again after `git add`.
- Python 3.11 or newer is needed, as for Checkov.

## Alternatives considered

- **Hooks written by hand in `.git/hooks`**: not versioned, not shared. Rejected.
- **`antonbabenko/pre-commit-terraform`**: wraps terraform fmt, validate, docs and TFLint, but
  runs its own docs injection and installs tools on each machine. Our scripts already do the same
  work the same way on the laptop and in CI, so a second implementation would drift. Rejected for now.
- **A separate CI job for hooks**: cleaner name, but an extra required check to maintain.
