variable "bucket_name" {
  description = "Globally unique bucket name, 3 to 63 characters: lowercase letters, digits and hyphens."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must be 3 to 63 characters: lowercase letters, digits and hyphens, starting and ending with a letter or digit."
  }
}

variable "owner" {
  description = "Who is responsible for this bucket. Written to the Owner tag."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "versioning_enabled" {
  description = "Keep old versions of objects."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "Customer-managed KMS key for encryption. Null uses S3-managed keys (AES-256). Encryption is always on."
  type        = string
  default     = null
}

variable "logging_target_bucket" {
  description = "Bucket that receives access logs. Null turns access logging off."
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Allow deleting the bucket while it still has objects. Turn on only for throwaway environments."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Extra tags. Owner and ManagedBy are always added."
  type        = map(string)
  default     = {}
}
