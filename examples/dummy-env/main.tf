# A complete environment built only from this repository's modules.
# It is used to check the policies (it must pass) and later to measure provisioning time.
# The image below is a placeholder: nothing here has been applied.

terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# No default_tags here on purpose: the Owner tag must come from the modules themselves, so the
# plan check in policies/conftest really tests them.
provider "aws" {
  region = "ap-southeast-2"
}

module "network" {
  source = "../../modules/network"

  name               = "dummy"
  owner              = "platform-team"
  availability_zones = ["ap-southeast-2a", "ap-southeast-2b"]
}

module "api_sg" {
  source = "../../modules/security-group"

  name        = "dummy-api"
  description = "API tasks: HTTPS in from the internet, HTTPS and the database out"
  vpc_id      = module.network.vpc_id
  owner       = "platform-team"

  ingress_rules = [
    {
      description = "HTTPS from the internet"
      from_port   = 443
      to_port     = 443
      cidr_ipv4   = "0.0.0.0/0"
    },
  ]

  egress_rules = [
    {
      description = "HTTPS out, to pull the image and write logs"
      from_port   = 443
      to_port     = 443
      cidr_ipv4   = "0.0.0.0/0"
    },
    {
      description                  = "PostgreSQL to the database"
      from_port                    = 5432
      to_port                      = 5432
      referenced_security_group_id = module.db_sg.id
    },
  ]
}

module "db_sg" {
  source = "../../modules/security-group"

  name        = "dummy-db"
  description = "Database: PostgreSQL from the API tasks only"
  vpc_id      = module.network.vpc_id
  owner       = "platform-team"
}

# The database accepts connections from the API only. This rule is added separately, so the two
# security groups do not depend on each other in a circle.
resource "aws_vpc_security_group_ingress_rule" "db_from_api" {
  security_group_id            = module.db_sg.id
  description                  = "PostgreSQL from the API tasks only"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = module.api_sg.id

  tags = { Owner = "platform-team" }
}

module "database" {
  source = "../../modules/rds-postgres"

  name                   = "dummy-db"
  owner                  = "platform-team"
  subnet_ids             = module.network.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]

  # Throwaway environment only.
  deletion_protection = false
  skip_final_snapshot = true
}

module "artifacts" {
  source = "../../modules/s3-bucket"

  bucket_name   = "dummy-env-artifacts-example"
  owner         = "platform-team"
  force_destroy = true
}

module "api" {
  source = "../../modules/ecs-service"

  name               = "dummy-api"
  owner              = "platform-team"
  image              = "123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/api:1.0.0"
  container_port     = 8000
  subnet_ids         = module.network.public_subnet_ids
  security_group_ids = [module.api_sg.id]
  assign_public_ip   = true
}
