# Security policy

This is a personal learning and portfolio project. It is not a product and it makes no claim about
production readiness (see the README). Security reports are still welcome.

## What to report

- A secret, access key, state file or `.tfvars` file committed to this repository.
- A module default that is unsafe (for example a public bucket, an unencrypted database, or an
  open security group) and that the policy checks do not catch.
- A way to get a policy check to pass when it should fail, including a way around the exception
  mechanism in [ADR-0007](docs/adr/0007-policy-exceptions.md).
- A vulnerable pinned dependency or GitHub Action.

## How to report

Use GitHub's private vulnerability reporting: open the **Security** tab of the repository and
choose **Report a vulnerability**. If that button is not there, open an issue that says you have a
security report, without the details, and ask for a private channel.

Please do not put exploit details or secrets in a public issue.

## What to expect

This project has one maintainer and no service level. Reports are read on a best-effort basis.
There is no bounty.

## If you find a leaked credential

Revoke or rotate the credential first, then report it. Removing it from Git history does not make
it safe again.

## Supported versions

Only the `main` branch is maintained. There are no released versions yet.
