variable "name" {
  description = "Name prefix for every resource in the network, for example \"demo\"."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,32}$", var.name))
    error_message = "name must be 1 to 32 characters: lowercase letters, digits and hyphens."
  }
}

variable "owner" {
  description = "Who is responsible for these resources. Written to the Owner tag."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "cidr_block" {
  description = "IPv4 range of the VPC. Must be between /16 and /20 so it can be split into /24 to /28 subnets."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition = (
      can(cidrhost(var.cidr_block, 0))
      && tonumber(split("/", var.cidr_block)[1]) >= 16
      && tonumber(split("/", var.cidr_block)[1]) <= 20
    )
    error_message = "cidr_block must be a valid IPv4 range with a prefix length from /16 to /20."
  }
}

variable "az_count" {
  description = "How many availability zones to spread subnets over (one public and one private subnet per zone)."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "availability_zones" {
  description = "Availability zone names to use, for example [\"ap-southeast-2a\", \"ap-southeast-2b\"]. Null picks the first az_count zones of the region. Naming them makes a plan repeatable and lets it run without access to AWS."
  type        = list(string)
  default     = null

  validation {
    condition     = var.availability_zones == null || length(var.availability_zones) == var.az_count
    error_message = "availability_zones must have exactly az_count entries."
  }
}

variable "tags" {
  description = "Extra tags for every resource. Owner and ManagedBy are always added."
  type        = map(string)
  default     = {}
}
