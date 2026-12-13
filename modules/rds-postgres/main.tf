# A PostgreSQL database that is encrypted, private and backed up, with no password in the code.
#
# These settings are fixed on purpose and have no input to turn them off:
# - storage_encrypted: always on
# - publicly_accessible: always off
# - the administrator password is created and rotated by RDS in AWS Secrets Manager,
#   so it never appears in the Terraform code or in a variable

locals {
  tags = merge(var.tags, { Owner = var.owner, ManagedBy = "terraform" })
}

resource "aws_db_subnet_group" "this" {
  name       = var.name
  subnet_ids = var.subnet_ids

  tags = merge(local.tags, { Name = var.name })
}

resource "aws_db_instance" "this" {
  identifier = var.name

  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage = var.allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true
  kms_key_id        = var.kms_key_arn

  db_name                     = var.db_name
  username                    = var.master_username
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = var.vpc_security_group_ids
  publicly_accessible    = false
  multi_az               = var.multi_az

  backup_retention_period   = var.backup_retention_period
  copy_tags_to_snapshot     = true
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-final"

  auto_minor_version_upgrade          = true
  iam_database_authentication_enabled = true
  enabled_cloudwatch_logs_exports     = ["postgresql", "upgrade"]
  apply_immediately                   = var.apply_immediately

  tags = merge(local.tags, { Name = var.name })

  lifecycle {
    # AWS resolves a major version such as "16" to a specific minor version.
    # That is not drift. Upgrades are a deliberate change, not an accident.
    ignore_changes = [engine_version]
  }
}
