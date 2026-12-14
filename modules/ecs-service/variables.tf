variable "name" {
  description = "Name of the cluster, task and service, for example \"demo-api\"."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,32}$", var.name))
    error_message = "name must be 1 to 32 characters: lowercase letters, digits and hyphens."
  }
}

variable "owner" {
  description = "Who is responsible for this service. Written to the Owner tag."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "image" {
  description = "Container image including a specific tag or a digest, for example \"123456789012.dkr.ecr.ap-southeast-2.amazonaws.com/app:1.0.0\"."
  type        = string

  validation {
    condition     = !endswith(var.image, ":latest")
    error_message = "Do not deploy the \"latest\" tag. Use a specific tag so a deployment can be repeated."
  }

  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.image)) || can(regex("^([^/@]+/)*[^/@:]+:[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$", var.image))
    error_message = "The image needs a specific tag (for example \":1.0.0\") or a digest (\"@sha256:...\"). An image with no tag is pulled as \"latest\"."
  }
}

variable "container_port" {
  description = "Port the container listens on."
  type        = number
}

variable "subnet_ids" {
  description = "Subnets for the tasks."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 1
    error_message = "Give at least one subnet ID."
  }
}

variable "security_group_ids" {
  description = "Security groups for the tasks. Allow the container port from the load balancer only."
  type        = list(string)

  validation {
    condition     = length(var.security_group_ids) >= 1
    error_message = "Give at least one security group ID."
  }
}

variable "assign_public_ip" {
  description = "Give each task a public IP. Without a NAT gateway or VPC endpoints, tasks in public subnets need this to pull the image."
  type        = bool
  default     = false
}

variable "target_group_arn" {
  description = "Load balancer target group to register the tasks with. Null means no load balancer."
  type        = string
  default     = null
}

variable "health_check_grace_period_seconds" {
  description = "Seconds to ignore failing load balancer health checks after a task starts. Used only with target_group_arn."
  type        = number
  default     = 60
}

variable "desired_count" {
  description = "How many tasks to run."
  type        = number
  default     = 1
}

variable "cpu" {
  description = "Task CPU units (256, 512, 1024, ...). Must be a valid Fargate pair with memory."
  type        = number
  default     = 256
}

variable "memory" {
  description = "Task memory in MiB. Must be a valid Fargate pair with cpu."
  type        = number
  default     = 512
}

variable "cpu_architecture" {
  description = "CPU architecture of the image."
  type        = string
  default     = "X86_64"

  validation {
    condition     = contains(["X86_64", "ARM64"], var.cpu_architecture)
    error_message = "cpu_architecture must be X86_64 or ARM64."
  }
}

variable "read_only_root_filesystem" {
  description = "Mount the container's root filesystem read-only. Turn off only if the image must write to it."
  type        = bool
  default     = true
}

variable "environment" {
  description = "Plain environment variables. Never put secrets here."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Secrets as a map of environment variable name to the ARN of an AWS Secrets Manager secret or SSM parameter."
  type        = map(string)
  default     = {}
}

variable "log_retention_days" {
  description = "Days to keep container logs."
  type        = number
  default     = 30
}

variable "container_insights" {
  description = "Turn on CloudWatch Container Insights for the cluster. Adds CloudWatch cost."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Extra tags. Owner and ManagedBy are always added."
  type        = map(string)
  default     = {}
}
