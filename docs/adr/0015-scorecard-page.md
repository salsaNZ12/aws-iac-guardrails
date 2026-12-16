# ADR-0015: A scorecard page, built from the repository's own files

Status: accepted

## Context

The checks of this repository run in CI and report in logs and in the Security tab. Nobody can see
at a glance which module passes which rule, how many exceptions are active, or which one is about to
expire. A page that shows this is a way to present the work. It must not become a second source of
truth, and it must not show a number that nothing produced.

## Decision

1. **A static page, generated from the repository's files.** `scripts/scorecard.py` runs the Checkov
   baseline on each module, on `examples/dummy-env` and on each violation example, reads
   `policies/exceptions.json` and the provider lock files, and writes `site/index.html` and
   `site/scorecard.json`. The page has no JavaScript, no external fonts and no third-party request.
2. **It reports, it does not decide.** The jobs that block a merge stay the CI jobs. The scorecard
   jobs are not required checks. The page says what it does not show: the Owner tag rule (it judges a
   plan, which needs Terraform and Docker), the test results, the lint and the secret scan.
3. **Python, not PowerShell.** The other scripts are PowerShell (ADR-0006). This one reads JSON from
   Checkov and writes HTML, runs in the same virtual environment as Checkov, and needs only the
   standard library. It is still one script for the laptop and for CI.
4. **Tests are shown as declared.** The count is the number of `run` blocks in the test files, and
   the page says so. The result of running them is the `Terraform validate` job.
5. **Published with GitHub Pages from a workflow** (`.github/workflows/scorecard.yml`), source
   "GitHub Actions". A pull request builds the page and publishes nothing. `main` publishes after a
   merge, every Monday (the days left of an exception change with time), and on request.
6. **Least privilege.** The workflow default is `contents: read`. Only the deploy job has
   `pages: write` and `id-token: write`. Two new actions are pinned to a full commit SHA, like the
   others (ADR-0006): `actions/upload-pages-artifact` v5.0.0 (commit of 2026-04-08) and
   `actions/deploy-pages` v5.0.1 (commit of 2026-09-01), both more than two weeks old. Dependabot
   updates them.

## Alternatives considered

- **A Markdown file committed to `docs/`.** No Pages setting, but every rebuild is a commit, and a
  generated file in Git drifts. Rejected.
- **A documentation site (MkDocs).** The right tool for the catalogue of modules and rules, and it
  is a later step. The scorecard is one page of facts and does not need it.
- **Counting the tests by running them.** It would need Terraform in the job, and the `Terraform
  validate` job already does it. Rejected: the page says "declared".
- **A badge service.** A third party would draw the page. Rejected.

## Consequences

- **The page is public** when the repository is. It lists every active exception with its resource,
  owner and risk. That is by design (ADR-0007), but an exception for something sensitive should be
  worded with that in mind.
- **GitHub Pages must be switched on once**, by hand (Settings, Pages, Source: GitHub Actions). It is
  a setting on GitHub and not a file. Until then the deploy job fails and the page does not exist.
- The numbers can be a week old. The date and the commit are on the page.
- A baseline check that applies to no resource of a module shows as `n/a`. `network` and
  `ecs-service` are all `n/a` today: the baseline does not cover them. The page makes that visible,
  which is a finding and not a bug.
- A new Python script is code that must be kept working. It is exercised by the build job on every
  pull request.

## Not covered

- What was tried: the generator was run on Linux, with Checkov 3.4.14 (the pinned version), on the
  real files of the repository. Its numbers match what the laptop runs showed (`dummy-env` 24 checks
  passed and 0 failed, every violation rejected, and the declared test counts equal the number of
  tests that passed). The page was looked at in a browser at desktop and phone width, light and dark.
- Tried since: the script on the maintainer's Windows laptop (Windows PowerShell 5.1) builds the page;
  the `Build scorecard` job passed on the pull request and on `main`; the `Deploy scorecard` job
  passed on `main`; and the maintainer opened the page at
  https://salsanz12.github.io/aws-iac-guardrails/. Pages was switched on by hand beforehand, as
  described in the consequences above.
- **Not tried yet**: the Monday schedule, the manual run, and a Dependabot pull request for the two
  Pages actions.
