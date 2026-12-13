# VIOLATION on purpose: SSH open to the whole internet.
# The policy must reject this. Never apply it.

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

resource "aws_security_group" "ssh_open" {
  name        = "violation-ssh-open"
  description = "Violation: SSH open to the whole internet"
  vpc_id      = "vpc-00000000000000000"

  ingress {
    description = "SSH from anywhere"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Owner = "nobody" }
}
