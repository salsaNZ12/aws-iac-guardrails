# ADR-0021: One apply and destroy of three modules on real AWS

Status: accepted

## Context

Until now the modules were checked without AWS: `terraform validate`, module tests with a mocked
provider, the Checkov baseline and the Conftest rule on an offline plan. The README listed "not tested
against real AWS" as its largest limitation. A mocked provider cannot show that AWS accepts what the
modules build, or that the safe defaults really end up on the resources.

Applying costs money only for some resources. A VPC without a NAT gateway, subnets, an internet
gateway, route tables, a security group and an empty S3 bucket have no hourly or monthly charge.
`rds-postgres`, `ecs-service` and any NAT gateway are billed by the hour.

## Decision

1. **Apply once, by hand, only the modules without an hourly charge:** `network`, `security-group` and
   `s3-bucket`, taken from the release tag `v0.2.0`. `rds-postgres` and `ecs-service` are not applied.
2. **From AWS CloudShell, with the credentials of the console session.** No access key is created and
   none is stored. CI is not involved and still has no way to apply (ADR-0006, ADR-0020).
3. **Follow SOP-13:** a budget alert first, read the plan before applying, verify the result with
   read-only calls, destroy in the same session, then prove with read-only calls that nothing is left.
4. **Write down what was and was not shown** (this ADR). Account numbers and resource IDs are not
   written into the repository.

## What was done (2026-12-23)

- Region `ap-southeast-2`. Terraform 1.17.2 (checksum of the download checked) and provider
  `hashicorp/aws` 6.75.0. The configuration called the three modules with `?ref=v0.2.0`: a VPC
  `10.0.0.0/16` over two zones, one security group with one inbound rule (HTTPS from inside the VPC), and
  one bucket with `force_destroy` on.
- `terraform plan`: 22 to add. `terraform apply` of the saved plan: 22 added, no error.
- Read-only calls to AWS after the apply showed:
  - bucket: all four public access block settings `true`, encryption `AES256`, versioning `Enabled`,
    the `Owner` tag, and a policy that denies requests without TLS;
  - network: the VPC range as planned, 4 subnets and none of them gives out a public IP address on
    launch, 0 NAT gateways;
  - security groups: the module's group had 1 inbound rule and 0 outbound rules, and the VPC's default
    group had 0 and 0.
- `terraform destroy`: 22 destroyed, no error.
- Read-only calls after the destroy: the bucket answered "404 Not Found", the account listed no bucket,
  and the VPCs, subnets, security groups, internet gateways and route tables carrying the trial's
  `Owner` tag were all 0.

## Observations

- The account is a member of an AWS Organization. A service control policy of the organization denies
  several services (RDS, load balancing, ECS, EC2 calls) outside `ap-southeast-2`, so the trial ran in
  that region. The calls of the trial were allowed.
- Creating the bucket's lifecycle configuration took 56 seconds. The rest took seconds.
- The security group had no outbound rule, which means AWS's default "allow all outbound" rule was
  removed, as the module intends.
- Before the trial the Budgets page showed a small amount used this month (under one US dollar), and
  Cost Explorer showed US$0.00 net for the services it listed. The cause was not found. It is not from
  this repository, which had applied nothing. The cost after the trial was not checked.

## Not covered

- `rds-postgres` and `ecs-service` were never planned or applied against real AWS.
- Only one region, one time. Nothing was run over time, under load, or from a pull request.
- Checkov and Conftest were not run on this plan. They run in CI on the same module code, on the
  environment in `examples/dummy-env`.
- The emptiness check filters by tag. It is not a scan of the whole account. The "no bucket" check is
  account-wide, because buckets were listed without a filter.
- `force_destroy` was on and the bucket was empty. Destroying a bucket that holds objects was not tried.
- The billing page lags behind. Whether the trial added any cost was not checked.
- Whether another account, with other organization rules, accepts the same configuration.

## Consequences

- The README now says that three of the five modules were applied once to real AWS and destroyed again.
  It does not say they are ready for production.
- `docs/sop.md` gets SOP-13, so the trial can be repeated, for example for a new module without an
  hourly charge.
- A module with an hourly charge needs its cost read first (Infracost, ADR-0019) and a new decision.
