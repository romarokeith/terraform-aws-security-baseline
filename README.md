# AWS Security Baseline (Terraform)

A repeatable, auditable AWS account-level security baseline written in Terraform. Built as a home-lab artifact to demonstrate Infrastructure-as-Code, AWS administration, and compliance-driven hardening.

## What it deploys

| Control | Service | Why it matters |
|---|---|---|
| Account activity logging | CloudTrail (multi-region, log file validation on, encrypted private S3 bucket) | Detective control for *every* AWS API call. The single most important log source in AWS. |
| Storage exposure prevention | Account-level S3 Public Access Block | Belt-and-suspenders against accidental public buckets. |
| Credential hygiene | IAM Account Password Policy (length 14+, complexity, rotation) | Baseline for human IAM users. |
| Threat detection | GuardDuty | Continuously analyzes CloudTrail / VPC Flow / DNS logs for cryptomining, recon, credential theft, etc. |
| Configuration tracking | AWS Config (recorder + delivery channel) | Records every resource change. Backs many Security Hub checks. |
| Posture management | Security Hub + AWS Foundational Security Best Practices | ~200 automated checks against your account; central findings dashboard. |

## Compliance mapping

These are the most relevant control families this baseline supports. Inclusion of the control here does not mean the baseline alone fully satisfies it — it means the baseline produces evidence and enforcement that auditors look for.

| Control area | SOC 2 (TSC 2017) | ISO 27001:2022 | NIST CSF 2.0 |
|---|---|---|---|
| Logging and monitoring | CC7.2, CC7.3 | A.8.15, A.8.16 | DE.CM-01, DE.AE-03 |
| Access control / IAM | CC6.1, CC6.2, CC6.3 | A.5.15, A.5.17, A.5.18 | PR.AA-01, PR.AA-05 |
| Configuration management | CC7.1, CC8.1 | A.8.9, A.8.32 | PR.IP-01, ID.AM-01 |
| Threat detection | CC7.2 | A.8.16 | DE.CM-07, DE.AE-02 |
| Storage / data protection | CC6.1, CC6.7 | A.8.10, A.8.12 | PR.DS-01, PR.DS-02 |

## Repository layout

```
.
├── main.tf                    # All resource definitions
├── variables.tf               # Input variables (region, name prefix, password policy knobs)
├── outputs.tf                 # Values printed after apply (bucket names, detector ID, etc.)
├── versions.tf                # Terraform + provider version pins
├── terraform.tfvars.example   # Copy to terraform.tfvars and edit
├── .gitignore                 # Keeps state and tfvars out of git
├── README.md                  # This file
├── LEARN.md                   # From-scratch walkthrough — start here if new
└── runbook.md                 # Quick command reference
```

## Quick start (assumes Terraform + AWS CLI already configured)

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform plan -out=baseline.plan
terraform apply baseline.plan
```

Tear down when finished:

```bash
terraform destroy
```

## New to AWS or Terraform?

Read [LEARN.md](LEARN.md) first. It walks through every prerequisite (creating an AWS free-tier account, securing the root user, creating an IAM admin user, installing tools, understanding Terraform's mental model, and verifying each control in the AWS console after deployment).

## Cost notes (matters for a home lab)

| Service | Free tier story |
|---|---|
| CloudTrail | First trail (management events) is free. S3 storage of logs costs ~pennies for a lab. |
| GuardDuty | 30-day free trial per region. After trial, costs based on log volume — a quiet lab account is typically <$10/month. |
| Config | Per configuration item recorded. A quiet account: usually under $5/month. |
| Security Hub | Per security check evaluated + per finding ingested. A quiet account: typically <$5/month. |
| S3 (CloudTrail + Config buckets) | Pennies for low log volume. |

**To stay free, run `terraform destroy` within 30 days.** Set a billing alert as described in LEARN.md.

## Things this baseline intentionally does NOT do (yet — good follow-up projects)

- KMS-managed encryption keys for the log buckets (uses S3-managed keys instead, simpler for a starter)
- CloudTrail data events (S3 object-level reads/writes) — costly at scale
- VPC creation, flow logs, or any compute resources
- Cross-account or AWS Organizations-level setup (delegated administrator pattern)
- Findings forwarding to a SIEM (Splunk via Kinesis Firehose would be a great next step given my Splunk experience)

Each of those is a natural follow-on project once the baseline is solid.

## Deployment Screenshots

### GuardDuty Enabled
![GuardDuty Console](./images/guardduty-dashboard.png)

### Security Hub Compliance
![Security Hub Standards](./images/securityhub-overview.png)

### CloudTrail Status Page
![CloudTrail Status](./images/cloudtrail-trail-status-page.png)

### Terminal Output of Terraform Apply
![Terraform Output](./images/terminal-output-terraform-apply.png)
