# Baseline checks and the CIS AWS Foundations Benchmark

This table says which recommendation of the CIS AWS Foundations Benchmark each check in
`policies/checkov/baseline.yaml` relates to. It is for orientation. It is not a compliance claim.
See ADR-0017 for what it is and what it is not.

Numbers and titles are from CIS AWS Foundations Benchmark v5.0.0 (published 2025-03-31).
A newer version can renumber them.

| Checkov check | What it enforces in this repository | CIS v5.0.0 recommendation | How close |
|---|---|---|---|
| CKV2_AWS_6, CKV_AWS_53, CKV_AWS_54, CKV_AWS_55, CKV_AWS_56 | The S3 bucket has a public access block with all four settings on | 2.1.4 Ensure that S3 is configured with 'Block Public Access' enabled | Partly. The benchmark names the bucket settings and the account settings. The baseline checks the bucket settings in code. It cannot see the account settings. |
| CKV_AWS_16 | RDS storage is encrypted | 2.2.1 Ensure that encryption-at-rest is enabled for RDS instances | Close, for RDS instances created by the Terraform in this repository |
| CKV_AWS_17 | RDS is not publicly accessible | 2.2.3 Ensure that RDS instances are not publicly accessible | Close, for RDS instances created by the Terraform in this repository |
| CKV_AWS_24, CKV_AWS_25 | No security group rule opens port 22 (SSH) or 3389 (RDP) to 0.0.0.0/0 | 5.3 Ensure no security groups allow ingress from 0.0.0.0/0 to remote server administration ports | Partly. Only these two ports, and only the 0.0.0.0/0 form. 5.3 is numbered 5.2 in v3.0.0. |
| CKV_AWS_23 | Every security group and rule has a description | none | This is good practice and has no CIS recommendation |

## What is not covered

Most of the benchmark is outside what this repository can check, because it is about an account
and not about the code in a module: IAM and the root user, CloudTrail, AWS Config, monitoring and
alarms, and the account level S3 settings. A Terraform file cannot show those. They need a tool that
reads a running account, such as AWS Security Hub with the CIS standard turned on.

Recommendations that look related and are not in the baseline: 5.4 (the same ports, for `::/0`),
2.2.2 (auto minor version upgrade for RDS) and 2.2.4 (Multi-AZ for RDS). Whether CKV_AWS_24 and
CKV_AWS_25 also see `::/0` was not checked here.

## Where the numbers come from

- CIS Amazon Web Services Foundations Benchmark v5.0.0, table of contents (recommendation numbers and
  titles): <https://itsecure.hu/wp-content/uploads/2025/05/CIS_Amazon_Web_Services_Foundations_Benchmark_v5.0.0.pdf>
- AWS Security Hub, CIS AWS Foundations Benchmark (the control to recommendation table, including the
  v5.0.0 and v3.0.0 numbers of the security group recommendation):
  <https://docs.aws.amazon.com/securityhub/latest/userguide/cis-aws-foundations-benchmark.html>

The mapping from a Checkov check to a recommendation was made by hand from the titles. Checkov can
carry such a mapping itself, but it is empty in this setup, which runs without the Prisma Cloud
connection (ADR-0015).
