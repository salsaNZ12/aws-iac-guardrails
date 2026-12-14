# Tests for the rds-postgres module, with a mocked AWS provider (no AWS account, nothing is created).
# Run them with scripts/test-modules.ps1 or `terraform test` in this folder.
# These tests prove the module's own logic (encrypted, private, managed password, options, tags, validation).

mock_provider "aws" {}

variables {
  name                   = "demo-db"
  owner                  = "platform-team"
  subnet_ids             = ["subnet-aaaa1111", "subnet-bbbb2222"]
  vpc_security_group_ids = ["sg-0123456789abcdef0"]
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_db_instance.this.engine == "postgres" && aws_db_instance.this.engine_version == "16" && aws_db_instance.this.instance_class == "db.t4g.micro"
    error_message = "expected PostgreSQL 16 on db.t4g.micro by default"
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted == true
    error_message = "storage should be encrypted"
  }

  assert {
    condition     = aws_db_instance.this.publicly_accessible == false
    error_message = "the database should never be public"
  }

  assert {
    condition     = aws_db_instance.this.manage_master_user_password == true && aws_db_instance.this.password == null
    error_message = "the password should be managed by RDS, with none in the code"
  }

  assert {
    condition     = aws_db_instance.this.username == "dbadmin" && aws_db_instance.this.db_name == "app"
    error_message = "default user and database names"
  }

  assert {
    condition     = aws_db_instance.this.backup_retention_period == 7 && aws_db_instance.this.copy_tags_to_snapshot == true
    error_message = "backups for 7 days, and tags copied to snapshots"
  }

  assert {
    condition     = aws_db_instance.this.deletion_protection == true && aws_db_instance.this.skip_final_snapshot == false
    error_message = "deletion protection on and a final snapshot by default"
  }

  assert {
    condition     = aws_db_instance.this.final_snapshot_identifier == "demo-db-final"
    error_message = "the final snapshot should be named after the database"
  }

  assert {
    condition     = aws_db_instance.this.multi_az == false && aws_db_instance.this.apply_immediately == false
    error_message = "single zone and no immediate apply by default"
  }

  assert {
    condition     = aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.allocated_storage == 20
    error_message = "20 GiB of gp3 storage by default"
  }

  assert {
    condition     = aws_db_instance.this.iam_database_authentication_enabled == true && aws_db_instance.this.auto_minor_version_upgrade == true
    error_message = "IAM authentication and minor upgrades should be on"
  }

  assert {
    condition     = contains(aws_db_instance.this.enabled_cloudwatch_logs_exports, "postgresql") && contains(aws_db_instance.this.enabled_cloudwatch_logs_exports, "upgrade")
    error_message = "PostgreSQL and upgrade logs should go to CloudWatch"
  }

  assert {
    condition     = aws_db_instance.this.db_subnet_group_name == "demo-db" && length(aws_db_subnet_group.this.subnet_ids) == 2
    error_message = "the database should use a subnet group of its own with two subnets"
  }

  assert {
    condition     = aws_db_instance.this.tags["Owner"] == "platform-team" && aws_db_instance.this.tags["ManagedBy"] == "terraform" && aws_db_instance.this.tags["Name"] == "demo-db"
    error_message = "the database should carry Owner, ManagedBy and Name tags"
  }

  assert {
    condition     = aws_db_subnet_group.this.tags["Owner"] == "platform-team"
    error_message = "the subnet group should carry the Owner tag"
  }
}

run "a_customer_key_is_used_and_encryption_stays_on" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:ap-southeast-2:123456789012:key/00000000-0000-0000-0000-000000000000"
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted == true && aws_db_instance.this.kms_key_id == "arn:aws:kms:ap-southeast-2:123456789012:key/00000000-0000-0000-0000-000000000000"
    error_message = "the key should be used and encryption should stay on"
  }
}

run "a_throwaway_database_can_be_deleted" {
  command = plan

  variables {
    deletion_protection = false
    skip_final_snapshot = true
  }

  assert {
    condition     = aws_db_instance.this.deletion_protection == false && aws_db_instance.this.skip_final_snapshot == true && aws_db_instance.this.final_snapshot_identifier == null
    error_message = "with the snapshot skipped there should be no final snapshot name"
  }
}

run "multi_az_and_sizes_follow_the_inputs" {
  command = plan

  variables {
    multi_az                = true
    allocated_storage       = 50
    instance_class          = "db.t4g.small"
    backup_retention_period = 35
  }

  assert {
    condition     = aws_db_instance.this.multi_az == true && aws_db_instance.this.allocated_storage == 50 && aws_db_instance.this.instance_class == "db.t4g.small" && aws_db_instance.this.backup_retention_period == 35
    error_message = "the inputs should reach the instance"
  }
}

run "extra_tags_cannot_replace_the_owner" {
  command = plan

  variables {
    tags = { Owner = "someone-else", Team = "payments" }
  }

  assert {
    condition     = aws_db_instance.this.tags["Owner"] == "platform-team" && aws_db_instance.this.tags["Team"] == "payments"
    error_message = "the owner input must win over an Owner tag passed in tags"
  }
}

run "rejects_a_name_that_starts_with_a_digit" {
  command = plan

  variables {
    name = "1db"
  }

  expect_failures = [var.name]
}

run "rejects_an_uppercase_name" {
  command = plan

  variables {
    name = "Demo-db"
  }

  expect_failures = [var.name]
}

run "rejects_a_blank_owner" {
  command = plan

  variables {
    owner = "   "
  }

  expect_failures = [var.owner]
}

run "rejects_a_single_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-aaaa1111"]
  }

  expect_failures = [var.subnet_ids]
}

run "rejects_no_security_group" {
  command = plan

  variables {
    vpc_security_group_ids = []
  }

  expect_failures = [var.vpc_security_group_ids]
}

run "rejects_zero_days_of_backups" {
  command = plan

  variables {
    backup_retention_period = 0
  }

  expect_failures = [var.backup_retention_period]
}

run "rejects_more_than_35_days_of_backups" {
  command = plan

  variables {
    backup_retention_period = 36
  }

  expect_failures = [var.backup_retention_period]
}
