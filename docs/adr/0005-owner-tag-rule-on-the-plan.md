# ADR-0005: The Owner tag rule runs on the plan, with Conftest

Status: accepted

## Context

The rule is "every resource has an Owner tag". Tags in this repository are built inside modules
with `merge()`, from inputs. A tool that reads the `.tf` files has to work these out itself, and
a Checkov tag check stayed silent for tags built this way inside a module call (measured in
[docs/tool-comparison.md](../tool-comparison.md)). The Terraform plan, in JSON form, already
contains the final tags of every resource (`tags_all`).

## Decision

1. The rule is written in Rego (`policies/conftest/owner_tag.rego`) and checks the plan JSON with
   Conftest. A resource is taggable when its planned state has `tags_all`. It must have a non-empty
   `Owner`.
2. **Unknown tags are checked through `tags`.** A resource with no tags and no provider
   `default_tags` gets an unknown `tags_all` in the plan (found when `missing-owner-tag` first
   passed with only a warning). So when `tags_all` is unknown, the rule checks the configured `tags`
   and fails if they are known and have no Owner. Only when `tags` is unknown too (it depends on
   values known after apply) does the rule warn instead of failing.
3. **The plan runs without AWS.** `scripts/plan-check.ps1` writes a temporary
   `offline_override.tf` that gives the provider mock credentials and turns off its start-up checks,
   runs `terraform plan`, and deletes the file afterwards. For this to work the `network` module
   accepts an explicit `availability_zones` list, because looking zones up needs the AWS API.
4. **The example environment has no provider `default_tags`.** Otherwise `default_tags` could
   supply the `Owner` tag and hide a module that forgot it.
5. **The rule is tested three ways.** Rego unit tests (`conftest verify`), the plan of
   `examples/dummy-env` (must pass), and the plan of `examples/violations/missing-owner-tag` (must be
   rejected, with the message named in `expected-messages.txt`).

## Alternatives considered

- **A custom Checkov policy for the tag.** Tested in stage 6b: Checkov 3.4.14 can check
  `tags.Owner`, also in a module that builds its tags with `merge()`, when the module folder is
  scanned directly. It was not chosen because, scanned through the example environment that calls
  the modules, it printed nothing for tags built with `merge()` and module inputs (no pass, no
  failure), which is the pattern this repository uses. The first version of this ADR said Checkov
  "cannot see through `merge()`"; that was too strong, and a later version said Checkov "reported
  no resources" in modules, which was also wrong. This text is what was measured.
- **Conftest on the `.tf` files** (HCL parser). Same limit: nothing is computed.
- **terraform-compliance, or tfsec/Trivy for tags.** Also valid. Conftest was chosen because the
  rules are plain Rego that can be unit-tested, and it is vendor-neutral.
- **Plan with real credentials against AWS.** Closer to a real run, but it needs an account and
  secrets on every machine, and reading data from AWS is not needed for this rule.

## Consequences

- The mock credentials are text in a temporary file. They are not secrets and do nothing, but the
  script must keep deleting the file. `*_override.tf` is also in `.gitignore`.
- Only resources that appear in the plan are checked. A module that is never used in an
  environment is not checked by this rule.
- Passing means "the planned resources carry an Owner tag", not that the value is correct.
