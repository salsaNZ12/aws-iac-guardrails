# ADR-0003: Defaults for the database, bucket and service modules

Status: accepted

## Context

The first policy examples are "S3 buckets are not public" and "RDS is encrypted". The modules for
the database, the bucket and the service should make those mistakes hard to write, so the policy
checks are a second layer and not the only one.

## Decision

1. **Protections with no off switch.** In `rds-postgres`, storage encryption is always on and the
   database is never publicly accessible. In `s3-bucket`, all four public access blocks and
   encryption are always on, and non-TLS requests are denied. A variable would only be a way to
   undo them.
2. **No password in code.** The database administrator password is created and held by RDS in AWS
   Secrets Manager (`manage_master_user_password`). Terraform code, variables and the plan never
   contain it. The consumer reads `master_user_secret_arn`.
3. **Safe for data, explicit for throwaways.** Deletion protection and the final snapshot are on by
   default. A throwaway environment sets `deletion_protection = false` and
   `skip_final_snapshot = true` on purpose, and the code shows that choice.
4. **Secrets are references.** `ecs-service` takes secrets as ARNs. The execution role may read
   exactly those ARNs and nothing else. The task itself has no AWS permissions.
5. **No `latest` image tag.** The module rejects it, so a deployment can be repeated.
   Amended: an image with no tag at all is rejected too, because Docker pulls it as `latest`.
   The module test (ADR-0008) found that `nginx` passed the first version of this rule. A digest
   (`@sha256:` and 64 hex characters) is accepted as a pinned image.
6. **Cost-bearing extras are opt-in.** Multi-AZ, Container Insights and access logging are off by
   default. The README of each module says which Checkov findings that is expected to cause.

## Alternatives considered

- **A Terraform-generated password (`random_password`).** It works and was used in an earlier
  project, but the password ends up in the state file. RDS-managed passwords avoid that.
- **Variables for every protection, defaulting to safe.** More flexible, but then each user can turn
  a protection off, and the policy checks would be the only barrier.
- **One combined module for the service and the database.** Fewer inputs, but the modules would be
  hard to reuse separately.
- **Creating the load balancer inside `ecs-service`.** Convenient, but it hides a billed resource
  inside another module. It stays a separate concern for a later module.

## Consequences

- Users must pass more explicit choices (owner, throwaway flags, an image tag). That is intended.
- Findings that these defaults do not cover, such as enhanced monitoring for RDS or S3 access
  logging, are expected from Checkov in stage 4 and will be handled with a written reason.
- This describes what the modules do today. It is not a claim of compliance with any standard.
