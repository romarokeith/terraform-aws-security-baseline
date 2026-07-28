# Incidents and Workarounds

A running log of issues hit while building and operating this baseline, what was done about them, and what was learned. Add a new entry every time something doesn't go clean — the documentation is more valuable than the fix.

This file is portfolio gold. It's the difference between "I followed a tutorial" and "I operated the system." Hiring managers read it.

---

## Template

Copy this for each new incident. Keep entries dated and chronological (newest at the bottom is fine, or newest at the top — pick one and stay consistent).

```
### YYYY-MM-DD: <one-line summary>

**What broke:**
<the symptom — what command failed, what state was unexpected>

**Error message:**
<verbatim error from the terminal or console, in a code block>

**Diagnosis:**
<how you figured out the root cause — what docs you read, what commands you ran, what you ruled out>

**Decision:**
<the call you made: wait, work around, escalate, abandon>

**Action taken:**
<the actual change — code edit, command run, config flag flipped>

**Outcome:**
<what happened after, including verification>

**Lesson:**
<what this taught you that's worth remembering for the next account, project, or team>
```

---

## 2026-05-02: GuardDuty and Security Hub failed on first apply against a new AWS account

**What broke:**
First `terraform apply` of the baseline against a brand-new AWS account failed when Terraform tried to create the GuardDuty detector and enable Security Hub. CloudTrail, S3 buckets, IAM password policy, and AWS Config all created successfully.

**Error message:**

```
Error: creating GuardDuty Detector: SubscriptionRequiredException: The account is not subscribed to GuardDuty

Error: enabling Security Hub: SubscriptionRequiredException: The account is not subscribed to AWS Security Hub
```

**Diagnosis:**
The error name was literal — the account wasn't yet "subscribed" to either service. Read the AWS docs and confirmed that brand-new accounts go through a back-end verification process (credit card, identity) that can take up to ~24 hours. During that window, marketplace-style services like GuardDuty and Security Hub reject API calls. Other services (S3, IAM, CloudTrail) work fine because they're not subject to the same entitlement check. Ruled out IAM permission issues by confirming the IAM user had `AdministratorAccess` and `aws sts get-caller-identity` returned the expected ARN.

**Decision:**
Worked around it instead of waiting. Reasoning: the rest of the security baseline (CloudTrail, Config, IAM, S3 PAB) is foundational and shouldn't be blocked by services that may not activate for a day. The codebase already exposed `enable_guardduty` and `enable_security_hub` as boolean variables specifically for this case — the feature flag pattern was right there for the using.

**Action taken:**
Edited `terraform.tfvars`:

```hcl
enable_guardduty    = false
enable_security_hub = false
```

Re-ran `terraform plan` and `terraform apply`. Plan correctly skipped the gated resources. Apply completed cleanly with the rest of the baseline intact.

**Outcome:**
CloudTrail, IAM password policy, S3 Public Access Block, and AWS Config all live and verified in the console. GuardDuty and Security Hub deferred until account activation completes. Re-enable plan documented in `LEARN.md` Part 6.5.

**Lesson:**
Feature flags around externally-dependent resources are resilience, not just convenience. The `count = var.enable_x ? 1 : 0` pattern lets the rest of the baseline ship even when one piece is blocked by something outside your control. Also: error class > error count. `SubscriptionRequiredException` is a billing/entitlement error, not a code error — no amount of Terraform fixing solves it. Recognizing the distinction immediately is operational maturity.
