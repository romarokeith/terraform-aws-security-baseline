# ------------------------------------------------------------------------------
# variables.tf
# Input variables for the security baseline. Override values in
# terraform.tfvars (which is gitignored) or via -var on the command line.
# ------------------------------------------------------------------------------

variable "aws_region" {
  type        = string
  description = "AWS region for regional resources (CloudTrail trail home, GuardDuty detector, Security Hub)."
  default     = "us-east-1"
}

variable "name_prefix" {
  type        = string
  description = "Short prefix prepended to all resource names so you can recognize them in the AWS console."
  default     = "secbaseline"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.name_prefix))
    error_message = "name_prefix must be 3-20 lowercase letters, digits, or dashes."
  }
}

variable "iam_password_min_length" {
  type        = number
  description = "Minimum password length for the AWS IAM account password policy."
  default     = 14
}

variable "iam_password_max_age_days" {
  type        = number
  description = "Force password rotation after this many days."
  default     = 90
}

variable "enable_security_hub_standards" {
  type        = bool
  description = "Subscribe Security Hub to the AWS Foundational Security Best Practices standard."
  default     = true
}

variable "enable_guardduty" {
  type        = bool
  description = "Enable GuardDuty. Set false if you hit SubscriptionRequiredException on a new account."
  default     = true
}

variable "enable_security_hub" {
  type        = bool
  description = "Enable Security Hub. Set false if you hit SubscriptionRequiredException on a new account."
  default     = true
}
