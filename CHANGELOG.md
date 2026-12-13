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
