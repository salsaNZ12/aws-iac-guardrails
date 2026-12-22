# ADR-0017: A hand-written mapping from the baseline to the CIS AWS Foundations Benchmark

Status: accepted

## Context

People who read the baseline often ask which standard it follows. The honest answer is none: it
is a short list chosen for three themes (ADR-0004). Still, most of the checks line up with
recommendations of the CIS AWS Foundations Benchmark, and saying which ones helps a reader place
the baseline, and shows what is left out.

Checkov can attach benchmark names to its results (the `benchmarks` field). In this setup that field
is empty, because Checkov runs offline without the Prisma Cloud connection (ADR-0015).

## Decision

1. **A table in `docs/cis-mapping.md`**, written by hand, from each check's title to the CIS v5.0.0
   recommendation title. The version is named in the file.
2. **Informational only.** The table says "related to". It does not say "compliant with". A column
   says how close each line is, and one check (CKV_AWS_23) is listed as having no recommendation.
3. **Sources are named in the file**: the benchmark's table of contents and the AWS Security Hub page
   for the benchmark. The numbers were read from those, not from memory.
4. **Nothing in CI changes and the scorecard does not show the mapping.** A wrong number in a
   table does not fail a build, and the scorecard is generated and has no place for hand-written text.
5. **SOP-2 gets a step**: when a check is added to the baseline, add its line to the table, or write
   "none".

## Alternatives considered

- **Let Checkov print the benchmark names.** Not available offline here. Turning on the connection to
  get it is a larger change with its own cost (ADR-0015).
- **Claim CIS compliance for the baseline.** Not true, and it would be easy to disprove: the baseline
  has ten checks and the benchmark is mostly about the account.
- **Do not map at all.** Simplest. It leaves the question "which standard" without an answer.

## Consequences

- The table can go out of date when CIS publishes a new version, and nothing tells us. A person
  must check it when a new version appears.
- A reader can see how little of the benchmark a Terraform-only check can reach.

## Not covered

- Whether CKV_AWS_24 and CKV_AWS_25 also see `::/0` (the subject of recommendation 5.4).
- The recommendation numbers of CIS v3.0.0, except the one for security groups.
- The table was not checked by anyone who works with the benchmark. A reader who finds a wrong line should open an issue.
