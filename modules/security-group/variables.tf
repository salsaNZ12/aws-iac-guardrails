variable "name" {
  description = "Name of the security group, for example \"demo-api\"."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,32}$", var.name))
    error_message = "name must be 1 to 32 characters: lowercase letters, digits and hyphens."
  }
}

variable "description" {
  description = "What this security group is for. Required, and it cannot be changed later without replacing the group."
  type        = string

  validation {
    condition     = length(trimspace(var.description)) > 0
    error_message = "description must not be empty."
  }
}

variable "vpc_id" {
  description = "ID of the VPC that will contain the security group."
  type        = string
}

variable "owner" {
  description = "Who is responsible for this security group. Written to the Owner tag."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "ingress_rules" {
  description = <<-EOT
    Inbound rules. Each rule needs a description and exactly one source: cidr_ipv4 or
    referenced_security_group_id. Ports are required unless protocol is "-1" (all traffic).
    The default is no inbound traffic at all.
  EOT
  type = list(object({
    description                  = string
    protocol                     = optional(string, "tcp")
    from_port                    = optional(number)
    to_port                      = optional(number)
    cidr_ipv4                    = optional(string)
    referenced_security_group_id = optional(string)
  }))
  default = []

  validation {
    condition = alltrue([
      for rule in var.ingress_rules :
      (rule.cidr_ipv4 != null) != (rule.referenced_security_group_id != null)
    ])
    error_message = "Each ingress rule needs exactly one source: cidr_ipv4 or referenced_security_group_id."
  }

  validation {
    condition = alltrue([
      for rule in var.ingress_rules :
      rule.protocol == "-1" || (rule.from_port != null && rule.to_port != null)
    ])
    error_message = "Each ingress rule needs from_port and to_port unless protocol is \"-1\"."
  }

  validation {
    condition = alltrue([
      for rule in var.ingress_rules :
      rule.cidr_ipv4 != "0.0.0.0/0" || (
        rule.from_port == rule.to_port && try(contains([80, 443], rule.from_port), false)
      )
    ])
    error_message = "Opening a port to 0.0.0.0/0 is only allowed for a single port, 80 or 443."
  }
}

variable "egress_rules" {
  description = <<-EOT
    Outbound rules, in the same shape as ingress_rules. The default is no outbound traffic at all,
    so add the rules the workload really needs.
  EOT
  type = list(object({
    description                  = string
    protocol                     = optional(string, "tcp")
    from_port                    = optional(number)
    to_port                      = optional(number)
    cidr_ipv4                    = optional(string)
    referenced_security_group_id = optional(string)
  }))
  default = []

  validation {
    condition = alltrue([
      for rule in var.egress_rules :
      (rule.cidr_ipv4 != null) != (rule.referenced_security_group_id != null)
    ])
    error_message = "Each egress rule needs exactly one destination: cidr_ipv4 or referenced_security_group_id."
  }

  validation {
    condition = alltrue([
      for rule in var.egress_rules :
      rule.protocol == "-1" || (rule.from_port != null && rule.to_port != null)
    ])
    error_message = "Each egress rule needs from_port and to_port unless protocol is \"-1\"."
  }
}

variable "tags" {
  description = "Extra tags. Owner and ManagedBy are always added."
  type        = map(string)
  default     = {}
}
