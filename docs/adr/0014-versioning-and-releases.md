# ADR-0014: One version for the whole repository, released with a Git tag

Status: accepted

## Context

The repository holds five modules, the policies and the scripts. A user of a module needs a fixed
point to pin to, so that a later change cannot alter their plan without a decision on their side.
Terraform can take a module straight from a Git tag. Until now there has been no tag, and the
`CHANGELOG.md` has only an `[Unreleased]` section.

## Decision

1. **One version for the whole repository**, in Semantic Versioning form `vMAJOR.MINOR.PATCH`,
   written as an annotated Git tag on `main`. All modules are released together. The first release
   is `v0.1.0`.
2. **`0.x` means the interface may still change.** Anything may change between `0.x` releases, but a
   change that can break a user is marked **Breaking:** in the changelog. That means: an input or
   output removed or renamed, a new required input, a default that changes what the module creates,
   a stricter validation that rejects a value that was accepted, or a higher minimum version of
   Terraform or the provider. From `1.0.0` a breaking change needs a new major version.
3. **The changelog is the release note.** At release time `[Unreleased]` becomes the new version with
   its date, and a new empty `[Unreleased]` is added above it. The GitHub Release text is copied
   from that section. The steps are SOP-8.
4. **Users pin with `?ref=`**, for example
   `git::https://github.com/salsaNZ12/aws-iac-guardrails.git//modules/s3-bucket?ref=v0.1.0`.
5. **A tag is never moved or deleted.** A wrong release is fixed with the next patch version.
6. **No release automation yet.** Tagging and the GitHub Release are done by hand (SOP-8). A workflow
   that does it would need a token with write access to the repository, which is more than this
   project needs for one maintainer.

## Alternatives considered

- **A version per module** (tags like `s3-bucket/v1.2.0`). Precise, but five version lines for one
  maintainer, and the modules are tested together against the same policies. Rejected.
- **Calendar versions.** They say when, not whether a change is safe to take. Rejected.
- **Start at `1.0.0`.** It would promise a stable interface. Nothing has been applied to a real AWS
  account yet, so the honest start is `0.1.0`.

## Consequences

- A user can stay on a tag as long as they want. The environments in `examples/` use the modules by
  path, not by tag, so they always test the code on `main`.
- Every pull request that changes a module's inputs, outputs or defaults should say in the
  changelog whether it is breaking. The reviewer is the only check on that.
- `v0.1.0` says what exists, not that it is ready for production (see README, Known limitations).

## Not covered

- Pinning to the tag from another repository has not been tried yet. SOP-8 step 6 does it after
  each release, with `terraform init` only.
- Tag protection (a GitHub ruleset that forbids moving or deleting `v*` tags) is a setting on
  GitHub, not a file here, and is not set by this change.
