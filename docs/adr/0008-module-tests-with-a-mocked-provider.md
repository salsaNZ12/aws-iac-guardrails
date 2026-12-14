# ADR-0008: Modules are tested with `terraform test` and a mocked provider

Status: accepted

## Context

Until now the modules were checked by `terraform validate`, the Checkov baseline, and the Owner tag
rule on the plan of `examples/dummy-env`. None of these checks a module's own logic: that the
subnet ranges are split as documented, that a security group starts closed, that a bucket is
encrypted by default, or that a bad input is refused with the intended validation. This repository
has no AWS account in its checks (ADR-0006), so a test that creates real resources is not an option.

## Decision

1. **`terraform test` with `mock_provider "aws"`.** Each module has a `tests/<module>.tftest.hcl`.
   The mocked provider answers instead of AWS, so no account, no credentials and no cost are
   involved. Terraform still downloads the provider once to read its schema.
2. **Most runs use `command = plan`.** Values that the module sets itself are known at plan time and
   can be asserted. Two places need something else: the network module's default zone lookup is
   tested with `command = apply` (still mocked, nothing real is created) and a `mock_data` list of
   zones, and the ecs-service module's region lookup is given a fixed value with `override_data`
   and `override_during = plan`.
3. **Three kinds of test per module.** The safe defaults (what the README promises), each option
   reaching the resource it should, and every input validation refused with `expect_failures`.
   The tag tests also check that an `Owner` passed through `tags` cannot replace the `owner` input.
4. **`scripts/test-modules.ps1` runs them**, on the laptop and in CI. In CI it is a step of the
   existing `Terraform validate` job, so the set of required checks does not change.
5. **Format.** `terraform fmt -recursive -check` also checks `.tftest.hcl` files, so
   `scripts/validate.ps1` covers them.

## Alternatives considered

- **Terratest or another test that applies real infrastructure.** The strongest proof, but it needs
  an AWS account, credentials in CI and a bill, which this repository avoids on purpose.
- **Only `terraform plan` plus the policy checks.** Already in place. It does not assert what the
  module is supposed to do, and it does not exercise the validation rules.
- **Policy tests only (Rego).** Those test the rules, not the modules.
- **`command = apply` everywhere.** Mocked applies hand back generated values, such as an empty list
  for the database's `master_user_secret`, which breaks outputs that index into it. Plans leave
  those values unknown instead, so plan is the default.

## Consequences

- **The mock is not AWS.** A passing test means the module builds the configuration it claims to
  build. It does not mean AWS accepts it. Only a real apply proves that.
- **Some contents are not asserted.** The IAM policy documents (the TLS-only bucket policy, the
  secret-reading policy and the task assume-role policy) are built by data sources, and their JSON
  is not checked here.
- **Version.** `terraform test` with mock providers needs Terraform 1.7 or newer, and the
  `override_during` setting used for the region may need a newer one still. The modules say
  `>= 1.9` and CI uses 1.17.2. Check the version before running the tests on an older Terraform.
- **Tests have to be kept in step.** A change to a default must change the matching test. That is
  intended: the test is the written statement of the default.
- **Counting.** The script fails when there are no tests at all, but not when a module has fewer
  tests than before.
