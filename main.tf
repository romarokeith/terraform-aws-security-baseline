# ==============================================================================
# main.tf
# AWS account-level security baseline.
#
# What this stands up (all in one apply):
#   1. CloudTrail (multi-region) → S3 bucket (private, versioned, encrypted)
#   2. Account-level S3 Public Access Block
#   3. IAM account password policy
#   4. GuardDuty detector
#   5. AWS Config (recorder + delivery channel + S3 bucket)
#   6. Security Hub + AWS Foundational Security Best Practices standard
#
# Mapping to common compliance controls is documented in README.md.
# ==============================================================================

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "security-baseline"
      ManagedBy = "terraform"
      Owner     = "romaro-keith-homelab"
    }
  }
}

# Discover the account ID and region we are running against. We use these in
# bucket names and IAM policy conditions so the configuration is portable.
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# S3 bucket names are GLOBALLY unique. A random suffix avoids collisions if
# you tear this down and re-apply (deleted bucket names are reserved for hours).
resource "random_id" "suffix" {
  byte_length = 4
}

# ------------------------------------------------------------------------------
# 1. CloudTrail — records every AWS API call across all regions.
#    This is the single most important detective control in an AWS account.
# ------------------------------------------------------------------------------

resource "aws_s3_bucket" "trail" {
  bucket        = "${var.name_prefix}-cloudtrail-${data.aws_caller_identity.current.account_id}-${random_id.suffix.hex}"
  force_destroy = true # easier teardown for a lab; do NOT use force_destroy in prod
}

resource "aws_s3_bucket_public_access_block" "trail" {
  bucket                  = aws_s3_bucket.trail.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "trail" {
  bucket = aws_s3_bucket.trail.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "trail" {
  bucket = aws_s3_bucket.trail.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Bucket policy that lets CloudTrail (and only CloudTrail, only this trail)
# write logs into our bucket.
data "aws_iam_policy_document" "trail_bucket_policy" {
  statement {
    sid     = "AWSCloudTrailAclCheck"
    actions = ["s3:GetBucketAcl"]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    resources = [aws_s3_bucket.trail.arn]
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = ["arn:aws:cloudtrail:${var.aws_region}:${data.aws_caller_identity.current.account_id}:trail/${var.name_prefix}-trail"]
    }
  }
  statement {
    sid     = "AWSCloudTrailWrite"
    actions = ["s3:PutObject"]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    resources = ["${aws_s3_bucket.trail.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = ["arn:aws:cloudtrail:${var.aws_region}:${data.aws_caller_identity.current.account_id}:trail/${var.name_prefix}-trail"]
    }
  }
}

resource "aws_s3_bucket_policy" "trail" {
  bucket = aws_s3_bucket.trail.id
  policy = data.aws_iam_policy_document.trail_bucket_policy.json
}

resource "aws_cloudtrail" "trail" {
  name                          = "${var.name_prefix}-trail"
  s3_bucket_name                = aws_s3_bucket.trail.id
  is_multi_region_trail         = true # capture API calls in every region
  include_global_service_events = true # IAM, STS, etc. (global services)
  enable_log_file_validation    = true # tamper detection (digest files)

  depends_on = [aws_s3_bucket_policy.trail]
}

# ------------------------------------------------------------------------------
# 2. Account-level S3 Public Access Block
#    Belt-and-suspenders. Even if a future bucket has a permissive ACL/policy,
#    these account-level settings override and keep buckets private.
# ------------------------------------------------------------------------------

resource "aws_s3_account_public_access_block" "account" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ------------------------------------------------------------------------------
# 3. IAM Account Password Policy
#    Sets minimums for human IAM users. Does NOT affect IAM Identity Center
#    (formerly SSO) users, which use their own policy.
# ------------------------------------------------------------------------------

resource "aws_iam_account_password_policy" "this" {
  minimum_password_length        = var.iam_password_min_length
  require_symbols                = true
  require_numbers                = true
  require_uppercase_characters   = true
  require_lowercase_characters   = true
  allow_users_to_change_password = true
  max_password_age               = var.iam_password_max_age_days
  password_reuse_prevention      = 24
}

# ------------------------------------------------------------------------------
# 4. GuardDuty — AWS managed threat detection.
#    Continuously analyzes CloudTrail, VPC Flow Logs, and DNS logs for
#    suspicious activity (cryptomining, recon, credential exfiltration, etc.).
# ------------------------------------------------------------------------------

resource "aws_guardduty_detector" "this" {
  count                        = var.enable_guardduty ? 1 : 0
  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"
}

# ------------------------------------------------------------------------------
# 5. AWS Config — records every config change to every supported resource.
#    Pairs naturally with Security Hub (Security Hub uses Config under the hood
#    for many of its checks).
# ------------------------------------------------------------------------------

resource "aws_iam_role" "config" {
  name = "${var.name_prefix}-config-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "config.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "config_managed" {
  role       = aws_iam_role.config.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_s3_bucket" "config" {
  bucket        = "${var.name_prefix}-config-${data.aws_caller_identity.current.account_id}-${random_id.suffix.hex}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "config" {
  bucket                  = aws_s3_bucket.config.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_iam_policy_document" "config_bucket_policy" {
  statement {
    sid     = "AWSConfigBucketPermissionsCheck"
    actions = ["s3:GetBucketAcl"]
    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }
    resources = [aws_s3_bucket.config.arn]
  }
  statement {
    sid     = "AWSConfigBucketExistenceCheck"
    actions = ["s3:ListBucket"]
    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }
    resources = [aws_s3_bucket.config.arn]
  }
  statement {
    sid     = "AWSConfigBucketDelivery"
    actions = ["s3:PutObject"]
    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }
    resources = ["${aws_s3_bucket.config.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/Config/*"]
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
  }
}

resource "aws_s3_bucket_policy" "config" {
  bucket = aws_s3_bucket.config.id
  policy = data.aws_iam_policy_document.config_bucket_policy.json
}

resource "aws_config_configuration_recorder" "this" {
  name     = "${var.name_prefix}-recorder"
  role_arn = aws_iam_role.config.arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
}

resource "aws_config_delivery_channel" "this" {
  name           = "${var.name_prefix}-channel"
  s3_bucket_name = aws_s3_bucket.config.bucket
  depends_on = [
    aws_config_configuration_recorder.this,
    aws_s3_bucket_policy.config,
  ]
}

resource "aws_config_configuration_recorder_status" "this" {
  name       = aws_config_configuration_recorder.this.name
  is_enabled = true
  depends_on = [aws_config_delivery_channel.this]
}

# ------------------------------------------------------------------------------
# 6. Security Hub — central console for security posture.
#    Subscribing to AWS Foundational Security Best Practices (FSBP) gives you
#    ~200 automated checks against your account configuration.
# ------------------------------------------------------------------------------

resource "aws_securityhub_account" "this" {
  count = var.enable_security_hub ? 1 : 0
}

resource "aws_securityhub_standards_subscription" "fsbp" {
  count         = var.enable_security_hub && var.enable_security_hub_standards ? 1 : 0
  standards_arn = "arn:aws:securityhub:${var.aws_region}::standards/aws-foundational-security-best-practices/v/1.0.0"
  depends_on    = [aws_securityhub_account.this]
}
