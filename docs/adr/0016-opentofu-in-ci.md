# ADR-0016: CI also runs the checks with OpenTofu

Status: accepted

## Context

ADR-0001 chose Terraform and left OpenTofu as "a later question". Some teams use OpenTofu, and a
module library that only works with one of the two is a narrower tool. The modules and the scripts
use plain HCL and the `terraform test` feature, so the question can be answered by running them.

## Decision

1. **One more CI job, `OpenTofu compatibility`**, that runs `plan-check.ps1` with OpenTofu 1.13.11
   instead of Terraform (Rego tests, then it plans `dummy-env` and the violation example offline and
   runs the Conftest rule on the plans). `validate.ps1 -Check` and `test-modules.ps1` are not run, see
   "What the first run showed".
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

## What the first run showed

The first version of the job also ran `validate.ps1 -Check` and `test-modules.ps1`. The set-up, the
link named `terraform` and the "is it OpenTofu" check all passed. `validate.ps1` then failed in
`ecs-service` at `init`:

```
Error: Unsupported argument
  on tests/ecs-service.tftest.hcl line 18, in override_data:
  18:   override_during = plan
An argument named "override_during" is not expected here.
```

So OpenTofu 1.13.11 does not accept `override_during`, which the `ecs-service` test uses to set the
region (ADR-0008 had named this as a risk). The test file is read at `init`, so `validate.ps1` fails in
that module too, and `test-modules.ps1` would fail there as well. The test was not changed: it is
correct for Terraform, the primary tool, and a different way to set the region would have to be tried
against both tools. Until then these two scripts are Terraform only.

## Alternatives considered

- **A matrix in the existing jobs** (Terraform and OpenTofu side by side). The jobs have different
  setup steps and different failure meanings, and a failure of the second tool would mark the required
  check red. Rejected.
- **Change the `ecs-service` test so that both tools accept it.** Touches a working test to serve the
  secondary tool. Not done now.
- **A `-Tool` parameter in every script.** Changes three working scripts to save one link. Rejected.
- **Nightly OpenTofu releases.** Would find breaks early, and is noise for a small project. Rejected.

## Consequences

- OpenTofu is a second version to keep current. It is pinned by hand (SOP-10), and Dependabot does not
  read it. Only the action is updated by Dependabot.
- A new OpenTofu release can change a message or a format that a script reads (the test summary line,
  the plan JSON). The job turns red, and the log says which.
- "Works with OpenTofu" means: the plan check passes with this version. It does not mean the modules'
  tests run on OpenTofu: the `ecs-service` test does not (see above). It is not a claim about every
  feature of either tool.

## Not covered

- The reduced job (plan check only) has not run yet; the pull request's own run is its test. The place
  where this was written has no Terraform and no OpenTofu. Unverified: that the plan JSON is read the
  same way by the Conftest rule, and how `tofu init` treats the committed lock files in the examples.
- Not known: whether other module tests, or other files, hold more things OpenTofu rejects. Only
  `ecs-service` was reached before the first run stopped.
- `terraform-docs`, TFLint, Checkov and Conftest do not depend on the tool and are not repeated.
