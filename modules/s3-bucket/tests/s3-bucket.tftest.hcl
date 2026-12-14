# Tests for the s3-bucket module, with a mocked AWS provider (no AWS account, nothing is created).
# Run them with scripts/test-modules.ps1 or `terraform test` in this folder.
# These tests prove the module's own logic (fixed protections, options, tags, validation).
# The TLS-only bucket policy is built by a data source and is not asserted here.

mock_provider "aws" {}

variables {
  bucket_name = "demo-artifacts-bucket"
  owner       = "platform-team"
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_acls && aws_s3_bucket_public_access_block.this.block_public_policy && aws_s3_bucket_public_access_block.this.ignore_public_acls && aws_s3_bucket_public_access_block.this.restrict_public_buckets
    error_message = "all four public access blocks should be on"
  }

  assert {
    condition     = one(aws_s3_bucket_ownership_controls.this.rule).object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs should be disabled (bucket owner enforced)"
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "objects should be encrypted with S3-managed keys by default"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled == false
    error_message = "the bucket key should be off without a KMS key"
  }

  assert {
    condition     = one(aws_s3_bucket_versioning.this.versioning_configuration).status == "Enabled"
    error_message = "versioning should be on by default"
  }

  assert {
    condition     = one(aws_s3_bucket_lifecycle_configuration.this.rule).id == "abort-incomplete-uploads" && one(one(aws_s3_bucket_lifecycle_configuration.this.rule).abort_incomplete_multipart_upload).days_after_initiation == 7
    error_message = "incomplete uploads should be aborted after 7 days"
  }

  assert {
    condition     = length(aws_s3_bucket_logging.this) == 0
    error_message = "access logging should be off when no target bucket is given"
  }

  assert {
    condition     = aws_s3_bucket.this.bucket == "demo-artifacts-bucket" && aws_s3_bucket.this.force_destroy == false
    error_message = "the bucket should be named as asked and refuse to be force destroyed"
  }

  assert {
    condition     = aws_s3_bucket.this.tags["Owner"] == "platform-team" && aws_s3_bucket.this.tags["ManagedBy"] == "terraform" && aws_s3_bucket.this.tags["Name"] == "demo-artifacts-bucket"
    error_message = "the bucket should carry Owner, ManagedBy and Name tags"
  }
}

run "a_customer_key_switches_to_kms" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:ap-southeast-2:123456789012:key/00000000-0000-0000-0000-000000000000"
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms"
    error_message = "a key should switch the algorithm to aws:kms"
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).kms_master_key_id == "arn:aws:kms:ap-southeast-2:123456789012:key/00000000-0000-0000-0000-000000000000" && one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled == true
    error_message = "the key should be used and the bucket key turned on"
  }
}

run "versioning_can_be_suspended" {
  command = plan

  variables {
    versioning_enabled = false
  }

  assert {
    condition     = one(aws_s3_bucket_versioning.this.versioning_configuration).status == "Suspended"
    error_message = "turning versioning off should give Suspended"
  }
}

run "logging_is_added_when_a_target_is_given" {
  command = plan

  variables {
    logging_target_bucket = "demo-log-bucket"
  }

  assert {
    condition     = length(aws_s3_bucket_logging.this) == 1 && aws_s3_bucket_logging.this[0].target_bucket == "demo-log-bucket" && aws_s3_bucket_logging.this[0].target_prefix == "demo-artifacts-bucket/"
    error_message = "access logs should go to the target bucket under the bucket name"
  }
}

run "force_destroy_is_opt_in" {
  command = plan

  variables {
    force_destroy = true
  }

  assert {
    condition     = aws_s3_bucket.this.force_destroy == true
    error_message = "force_destroy should follow the input"
  }
}

run "extra_tags_cannot_replace_the_owner" {
  command = plan

  variables {
    tags = { Owner = "someone-else", Team = "payments" }
  }

  assert {
    condition     = aws_s3_bucket.this.tags["Owner"] == "platform-team" && aws_s3_bucket.this.tags["Team"] == "payments"
    error_message = "the owner input must win over an Owner tag passed in tags"
  }
}

run "rejects_an_uppercase_name" {
  command = plan

  variables {
    bucket_name = "Demo-Bucket"
  }

  expect_failures = [var.bucket_name]
}

run "rejects_a_name_shorter_than_3_characters" {
  command = plan

  variables {
    bucket_name = "ab"
  }

  expect_failures = [var.bucket_name]
}

run "rejects_a_name_ending_with_a_hyphen" {
  command = plan

  variables {
    bucket_name = "demo-bucket-"
  }

  expect_failures = [var.bucket_name]
}

run "rejects_a_name_with_an_underscore" {
  command = plan

  variables {
    bucket_name = "demo_bucket"
  }

  expect_failures = [var.bucket_name]
}

run "rejects_a_blank_owner" {
  command = plan

  variables {
    owner = "   "
  }

  expect_failures = [var.owner]
}
