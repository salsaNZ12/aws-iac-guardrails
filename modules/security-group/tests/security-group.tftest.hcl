# Tests for the security-group module, with a mocked AWS provider (no AWS account, nothing is created).
# Run them with scripts/test-modules.ps1 or `terraform test` in this folder.
# These tests prove the module's own logic (closed by default, rule shapes, tags, validation).

mock_provider "aws" {}

variables {
  name        = "demo"
  description = "Test group"
  vpc_id      = "vpc-0123456789abcdef0"
  owner       = "platform-team"
}

run "starts_closed" {
  command = plan

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 0 && length(aws_vpc_security_group_egress_rule.this) == 0
    error_message = "with no rules given, nothing should come in or go out"
  }

  assert {
    condition     = aws_security_group.this.name_prefix == "demo-" && aws_security_group.this.description == "Test group" && aws_security_group.this.vpc_id == "vpc-0123456789abcdef0"
    error_message = "name prefix, description and VPC should come from the inputs"
  }

  assert {
    condition     = aws_security_group.this.tags["Owner"] == "platform-team" && aws_security_group.this.tags["ManagedBy"] == "terraform" && aws_security_group.this.tags["Name"] == "demo"
    error_message = "the group should carry Owner, ManagedBy and Name tags"
  }
}

run "https_from_the_internet_is_allowed" {
  command = plan

  variables {
    ingress_rules = [{ description = "HTTPS from the internet", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }]
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 1 && length(aws_vpc_security_group_egress_rule.this) == 0
    error_message = "expected exactly one inbound rule and no outbound rule"
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["0"].ip_protocol == "tcp" && aws_vpc_security_group_ingress_rule.this["0"].from_port == 443 && aws_vpc_security_group_ingress_rule.this["0"].to_port == 443 && aws_vpc_security_group_ingress_rule.this["0"].cidr_ipv4 == "0.0.0.0/0"
    error_message = "the rule should open TCP 443 to 0.0.0.0/0"
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["0"].tags["Owner"] == "platform-team"
    error_message = "each rule should carry the Owner tag"
  }
}

run "http_from_the_internet_is_allowed" {
  command = plan

  variables {
    ingress_rules = [{ description = "HTTP from the internet", from_port = 80, to_port = 80, cidr_ipv4 = "0.0.0.0/0" }]
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 1
    error_message = "port 80 is one of the two ports allowed to the internet"
  }
}

run "a_rule_can_point_at_another_security_group" {
  command = plan

  variables {
    ingress_rules = [{ description = "From the API", from_port = 5432, to_port = 5432, referenced_security_group_id = "sg-0123456789abcdef0" }]
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["0"].cidr_ipv4 == null && aws_vpc_security_group_ingress_rule.this["0"].referenced_security_group_id == "sg-0123456789abcdef0"
    error_message = "the rule should use the group as its source and have no CIDR"
  }
}

run "a_private_range_may_use_any_port" {
  command = plan

  variables {
    ingress_rules = [{ description = "Everything inside the VPC", from_port = 0, to_port = 65535, cidr_ipv4 = "10.0.0.0/16" }]
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 1
    error_message = "a private range is not limited to ports 80 and 443"
  }
}

run "all_traffic_protocol_needs_no_ports" {
  command = plan

  variables {
    ingress_rules = [{ description = "Everything inside the VPC", protocol = "-1", cidr_ipv4 = "10.0.0.0/16" }]
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["0"].ip_protocol == "-1" && aws_vpc_security_group_ingress_rule.this["0"].from_port == null && aws_vpc_security_group_ingress_rule.this["0"].to_port == null
    error_message = "protocol -1 should be accepted without ports"
  }
}

run "rules_are_separate_resources_keyed_by_position" {
  command = plan

  variables {
    ingress_rules = [{ description = "HTTPS from the internet", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }, { description = "From the API", from_port = 8080, to_port = 8080, cidr_ipv4 = "10.0.0.0/16" }]
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 2 && aws_vpc_security_group_ingress_rule.this["1"].from_port == 8080
    error_message = "two rules should give two separate resources, keyed 0 and 1"
  }
}

run "an_outbound_rule_is_added" {
  command = plan

  variables {
    egress_rules = [{ description = "HTTPS out", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }]
  }

  assert {
    condition     = length(aws_vpc_security_group_egress_rule.this) == 1 && length(aws_vpc_security_group_ingress_rule.this) == 0 && aws_vpc_security_group_egress_rule.this["0"].tags["Owner"] == "platform-team"
    error_message = "expected one outbound rule with the Owner tag and no inbound rule"
  }
}

run "extra_tags_cannot_replace_the_owner" {
  command = plan

  variables {
    tags = { Owner = "someone-else", Team = "payments" }
  }

  assert {
    condition     = aws_security_group.this.tags["Owner"] == "platform-team" && aws_security_group.this.tags["Team"] == "payments"
    error_message = "the owner input must win over an Owner tag passed in tags"
  }
}

run "rejects_ssh_open_to_the_internet" {
  command = plan

  variables {
    ingress_rules = [{ description = "SSH", from_port = 22, to_port = 22, cidr_ipv4 = "0.0.0.0/0" }]
  }

  expect_failures = [var.ingress_rules]
}

run "rejects_a_port_range_open_to_the_internet" {
  command = plan

  variables {
    ingress_rules = [{ description = "Web", from_port = 80, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }]
  }

  expect_failures = [var.ingress_rules]
}

run "rejects_all_traffic_open_to_the_internet" {
  command = plan

  variables {
    ingress_rules = [{ description = "Everything", protocol = "-1", cidr_ipv4 = "0.0.0.0/0" }]
  }

  expect_failures = [var.ingress_rules]
}

run "rejects_an_inbound_rule_with_no_source" {
  command = plan

  variables {
    ingress_rules = [{ description = "Nowhere", from_port = 443, to_port = 443 }]
  }

  expect_failures = [var.ingress_rules]
}

run "rejects_an_inbound_rule_with_two_sources" {
  command = plan

  variables {
    ingress_rules = [{ description = "Both", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", referenced_security_group_id = "sg-0123456789abcdef0" }]
  }

  expect_failures = [var.ingress_rules]
}

run "rejects_a_tcp_inbound_rule_without_ports" {
  command = plan

  variables {
    ingress_rules = [{ description = "No ports", cidr_ipv4 = "10.0.0.0/16" }]
  }

  expect_failures = [var.ingress_rules]
}

run "rejects_an_outbound_rule_with_no_destination" {
  command = plan

  variables {
    egress_rules = [{ description = "Nowhere", from_port = 443, to_port = 443 }]
  }

  expect_failures = [var.egress_rules]
}

run "rejects_an_outbound_rule_with_two_destinations" {
  command = plan

  variables {
    egress_rules = [{ description = "Both", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", referenced_security_group_id = "sg-0123456789abcdef0" }]
  }

  expect_failures = [var.egress_rules]
}

run "rejects_a_tcp_outbound_rule_without_ports" {
  command = plan

  variables {
    egress_rules = [{ description = "No ports", cidr_ipv4 = "10.0.0.0/16" }]
  }

  expect_failures = [var.egress_rules]
}

run "rejects_an_uppercase_name" {
  command = plan

  variables {
    name = "Demo"
  }

  expect_failures = [var.name]
}

run "rejects_a_blank_description" {
  command = plan

  variables {
    description = "  "
  }

  expect_failures = [var.description]
}

run "rejects_a_blank_owner" {
  command = plan

  variables {
    owner = "   "
  }

  expect_failures = [var.owner]
}
