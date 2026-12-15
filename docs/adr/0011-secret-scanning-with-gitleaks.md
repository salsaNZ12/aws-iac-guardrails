# ADR-0011: Secret scanning with gitleaks, from a pinned image

Status: accepted

## Context

The rules say "no `*.tfstate`, `*.tfvars`, `.env` or access keys in Git, ever" (SOP). Until now only
one automatic check backs that up: the `detect-private-key` hook (ADR-0010), which finds private key
files and nothing else. Access keys and tokens are not covered. A secret that reaches Git history
is hard to remove and must be treated as leaked, so the check belongs before the commit and again
in CI.

## Decision

1. **Use gitleaks** with its default rules, run as a `dir` scan.
2. **Run it from the official Docker image, pinned by digest** (`v8.30.1`, the digest is in
   `scripts/secrets-check.ps1`). The hook that gitleaks ships for pre-commit builds the tool from
   source and needs Go on every laptop, and it cannot be pinned this precisely. A pinned image
   is the same pattern as Conftest (ADR-0005) and terraform-docs (ADR-0009), so the laptop and CI
   run the same binary.
3. **One script for both places**: `scripts/secrets-check.ps1`. It runs a self-test first, then
   scans. The self-test builds a fake AWS access key at run time (never stored in the repository)
   and requires that it is found, and that a clean file passes. If either is wrong the script stops
   without scanning, because a scanner that finds nothing proves nothing.
4. **What is scanned**: every file Git tracks plus new files that `.gitignore` does not exclude,
   copied to a scratch folder inside `.git`. Ignored folders (`.venv`, `.terraform`) are left out,
   so the scan is quick and only reports what could be committed. New untracked files are included,
   so a secret is found before `git add`.
5. **Exit codes**: the script passes `--exit-code 2` to gitleaks. Without it gitleaks returns 1
   both when it finds a secret and when it fails, and the two must not be confused.
6. **Output is redacted** (`--redact`): a finding shows the file, line and rule, never the secret.
7. **Where it runs**: a local `pre-commit` hook (`secrets-check`, commit stage) and a separate CI
   job, `Secret scan`. The generic-hooks step in the Checkov job skips `secrets-check` through
   `SKIP`, as it does for `terraform-fmt` and `module-docs`.
8. **No allowlist yet.** There is no `.gitleaks.toml` and no ignore file. If a false positive
   appears, the fix is a new ADR that records what is allowed and why, not a silent ignore.

## Consequences

- The commit hook needs Docker Desktop. When Docker is off the commit stops with a clear message.
  `$env:SKIP = "secrets-check"` skips it once; CI still scans.
- `Secret scan` is a new job. It only blocks a merge once it is added to the required checks of the
  `protect-main` ruleset. That is a setting on GitHub, not a file in this repository.
- The image digest is inside a script, so Dependabot does not see it. It is updated by hand, as
  the terraform-docs digest is (SOP-4). The steps for gitleaks are in SOP-5. The age rule from
  SOP-3 applies: only a release that is at least two weeks old.

## Not covered

- **Git history.** This scans the files as they are now. A secret that was committed and later
  deleted is not found. A history scan (`gitleaks git`) is a possible follow-up; it needs the full
  clone in CI and has not been tried here.
- Secrets that look like ordinary text. gitleaks matches known formats and entropy; it is not a
  guarantee.
- The script was run on the maintainer's laptop (Windows PowerShell 5.1, Docker Desktop): the
  self-test passed, the repository scan found nothing, and a fake key in a new file was reported
  with its value hidden. The failure paths (a scanner that finds nothing, a scanner that crashes,
  Docker not running) were tried only on Linux with PowerShell 7 and a stand-in for the `docker`
  command. The `Secret scan` CI job is verified only by the pull request that adds it.

## Alternatives considered

- **The gitleaks pre-commit hook**: builds from source, needs Go, not pinned by digest. Rejected.
- **The gitleaks GitHub Action**: pinned by SHA like our other actions, but it would run a different
  code path from the laptop, and the license terms for organizations need checking. The script
  keeps one path. Rejected for now.
- **GitHub secret scanning (push protection)**: useful and free for public repositories, but it is a
  setting outside the repository and says nothing before the push. It complements this check, it
  does not replace it.
- **Scanning the working folder directly**: would also read `.venv` and `.terraform`, which are
  large and full of third-party text. Rejected in favor of the file list from Git.
