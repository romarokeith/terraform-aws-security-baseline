# Learn AWS + Terraform from Scratch (Through This Project)

This walkthrough assumes you have never used AWS or Terraform. By the end you will have deployed and torn down a real AWS security baseline using code, and you will be able to talk about Infrastructure-as-Code in an interview without bluffing.

Read this top-to-bottom once before doing anything. Then go through it again, executing each step.

---

## Part 0: How to budget your time

| Phase | Time |
|---|---|
| Part 1: Account + tools | 45 min |
| Part 2: Terraform mental model | 15 min reading |
| Part 3: AWS basics | 15 min reading |
| Part 4: Walk through the code | 45 min reading |
| Part 5: Run it | 30 min |
| Part 6: Verify in console | 30 min |
| Part 7: Tear down | 15 min |
| Part 8: Write your interview talking points | 30 min |
| **Total** | **~4 hours** |

You can do this in an afternoon. Take screenshots in Part 6 — those go on your portfolio site (romarokeith.weebly.com).

---

## Part 1: Prerequisites

### 1.1 Create an AWS account (free tier)

1. Go to https://aws.amazon.com and click **Create an AWS Account**.
2. Use a personal email and a credit card. AWS is pay-as-you-go but the free tier covers 99% of what we are doing here. The credit card is for verification and overage.
3. Pick the **Basic Support — Free** plan when asked.

### 1.2 Lock down the root user (do this RIGHT after account creation)

The "root user" is the email you signed up with. It has full power over the account and is a top target for compromise. **You should never use root for daily work.** Treat it like a master key in a safe.

1. Sign in to the AWS console as root.
2. Top-right menu → **Security credentials**.
3. Under **Multi-factor authentication (MFA)**, click **Assign MFA device**.
4. Use a virtual MFA app (Google Authenticator, Microsoft Authenticator, Authy, 1Password). Scan the QR, enter two consecutive codes, save.
5. Confirm there are NO active root access keys. If there are, delete them.

### 1.3 Set a billing alarm so a runaway lab can't burn you

1. Top-right → **Billing and Cost Management**.
2. Left nav → **Billing preferences** → enable **Receive Free Tier alerts** and **Receive AWS Billing alerts**.
3. Left nav → **Budgets** → **Create budget** → **Use a template** → **Zero spend budget**. This emails you the moment you incur ANY charge.
4. Optional: a second budget at $5/month so the zero-spend alert is not the only signal.

### 1.4 Create an IAM admin user (this is what Terraform will use)

The IAM admin user has full power but is rotatable, MFA-able, and revocable — the root user is not.

1. Console search → **IAM** → **Users** → **Create user**.
2. User name: `terraform-admin` (or whatever — just not "admin", that name is reserved for trouble).
3. Check **Provide user access to the AWS Management Console** (optional, useful for clicking around).
4. Set a custom password.
5. Permissions options → **Attach policies directly** → check **AdministratorAccess**.
   - Lab-only. In a real org you would scope this down to least privilege. We are using broad permissions because Terraform needs to create IAM roles, S3 buckets, GuardDuty detectors, etc., and getting the exact least-privilege policy right is a separate multi-hour exercise.
6. Create the user.
7. Click into the user → **Security credentials** tab → **Create access key**.
   - Use case: **Command Line Interface (CLI)**. Acknowledge the warning.
   - **Download the .csv file or copy the access key + secret immediately.** AWS will never show the secret again.
8. Same tab → **Multi-factor authentication** → assign a virtual MFA device.

### 1.5 Install the AWS CLI

**Windows:**
- Download from https://awscli.amazonaws.com/AWSCLIV2.msi and run the installer.

**macOS:**
- `brew install awscli` (if you have Homebrew) or download the .pkg from AWS docs.

**Linux:**
```bash
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip && sudo ./aws/install
```

Verify:
```bash
aws --version
```

Configure with the access key + secret you just made:
```bash
aws configure
# AWS Access Key ID:     <paste>
# AWS Secret Access Key: <paste>
# Default region name:   us-east-1
# Default output format: json
```

Test:
```bash
aws sts get-caller-identity
```
You should see the account ID and the IAM user ARN. If you see an error about credentials, re-run `aws configure`.

### 1.6 Install Terraform

**Windows:** download the binary from https://developer.hashicorp.com/terraform/install, unzip, put `terraform.exe` somewhere on your PATH (e.g., `C:\terraform\`, then add that folder to System Environment Variables → Path).

**macOS:** `brew tap hashicorp/tap && brew install hashicorp/tap/terraform`

**Linux (apt):**
```bash
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install terraform
```

Verify:
```bash
terraform -version
```
You want 1.5 or newer.

### 1.7 Install git (you almost certainly have it)

Verify: `git --version`. If missing, install from https://git-scm.com/.

You now have everything you need.

---

## Part 2: The Terraform mental model (15 min read, save you hours later)

### What problem does Terraform solve?

You can build an AWS environment by clicking around in the console. That works for one resource on one day. It does **not** work when:
- You need to rebuild the same environment in a second region
- An auditor asks "show me exactly what's deployed"
- A teammate needs to review a change before it ships
- You need to know who changed what, when, and why
- You need to roll back

Terraform turns infrastructure into code that can be reviewed, version-controlled, peer-reviewed, planned (dry-run), and applied repeatedly with predictable results. That's the entire point of Infrastructure-as-Code.

### Five concepts you must understand

**1. Provider** — A plugin that knows how to talk to a specific platform's API. We use the `aws` provider. It calls AWS APIs on your behalf using the credentials you set up with `aws configure`.

**2. Resource** — A single thing you want to exist. `aws_s3_bucket`, `aws_guardduty_detector`, `aws_iam_role`. Each `resource` block in your `.tf` files declares one.

**3. State** — Terraform's record of what it has created. Stored locally in `terraform.tfstate` (or remotely in S3 for teams). State is how Terraform knows that the `aws_s3_bucket.trail` in your code maps to the actual S3 bucket `secbaseline-cloudtrail-123456789012-a1b2c3d4` that already exists. **Never commit state to git** — it can contain secrets.

**4. Plan** — A dry run. `terraform plan` reads your `.tf` files, checks current AWS state via the provider, compares to your saved state, and prints exactly what will be created, modified, or destroyed. **This is the security review tool.** When you do this for a living, `plan` is what you read before approving any change.

**5. Apply** — Execute the plan. Terraform calls AWS APIs in the right order (using a dependency graph it builds from your code) to make reality match your code.

The cycle is: **write code → `init` → `plan` → review → `apply` → `destroy` (when you're done)**.

### Declarative vs. imperative

PowerShell scripts are imperative: "do this, then this, then this." Terraform is declarative: "this is what I want to exist; figure out how to get there." If a resource is already as described, Terraform leaves it alone. That's why running `terraform apply` twice on the same code is safe — it does nothing the second time. This idempotency is the killer feature.

---

## Part 3: AWS basics you need

### Regions

AWS divides the world into independent **regions** like `us-east-1` (N. Virginia), `us-west-2` (Oregon). Most resources are scoped to a region. Some are **global** (IAM, CloudFront, Route 53). Our baseline uses `us-east-1` by default — good cheap default for North America.

**CloudTrail multi-region** captures API calls in every region into a single trail in your home region. That's why we set `is_multi_region_trail = true`.

### IAM at a glance

- **Users** — humans (or service accounts) with their own credentials.
- **Roles** — temporary identities that other AWS services or users can assume. Our `aws_iam_role.config` is what AWS Config assumes to write to S3.
- **Policies** — JSON documents that say "this principal can perform these actions on these resources."
- **Trust policy** vs **permission policy** — Trust policy says *who can assume this role*; permission policy says *what they can do once assumed*.

### S3 quirks worth knowing

- Bucket names are **globally unique** across all of AWS. That's why we append `${account_id}-${random_suffix}` — to avoid collisions.
- Buckets are **private by default** in any new account, but historically that wasn't true, so AWS added the **Public Access Block** as a hard override at the account level. Belt-and-suspenders.

### The services we're touching

- **CloudTrail** — audit log of API calls
- **Config** — record of resource configuration changes
- **GuardDuty** — managed threat detection
- **Security Hub** — central dashboard for security findings, runs standards-based checks
- **IAM** — identity and access management
- **S3** — object storage (used here just to hold logs)

---

## Part 4: Walk through the code

Open the four `.tf` files and read them with these notes.

### versions.tf

Pins Terraform CLI to 1.5+ and the AWS provider to the 5.x line. Why pin? Because providers can introduce breaking schema changes between major versions. Pinning gives you a stable target until you intentionally upgrade.

### variables.tf

Declares the inputs to the configuration. Each `variable` block has:
- `type` — string, number, bool, list, map
- `description` — what it's for
- `default` — used if you don't override
- `validation` (sometimes) — runtime check on the input

You override variables three ways: `terraform.tfvars` file (most common), `-var "name=value"` on the CLI, or environment variables (`TF_VAR_aws_region=us-west-2`).

### main.tf

Read it section by section. Each section has a comment header explaining the control. Patterns to notice:

**Provider block with default tags** — every resource Terraform creates will be tagged automatically. Tagging is how you find your stuff later in a cluttered account, and how you allocate cost.

**Data sources** (`data "aws_caller_identity"`) — read-only lookups. They don't create anything; they fetch info Terraform needs to build other resources. We use them so the configuration is portable across accounts.

**Resource dependencies** — Terraform automatically infers dependencies from references (e.g., `aws_cloudtrail.trail` references `aws_s3_bucket.trail.id`, so it knows to create the bucket first). When the dependency isn't visible from references, you use `depends_on` explicitly. We do that for `aws_cloudtrail.trail` to wait on the bucket policy.

**The IAM policy document data source** — instead of writing JSON by hand, we use `data "aws_iam_policy_document"`. Terraform converts it to JSON. This is more readable and catches typos at plan time.

**`force_destroy = true` on the buckets** — convenience for a lab so `terraform destroy` can delete the buckets even if they have logs in them. **Never use this in prod** — it's an accidental data-loss footgun.

### outputs.tf

After `apply`, Terraform prints these. Useful for verification and for piping values into scripts. Outputs also become accessible from other Terraform projects via `terraform_remote_state` if you ever want to chain configurations.

---

## Part 5: Run it

You're in the project folder with `cd terraform-aws-security-baseline`.

### Step 1: Copy the example variables file

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` if you want to change the region or prefix. The defaults are fine for a first run.

### Step 2: `terraform init`

```bash
terraform init
```

This:
- Downloads the AWS and random providers into a hidden `.terraform/` folder
- Creates `.terraform.lock.hcl` pinning the *exact* provider versions you got, so re-runs are reproducible
- Sets up the backend (local file by default — fine for a lab)

You should see "Terraform has been successfully initialized!"

### Step 3: `terraform fmt` and `terraform validate`

```bash
terraform fmt
terraform validate
```

`fmt` standardizes formatting. `validate` checks for syntax and reference errors. These are fast and catch most mistakes before you waste time on a `plan`.

### Step 4: `terraform plan`

```bash
terraform plan -out=baseline.plan
```

Read the output carefully. You should see a long list of resources to be added, mostly prefixed `+`. Look for:

- About 18-20 resources to create
- All the bucket names should look like `secbaseline-cloudtrail-<acctid>-<suffix>` and `secbaseline-config-<acctid>-<suffix>`
- IAM password policy values match what you set in variables
- No `~` (modify) or `-` (destroy) actions on the first run

The `-out=baseline.plan` flag saves the plan to a file. Apply uses that file so there's no chance of an interleaved change between plan-time and apply-time.

### Step 5: `terraform apply`

```bash
terraform apply baseline.plan
```

Watch the output. Each resource turns green as it completes. Total time: roughly 3-5 minutes. Most of that is AWS Config and Security Hub provisioning.

When it finishes you'll see your outputs printed:
```
Outputs:
account_id = "123456789012"
cloudtrail_name = "secbaseline-trail"
cloudtrail_s3_bucket = "secbaseline-cloudtrail-123456789012-a1b2c3d4"
config_recorder_name = "secbaseline-recorder"
config_s3_bucket = "secbaseline-config-123456789012-a1b2c3d4"
guardduty_detector_id = "abcdef0123456789abcdef0123456789"
security_hub_enabled = "secbaseline"
```

Save those outputs — you'll reference them next.

---

## Part 5.5: When the first apply doesn't go clean

Real-world IaC almost never applies cleanly on day one — and that's not a failure, it's the part of the work that teaches you the most. The most common stumble against this specific baseline, on a brand-new AWS account, is that GuardDuty and Security Hub will refuse to enable. You'll see something like this in the `terraform apply` output:

```
Error: creating GuardDuty Detector: SubscriptionRequiredException: The account is not subscribed to GuardDuty

Error: enabling Security Hub: SubscriptionRequiredException: The account is not subscribed to AWS Security Hub
```

### Why this happens

When you create a new AWS account, it doesn't become fully active the instant the signup form completes. AWS runs back-end verification — credit card check, identity verification, sometimes a phone call — that can take anywhere from a few minutes to ~24 hours. During that window, the account exists, you can sign in, and basic services like S3, IAM, and CloudTrail will work — but the marketplace-style services (GuardDuty, Security Hub, sometimes Config) will reject API calls because the account isn't yet fully entitled. The error name is literal: there's no subscription to bill against.

This is also what happens in the real world when an enterprise spins up a new sub-account inside an AWS Organization and tries to enable security services before the org-level admin has delegated administration. Same error class, same diagnosis.

### The decision: wait or work around

You have two options:

1. **Wait** for the account to finish activation, then re-run `terraform apply`. Fine if you're not blocked.
2. **Gate the failing resources** with the feature flags built into this baseline, apply everything else, then re-enable later. This is what production teams do because it lets the rest of the security controls (CloudTrail, Config, IAM password policy, S3 PAB) land *now* instead of waiting on a service that may take a day.

This codebase already exposes the right knobs. Edit `terraform.tfvars`:

```hcl
enable_guardduty    = false
enable_security_hub = false
```

Re-run plan and apply:

```bash
terraform plan -out=baseline.plan
terraform apply baseline.plan
```

The plan should now skip the GuardDuty detector, the Security Hub account, and the FSBP standards subscription. Everything else should still be marked for creation. Apply should complete in a couple of minutes.

### What you've actually learned here

Three things, all interview-able:

**Feature flags are resilience, not just convenience.** The `count = var.enable_x ? 1 : 0` pattern is how you make Terraform survive partial provisioning. Production IaC ships with kill switches around the parts most likely to fail externally.

**Error class matters more than error count.** `SubscriptionRequiredException` is a billing/entitlement error, not a code error. No amount of fixing your Terraform will solve it — you have to wait for AWS. Recognizing that distinction quickly is half of operations work.

**Phased rollout is the norm.** Real teams don't enable Security Hub on day one of a new account. They land foundational controls first (CloudTrail, IAM, S3 PAB), then add detection (GuardDuty, Config), then aggregation (Security Hub). Your forced phasing is the same pattern they choose deliberately.

Save the actual error you saw (terminal scrollback or screenshot) — you'll want it when you write up `INCIDENTS.md` and your interview talking points.

---

## Part 6: Verify each control in the AWS console

This is where you lock in the learning. Click through each service and see what Terraform built.

### CloudTrail

1. Console → **CloudTrail** → **Trails** → `secbaseline-trail`.
2. Confirm: **Multi-region trail: Yes**, **Log file validation: Enabled**, **S3 bucket** matches your output.
3. **Event history** → you should already see API events (your own `terraform apply` produced many).

### S3

1. Console → **S3** → find your two buckets.
2. Permissions tab on each → confirm **Block all public access: On**.
3. Properties tab → confirm **Versioning: Enabled** on the CloudTrail bucket.
4. Account-level public access block: top of the S3 console → **Block public access settings for this account** → all four toggles On.

### IAM

1. Console → **IAM** → **Account settings**.
2. **Password policy** → minimum length 14, complexity required, max age 90 days, prevent reuse 24.

### GuardDuty

1. Console → **GuardDuty**.
2. You should land on a dashboard. **Settings** → **Detector ID** matches your output.
3. Open **Findings** — empty for a fresh account, but you can generate sample findings via **Settings → Sample findings** to see what alerts look like.

### AWS Config

1. Console → **Config** → **Settings**.
2. Recorder name matches; status is **Recording**.
3. **Resources** in left nav — within a few minutes Config will start enumerating your resources.

### Security Hub

1. Console → **Security Hub**.
2. **Standards** → **AWS Foundational Security Best Practices** is enabled.
3. **Security standards → AWS Foundational Security Best Practices** → start showing checks (it can take 30-60 minutes for first results).
4. **Findings** — central feed of issues.

### Take screenshots

For your portfolio site, capture:
- CloudTrail trail status page
- GuardDuty dashboard
- Security Hub overview
- The terminal output of `terraform apply` (the green success block)

---

## Part 6.5: Re-enabling deferred services

If you skipped GuardDuty and Security Hub in Part 5.5, this is where you bring them back in. Don't rush this — the pre-flight checks teach you more than the flag flip.

### Step 1: Confirm the account is actually ready

Run these three commands. The pattern of responses tells you whether you can proceed:

```bash
aws sts get-caller-identity
aws guardduty list-detectors --region us-east-1
aws securityhub describe-hub --region us-east-1
```

What you want to see:

- `aws sts get-caller-identity` returns your account ID and IAM user ARN. Confirms credentials work.
- `aws guardduty list-detectors` returns `{"DetectorIds": []}`. **An empty list, not an error.** That means GuardDuty is reachable and you simply haven't created a detector yet — which is what we're about to fix.
- `aws securityhub describe-hub` returns `ResourceNotFoundException` saying "Hub is not enabled in this account."

What you don't want to see:

- `SubscriptionRequiredException` from either service. That means the account still isn't activated — wait longer.
- `AccessDenied`. That means your IAM user doesn't have the right policy attached. Check IAM.

The error *type* is the signal. "Not found" means the service is reachable and your account is fine. "Subscription required" means it isn't.

### Step 2: Flip the flags

Edit `terraform.tfvars`:

```hcl
enable_guardduty    = true
enable_security_hub = true
```

Leave `enable_security_hub_standards = true` as it was.

### Step 3: Plan and read the diff

```bash
terraform plan -out=reenable.plan
```

You should see exactly three new resources to create, and zero modifications or destructions:

```
+ aws_guardduty_detector.this[0]
+ aws_securityhub_account.this[0]
+ aws_securityhub_standards_subscription.fsbp[0]

Plan: 3 to add, 0 to change, 0 to destroy.
```

This is your idempotency moment. Notice that nothing else in the baseline is being touched — not the CloudTrail bucket, not the Config recorder, not the IAM password policy. The rest of your infrastructure is exactly as you left it. Terraform's job is to bring reality in line with code, and the only delta right now is the three resources you just turned on.

This is the property you'll point at in interviews when you say "Terraform is declarative and idempotent." You're seeing it in action.

### Step 4: Apply

```bash
terraform apply reenable.plan
```

Should complete in 1-3 minutes. Watch the dependency order: the Security Hub account is created before the standards subscription, because the subscription has a `depends_on` referencing the account.

### Step 5: Re-verify in the console

Repeat the GuardDuty and Security Hub sections from Part 6:

- GuardDuty dashboard shows your detector ID.
- Security Hub shows AWS Foundational Security Best Practices as enabled.
- Generate sample findings in GuardDuty so you can see what an alert looks like.
- Wait 30-60 minutes, then check Security Hub findings — FSBP will start producing actual checks against your account.

### Take a second round of screenshots

Capture the GuardDuty detector page, the Security Hub standards page, and the `terraform apply` success block. These pair with the Part 5.5 screenshots to tell the full story on your portfolio: "I deployed a baseline, hit a real provisioning issue, worked around it cleanly, and re-enabled when ready."

---

## Part 7: Tear down

```bash
terraform destroy
```

Type `yes` when prompted. Watch resources delete in the right order.

If destroy hangs on a bucket with objects:

```bash
aws s3 rm s3://secbaseline-cloudtrail-<acctid>-<suffix>/ --recursive
aws s3 rm s3://secbaseline-config-<acctid>-<suffix>/ --recursive
terraform destroy
```

After destroy, double-check in the console that GuardDuty and Security Hub are disabled in your region. If anything lingers, disable it manually.

Verify your billing dashboard the next day. If you see charges, find the lingering service.

---

## Part 8: Push it to GitHub

```bash
cd terraform-aws-security-baseline
git init
git add .
git commit -m "AWS account-level security baseline in Terraform"
git branch -M main
# Create a public repo on github.com first, then:
git remote add origin git@github.com:<yourname>/terraform-aws-security-baseline.git
git push -u origin main
```

The `.gitignore` will keep state files and `terraform.tfvars` out. **Verify** by running `git status` before pushing — you should NOT see `*.tfstate` or `terraform.tfvars` listed.

Add the repo URL to your portfolio site and your resume's home-lab section.

---

## Part 9: Interview talking points

If a recruiter or hiring manager asks about IaC, AWS, or your home lab, here are answers grounded in what you actually did. Read these out loud a few times so they sound natural.

**Q: "Tell me about your AWS experience."**

> I'm self-taught on AWS through a home-lab project where I built an account-level security baseline in Terraform. I stood up CloudTrail multi-region with log file validation, GuardDuty, AWS Config, Security Hub with the Foundational Security Best Practices standard, and the account-wide S3 Public Access Block — all from code. I used the AWS CLI day-to-day for verification, and I locked down the root user with MFA and created a separate IAM admin user before doing any work. So while I haven't run AWS at production scale, I understand the security baseline and the operating model.

**Q: "What's your experience with Infrastructure as Code?"**

> I built the security baseline with Terraform — provider pinning, variables, validation rules, and outputs all wired up properly. The thing that clicked for me is that `terraform plan` is essentially a security review tool: it shows you exactly what is going to change before you change it, which is the change-control evidence auditors look for. I also got hands-on with the dependency graph — for example, the CloudTrail resource has to wait on the S3 bucket policy, and Terraform infers most of that from references but you sometimes have to use `depends_on` explicitly.

**Q: "How does your work map to compliance?"**

> The baseline I built produces evidence for several SOC 2 and ISO 27001 control families. CloudTrail and Config cover logging-and-monitoring (SOC 2 CC7.2/CC7.3, ISO A.8.15-16). The IAM password policy and S3 public access blocks cover access control (CC6, ISO A.5.15-18). And because the whole thing is in version control, I can show an auditor exactly what's deployed and exactly when each change was made — that's the audit-evidence story IaC unlocks that you can't get from clickops.

**Q: "Where would you go next with this lab?"**

> A few directions. Forwarding GuardDuty and Security Hub findings into Splunk via Kinesis Firehose so I get alert correlation in my existing SIEM. Adding KMS-managed encryption for the log buckets. Layering on AWS Organizations to manage multiple accounts with a delegated security admin. And eventually wiring CI/CD around the Terraform itself with `tflint` and `tfsec` in a pipeline so the IaC has its own security gates.

---

## Common questions you'll have along the way

**"Why us-east-1?"** Cheapest, has every service, default for many tutorials. Real shops often use it as the audit/security home region for centralization.

**"Why not just use the AWS console?"** You can — once. The console doesn't scale, doesn't peer-review, and doesn't produce an audit trail of *intended* state. IaC does all three.

**"Why Terraform instead of CloudFormation or CDK?"** Terraform is multi-cloud (works for Azure and GCP too) and is the most common in job postings. CloudFormation is AWS-native and fine. CDK is great if you live in Python/TypeScript and want more code-like abstractions. Pick one and go.

**"What about state?"** For solo work, local state is fine. For teams, you put state in an S3 bucket with a DynamoDB lock table. That's a follow-on project once you have the basics down.

**"Is `AdministratorAccess` on my IAM user safe?"** For a personal lab where you have MFA on the user, the access keys aren't shared, and the account is throwaway — yes. For anything resembling production — no. Least privilege always.

---

That's everything. When you finish, the IaC and AWS lines on your resume stop being aspirational and start being demonstrable. Good luck.
