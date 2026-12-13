# Changelog

All notable changes are listed here. The format follows Keep a Changelog.

## [Unreleased]

### Added
- Repository scaffold: README, MIT license, `.gitignore`, `.gitattributes`, pinned
  `requirements-dev.txt`.
- ADR-0001: choice of Terraform, Checkov and Conftest, with the alternatives considered.
- Module `network`: VPC with public and private subnets, no NAT gateway, locked default security group.
- Module `security-group`: starts closed, rules as separate resources, rejects `0.0.0.0/0` except for ports 80 and 443.
- `scripts/validate.ps1`: formats the Terraform files and validates every module.
- ADR-0002: module design rules.
- Module `rds-postgres`: encrypted, private, backed up; the administrator password is managed by RDS in Secrets Manager.
- Module `s3-bucket`: all public access blocked, encrypted, TLS required, versioning on by default.
- Module `ecs-service`: Fargate service that rejects the `latest` tag, with a read-only root filesystem and a least-privilege execution role.
- ADR-0003: defaults for the database, bucket and service modules.
- Checkov policy baseline (`policies/checkov/baseline.yaml`): S3 not public, RDS encrypted and private, security group basics.
- `examples/dummy-env` (must pass) and `examples/violations` (must be rejected), with `expected-checks.txt` per violation.
- `scripts/policy-check.ps1`: runs the baseline against the example and the violations.
- `scripts/validate.ps1` also validates `examples/dummy-env`.
- ADR-0004: the policy baseline is a short allowlist.
- Conftest rule `policies/conftest/owner_tag.rego`: every taggable resource in a plan has an Owner tag, with Rego unit tests.
- `scripts/plan-check.ps1`: plans the example environment and the violation offline and checks the rule.
- `examples/violations/missing-owner-tag`.
- Module `network`: optional `availability_zones` input, so a plan can run without AWS access.
- ADR-0005: the Owner tag rule runs on the plan, with Conftest.
