# ADR-0013: Provider versions are locked in the environments, not in the modules

Status: accepted

## Context

ADR-0006 left `.terraform.lock.hcl` out of Git. Every run then resolves the newest AWS provider
allowed by `~> 6.0`, so a provider release can turn CI red on code nobody changed, and the plan of
`examples/dummy-env` is not the same plan from one week to the next. ADR-0006 named this a known
trade-off and named the lock file as the alternative.

Terraform's documentation says the lock file belongs to the configuration as a whole, not to each
module, and advises committing it. A module is not planned on its own: it is used by an
environment, and the environment's lock file decides which provider version runs.

## Decision

1. **Commit `.terraform.lock.hcl` in every environment**: `examples/dummy-env` and each folder in
   `examples/violations` that has an `expected-messages.txt`. These are the folders where Terraform
   runs (`validate.ps1` and `plan-check.ps1`). The other violation examples are only read by
   Checkov, so they have no lock file.
2. **Do not commit it in `modules/`.** The modules are validated and tested against the newest
   provider that `~> 6.0` allows. That is what a user of the module gets, so a break shows up here
   first. This is a choice, not an omission: it keeps an early warning, and it costs an occasional red
   module check that has no cause in the code (the playbook says what to do).
3. **Four platforms in each file** (`windows_amd64`, `linux_amd64`, `darwin_arm64`,
   `darwin_amd64`), so the file made on a Windows laptop is accepted on the Linux runner and on a Mac.
   `linux_arm64` is not included; add it to `$platforms` in `scripts/lock-providers.ps1` when it is needed.
4. **One script**: `scripts/lock-providers.ps1` creates the files, `-Upgrade` moves them to the newest
   allowed version, and `-Check` fails when a file is missing or does not match the configuration. The
   check uses `terraform init -lockfile=readonly`, which fails instead of rewriting the file.
5. **The check runs first in the `Terraform validate` job**, on the clean checkout. The `init` in
   the later steps could otherwise add checksums to the file and hide the problem. It is a step in an
   existing job, not a new job, so the required checks do not change.
6. **Dependabot** gets a `terraform` entry for the environments, with a 14-day cooldown (the
   two-week rule of SOP-3) and one grouped pull request. SOP-7 covers updating by hand.
7. **`.gitignore`** keeps ignoring the file everywhere, with one exception for `examples/`.

## Alternatives considered

- **Lock the modules too.** The tests would never see a new provider, and nothing a module's user
  gets would be tested. Rejected for the reason in decision 2.
- **Keep ignoring the file (ADR-0006).** Simple, but the plan check results move without a change in
  the repository. Rejected.
- **Pin the provider exactly in `required_providers`.** It pins a version but not a checksum, and in a
  module it would force that version on every user. Rejected.

## Consequences

- A new provider release no longer changes the result of `plan-check` or the policy check of
  `dummy-env`. It moves only in a pull request, where the diff shows the old and the new version.
- `Terraform validate` and the module tests can still turn red on a new provider release. That is
  decision 2.
- A new folder in `examples/`, or a changed constraint in `versions.tf`, needs a new lock file in
  the same pull request, or the lock check fails with a message that says what to run.
- The locked version of an environment and the version the module tests use can differ for a while.
- The lock files are generated files: review the `version` line in the diff, not the hashes.

## Not covered

- What was tried, on the maintainer's Windows laptop (Windows PowerShell 5.1, Terraform with the AWS
  provider 6.75.0): `scripts/lock-providers.ps1` wrote the two lock files with checksums for the four
  platforms, `-Check` passed on them, and `-Check` reported a folder with no lock file. Then
  `validate.ps1 -Check`, `test-modules.ps1`, `policy-check.ps1` and `plan-check.ps1` all passed with
  the lock files in place.
- **Not tried yet**, so they are verified only by this pull request's own run: the `-Check` step on the
  Linux runner (it is the first place where the checksums for another platform are needed); that
  `init -lockfile=readonly` fails when a lock file is present but out of date (only the
  missing-file case was seen); whether Dependabot's `terraform` entry updates the files as intended;
  and `-Upgrade`.
- The first run failed because the system drive was full: the script downloads the provider for four
  platforms into the temporary folder, which needs a few gigabytes. Point `TEMP` and
  `TF_PLUGIN_CACHE_DIR` to a drive with space if that happens.
- Module versions are not locked by this file. It tracks provider dependencies only, and the modules
  here are local paths.
