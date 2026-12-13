# VIOLATION on purpose: a bucket with no Owner tag, and no default_tags to fill the gap.
# The Conftest rule on the plan must reject it, for the missing tag.
# The Checkov baseline also rejects this file, but for another reason (CKV2_AWS_6, no public
# access block): the baseline has no tag rule. See docs/tool-comparison.md.
# Never apply it.

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "ap-southeast-2"
}

resource "aws_s3_bucket" "untagged" {
  bucket = "violation-untagged-bucket-example"
}
