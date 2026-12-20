# ADR-0016: CI also runs the checks with OpenTofu

Status: accepted

## Context

ADR-0001 chose Terraform and left OpenTofu as "a later question". Some teams use OpenTofu, and a
module library that only works with one of the two is a narrower tool. The modules and the scripts
use plain HCL and the `terraform test` feature, so the question can be answered by running them.

## Decision

1. **One more CI job, `OpenTofu compatibility`**, that runs three of the existing scripts with
   OpenTofu 1.13.11 instead of Terraform: `validate.ps1 -Check` (format and validate), `test-modules.ps1`
   (the module tests with a mocked provider) and `plan-check.ps1` (plans `dummy-env` and the violation
   example offline, and runs the Conftest rule on the plans).
2. **The scripts do not change.** They call a command named `terraform`. The job puts a link named
   `terraform` that points at `tofu` first on the `PATH`, and checks that `terraform version` prints
   "OpenTofu", so the job cannot silently run the real Terraform.
3. **Only the pinned OpenTofu version.** `TOFU_VERSION` in `ci.yml` (1.13.11, a release of 2026-11-30,
   more than two weeks old). `opentofu/setup-opentofu` v2.0.2 is pinned to its commit SHA like the other
   actions (ADR-0006), with the wrapper turned off so the output is not changed.
4. **The lock files are not read-only here.** The committed lock files name the providers at
   `registry.terraform.io`. OpenTofu installs providers from its own registry, so `tofu init` is
   expected to add entries to the lock file in the job's working copy. That copy is discarded. The
   lock check of ADR-0013 stays in the `Terraform validate` job.
5. **Not a required check.** It reports compatibility. A break caused by OpenTofu does not stop a
   change that is correct for Terraform, which stays the primary tool.

## Alternatives considered

- **A matrix in the existing jobs** (Terraform and OpenTofu side by side). The jobs have different
  setup steps and different failure meanings, and a failure of the second tool would mark the required
  check red. Rejected.
- **A `-Tool` parameter in every script.** Changes three working scripts to save one link. Rejected.
- **Nightly OpenTofu releases.** Would find breaks early, and is noise for a small project. Rejected.

## Consequences

- OpenTofu is a second version to keep current. It is pinned by hand (SOP-10), and Dependabot does not
  read it. Only the action is updated by Dependabot.
- A new OpenTofu release can change a message or a format that a script reads (the test summary line,
  the plan JSON). The job turns red, and the log says which.
- "Works with OpenTofu" means: these three scripts pass with this version. It is not a claim about every
  feature of either tool.

## Not covered

- Nothing in this change has been run yet. The place where it was written has no Terraform and no
  OpenTofu. Unverified: that a link named `terraform` runs OpenTofu correctly, that the test summary line
  and the plan JSON are read the same way by the scripts and the Conftest rule, and how `tofu init` treats
  the committed lock files. The pull request's own run is the test, and this ADR is updated with the result.
- `terraform-docs`, TFLint, Checkov and Conftest do not depend on the tool and are not repeated.
