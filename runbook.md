# Runbook — exact commands

This is the cheat-sheet. For the why behind each step, see LEARN.md.

## One-time setup

Configure AWS CLI with the IAM admin user you created (NOT root):

```bash
aws configure
# AWS Access Key ID:     <paste from IAM console>
# AWS Secret Access Key: <paste from IAM console>
# Default region name:   us-east-1
# Default output format: json
```

Verify the CLI works and shows YOUR account:

```bash
aws sts get-caller-identity
```

## Per-deployment

```bash
cd terraform-aws-security-baseline

# 1. Copy the example tfvars and edit if you want to change defaults
cp terraform.tfvars.example terraform.tfvars

# 2. Download the AWS provider and initialize the backend
terraform init

# 3. Format and validate before planning
terraform fmt
terraform validate

# 4. Generate a plan and save it
terraform plan -out=baseline.plan

# 5. Apply the saved plan (no surprises — only what you reviewed)
terraform apply baseline.plan
```

## Verify it all worked (CLI checks)

```bash
# CloudTrail is logging
aws cloudtrail get-trail-status --name secbaseline-trail

# GuardDuty detector is enabled
aws guardduty list-detectors

# Config recorder is recording
aws configservice describe-configuration-recorder-status

# Security Hub enabled standards
aws securityhub get-enabled-standards

# IAM password policy is set
aws iam get-account-password-policy

# Account-level S3 PAB is on
aws s3control get-public-access-block --account-id "$(aws sts get-caller-identity --query Account --output text)"
```

## Tear down

```bash
terraform destroy
```

If destroy gets stuck on the S3 buckets (objects inside), empty them first:

```bash
aws s3 rm s3://secbaseline-cloudtrail-<acctid>-<suffix>/ --recursive
aws s3 rm s3://secbaseline-config-<acctid>-<suffix>/ --recursive
terraform destroy
```

## Common errors and fixes

| Error | What it means | Fix |
|---|---|---|
| `AccessDenied` on apply | Your IAM user is missing permissions | Attach the AWS managed `AdministratorAccess` policy to your IAM admin user (lab-only — never in prod) |
| `BucketAlreadyExists` | Someone globally has that name | Re-run; the random suffix should usually save you. If it persists, change `name_prefix`. |
| `InvalidParameter: GuardDutyServiceLinkedRole` | First-time GuardDuty setup race condition | Wait 30 seconds and re-run `terraform apply`. |
| `OperationNotPermitted` on Security Hub destroy | Standards subscription still active | The destroy ordering should handle it; if not, disable in console then re-run destroy. |
| `Bucket cannot be deleted: not empty` | CloudTrail/Config wrote logs | Empty the bucket via the `aws s3 rm` commands above, then destroy. |
