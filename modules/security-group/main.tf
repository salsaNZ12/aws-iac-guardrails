# A security group whose rules are separate resources, so changing one rule does not replace
# the group. It starts closed: with no rules given, nothing comes in and nothing goes out.

locals {
  tags = merge(var.tags, { Owner = var.owner, ManagedBy = "terraform" })
}

resource "aws_security_group" "this" {
  name_prefix = "${var.name}-"
  description = var.description
  vpc_id      = var.vpc_id

  tags = merge(local.tags, { Name = var.name })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = { for index, rule in var.ingress_rules : tostring(index) => rule }

  security_group_id            = aws_security_group.this.id
  description                  = each.value.description
  ip_protocol                  = each.value.protocol
  from_port                    = each.value.from_port
  to_port                      = each.value.to_port
  cidr_ipv4                    = each.value.cidr_ipv4
  referenced_security_group_id = each.value.referenced_security_group_id

  tags = local.tags
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = { for index, rule in var.egress_rules : tostring(index) => rule }

  security_group_id            = aws_security_group.this.id
  description                  = each.value.description
  ip_protocol                  = each.value.protocol
  from_port                    = each.value.from_port
  to_port                      = each.value.to_port
  cidr_ipv4                    = each.value.cidr_ipv4
  referenced_security_group_id = each.value.referenced_security_group_id

  tags = local.tags
}
