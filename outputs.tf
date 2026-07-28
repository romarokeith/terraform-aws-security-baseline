# ------------------------------------------------------------------------------
# outputs.tf
# Values printed after `terraform apply`. Useful for verification scripts and
# for chaining outputs into other Terraform projects later.
# ------------------------------------------------------------------------------

output "account_id" {
  value       = data.aws_caller_identity.current.account_id
  description = "AWS account ID this baseline was applied to."
}

output "cloudtrail_name" {
  value       = aws_cloudtrail.trail.name
  description = "Name of the multi-region CloudTrail trail."
}

output "cloudtrail_s3_bucket" {
  value       = aws_s3_bucket.trail.bucket
  description = "S3 bucket holding CloudTrail log files."
}

output "config_recorder_name" {
  value       = aws_config_configuration_recorder.this.name
  description = "Name of the AWS Config configuration recorder."
}

output "config_s3_bucket" {
  value       = aws_s3_bucket.config.bucket
  description = "S3 bucket holding AWS Config snapshots and history."
}

output "guardduty_detector_id" {
  value       = var.enable_guardduty ? aws_guardduty_detector.this[0].id : "(not enabled)"
  description = "GuardDuty detector ID for this region."
}

output "security_hub_enabled" {
  value       = var.enable_security_hub ? aws_securityhub_account.this[0].id : "(not enabled)"
  description = "Confirms Security Hub is enabled in this region."
}