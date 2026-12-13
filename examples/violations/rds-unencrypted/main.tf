# VIOLATION on purpose: a database with no encryption that is reachable from the internet.
# The policy must reject this. Never apply it.

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

resource "aws_db_instance" "plain" {
  identifier        = "violation-unencrypted-db"
  engine            = "postgres"
  instance_class    = "db.t4g.micro"
  allocated_storage = 20

  username                    = "dbadmin"
  manage_master_user_password = true

  storage_encrypted   = false
  publicly_accessible = true
  skip_final_snapshot = true

  tags = { Owner = "nobody" }
}
