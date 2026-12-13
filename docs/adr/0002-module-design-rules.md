# ADR-0002: Module design rules

Status: accepted

## Context

The modules are the baseline other environments are built from, so their defaults matter more than
their flexibility. A reviewer should be able to see why each default is there.

## Decision

1. **Safe defaults, explicit opt-in.** A security group has no rules until some are given. A subnet
   does not assign public IP addresses. The VPC's default security group is emptied.
2. **No NAT gateway.** It is billed every hour and is a common cause of surprise bills. Private
   subnets have no route out. A module that needs outbound access from a private subnet will say so
   and ask for it.
3. **Required ownership.** `owner` is a required input and becomes the `Owner` tag, together with
   `ManagedBy`. The policy "every resource has an Owner tag" is checked later by Conftest, so this
   is the first of two layers.
4. **Validate inputs inside the module.** For example, a rule that opens a port to `0.0.0.0/0` is
   rejected unless it is one port, 80 or 443. The policy checks are the second layer.
5. **Rules as separate resources.** Security group rules use their own resources, so editing one
   rule does not replace the whole group.
6. **Pinned provider range.** `hashicorp/aws ~> 6.0` and Terraform `>= 1.9`, the same range already
   used and applied in an earlier project.

## Alternatives considered

- **Inline `ingress` and `egress` blocks in the security group.** Simpler to read, but changing a
  rule can force a replacement, and the AWS provider documents the separate resources as the
  preferred way.
- **Rely on provider `default_tags` for `Owner`.** Easy, but then the module can be used with no
  owner at all. A required input fails earlier.
- **Include a NAT gateway option now.** Useful in real environments, but it adds cost and a lot of
  surface for a first version. It can come back as an explicit opt-in.

## Consequences

- Safe by default means a new user must add rules before anything works. The README examples show
  how.
- VPC flow logs and network ACLs are not part of this version. Checkov is expected to flag flow logs;
  that finding will be handled, with a written reason, in stage 4.
- These rules describe what this project chose. They are not a claim of compliance with any standard.
