# VIOLATION on purpose: a bucket with no Owner tag, and no default_tags to fill the gap.
# The Checkov baseline cannot see this one. The Conftest rule on the plan must reject it.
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
