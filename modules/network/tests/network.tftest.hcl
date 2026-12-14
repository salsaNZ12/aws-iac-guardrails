# Tests for the network module. They use a mocked AWS provider: no AWS account, no credentials,
# nothing is created. Run them with scripts/test-modules.ps1 or `terraform test` in this folder.
# These tests prove the module's own logic (inputs, ranges, tags, validation), not that AWS accepts it.

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["ap-southeast-2a", "ap-southeast-2b", "ap-southeast-2c"]
    }
  }
}

variables {
  name               = "demo"
  owner              = "platform-team"
  availability_zones = ["ap-southeast-2a", "ap-southeast-2b"]
}

run "default_layout" {
  command = plan

  assert {
    condition     = length(aws_subnet.public) == 2 && length(aws_subnet.private) == 2
    error_message = "expected two public and two private subnets"
  }

  assert {
    condition     = [for s in aws_subnet.public : s.cidr_block] == ["10.0.0.0/24", "10.0.1.0/24"]
    error_message = "public subnets should be 10.0.0.0/24 and 10.0.1.0/24"
  }

  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.0.10.0/24", "10.0.11.0/24"]
    error_message = "private subnets should be 10.0.10.0/24 and 10.0.11.0/24"
  }

  assert {
    condition     = length(distinct([for s in concat(aws_subnet.public, aws_subnet.private) : s.cidr_block])) == 4
    error_message = "subnet ranges must not overlap"
  }

  assert {
    condition     = aws_subnet.public[0].availability_zone == "ap-southeast-2a" && aws_subnet.public[1].availability_zone == "ap-southeast-2b"
    error_message = "public subnets should use the named zones, one each"
  }

  assert {
    condition     = aws_subnet.private[0].availability_zone == "ap-southeast-2a" && aws_subnet.private[1].availability_zone == "ap-southeast-2b"
    error_message = "private subnets should use the named zones, one each"
  }

  assert {
    condition     = alltrue([for s in concat(aws_subnet.public, aws_subnet.private) : s.map_public_ip_on_launch == false])
    error_message = "no subnet may hand out public IP addresses by itself"
  }

  assert {
    condition     = aws_vpc.this.cidr_block == "10.0.0.0/16"
    error_message = "the default range should be 10.0.0.0/16"
  }

  assert {
    condition     = aws_vpc.this.enable_dns_support == true && aws_vpc.this.enable_dns_hostnames == true
    error_message = "DNS support and DNS host names should be on"
  }

  assert {
    condition     = aws_vpc.this.tags["Name"] == "demo-vpc"
    error_message = "the VPC should be named demo-vpc"
  }
}

run "every_resource_carries_the_owner_tag" {
  command = plan

  assert {
    condition     = alltrue([for s in concat(aws_subnet.public, aws_subnet.private) : s.tags["Owner"] == "platform-team" && s.tags["ManagedBy"] == "terraform"])
    error_message = "every subnet needs Owner and ManagedBy tags"
  }

  assert {
    condition     = alltrue([for t in [aws_vpc.this.tags, aws_default_security_group.this.tags, aws_internet_gateway.this.tags, aws_route_table.public.tags, aws_route_table.private.tags] : t["Owner"] == "platform-team"])
    error_message = "the VPC, default security group, internet gateway and route tables need the Owner tag"
  }
}

run "extra_tags_cannot_replace_the_owner" {
  command = plan

  variables {
    tags = { Owner = "someone-else", Team = "payments" }
  }

  assert {
    condition     = aws_vpc.this.tags["Owner"] == "platform-team"
    error_message = "the owner input must win over an Owner tag passed in tags"
  }

  assert {
    condition     = aws_vpc.this.tags["Team"] == "payments" && aws_vpc.this.tags["ManagedBy"] == "terraform"
    error_message = "extra tags should be kept and ManagedBy should stay"
  }
}

run "three_zones" {
  command = plan

  variables {
    az_count           = 3
    availability_zones = ["ap-southeast-2a", "ap-southeast-2b", "ap-southeast-2c"]
  }

  assert {
    condition     = length(aws_subnet.public) == 3 && length(aws_subnet.private) == 3
    error_message = "expected three public and three private subnets"
  }

  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.0.10.0/24", "10.0.11.0/24", "10.0.12.0/24"]
    error_message = "private subnets should follow on from 10.0.10.0/24"
  }

  assert {
    condition     = length(aws_route_table_association.public) == 3 && length(aws_route_table_association.private) == 3
    error_message = "every subnet should have a route table association"
  }
}

run "smallest_allowed_range_is_split_into_28s" {
  command = plan

  variables {
    cidr_block = "10.1.0.0/20"
  }

  assert {
    condition     = [for s in aws_subnet.public : s.cidr_block] == ["10.1.0.0/28", "10.1.0.16/28"]
    error_message = "a /20 should be split into /28 subnets"
  }

  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.1.0.160/28", "10.1.0.176/28"]
    error_message = "private subnets should start at offset 10"
  }
}

run "zones_come_from_the_region_when_not_named" {
  command = apply

  variables {
    availability_zones = null
  }

  assert {
    condition     = aws_subnet.public[0].availability_zone == "ap-southeast-2a" && aws_subnet.public[1].availability_zone == "ap-southeast-2b"
    error_message = "public subnets should use the first two zones of the region"
  }

  assert {
    condition     = aws_subnet.private[0].availability_zone == "ap-southeast-2a" && aws_subnet.private[1].availability_zone == "ap-southeast-2b"
    error_message = "private subnets should use the first two zones of the region"
  }
}

run "rejects_an_uppercase_name" {
  command = plan

  variables {
    name = "Demo"
  }

  expect_failures = [var.name]
}

run "rejects_a_name_longer_than_32_characters" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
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

run "rejects_a_range_smaller_than_a_20" {
  command = plan

  variables {
    cidr_block = "10.0.0.0/24"
  }

  expect_failures = [var.cidr_block]
}

run "rejects_a_range_larger_than_a_16" {
  command = plan

  variables {
    cidr_block = "10.0.0.0/15"
  }

  expect_failures = [var.cidr_block]
}

run "rejects_one_zone" {
  command = plan

  variables {
    az_count           = 1
    availability_zones = ["ap-southeast-2a"]
  }

  expect_failures = [var.az_count]
}

run "rejects_four_zones" {
  command = plan

  variables {
    az_count           = 4
    availability_zones = ["ap-southeast-2a", "ap-southeast-2b", "ap-southeast-2c", "ap-southeast-2d"]
  }

  expect_failures = [var.az_count]
}

run "rejects_a_zone_list_that_does_not_match_az_count" {
  command = plan

  variables {
    availability_zones = ["ap-southeast-2a", "ap-southeast-2b", "ap-southeast-2c"]
  }

  expect_failures = [var.availability_zones]
}
