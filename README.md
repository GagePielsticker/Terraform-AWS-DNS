<div align="center">

# 🌍 Terraform / Terragrunt — AWS DNS

**Apex zone in prod, per-env subzones in their own accounts, one module for both.**

[![Terraform](https://img.shields.io/badge/Terraform-1.10.0-7B42BC?logo=terraform&logoColor=white)](https://www.terraform.io/)
[![Terragrunt](https://img.shields.io/badge/Terragrunt-0.67.0-2E7EED?logo=terraform&logoColor=white)](https://terragrunt.gruntwork.io/)
[![AWS](https://img.shields.io/badge/AWS-OIDC-FF9900?logo=amazonaws&logoColor=white)](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_oidc.html)
[![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-CI%2FCD-2088FF?logo=githubactions&logoColor=white)](.github/workflows)
[![Trivy](https://img.shields.io/badge/Trivy-IaC%20Scan-1904DA?logo=aquasec&logoColor=white)](.github/workflows/trivy.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

</div>

---

## ✨ What this repo does

Owns the Route53 hosted zones for the project using the **delegated-subzone pattern**:

| Env | AWS account | Zone name (derived from `root_domain`) | Owns |
|---|---|---|---|
| `prod` | prod account | `example.com` (the apex) | The apex zone **and** NS delegation records pointing at every subzone. |
| `qa`   | qa account   | `qa.example.com`   | Its own subzone. Nothing else. |
| `dev`  | dev account  | `dev.example.com`  | Its own subzone. Nothing else. |

Once wired up, every app repo can create records freely in its env's subzone (either directly, or by looking up the zone via `data "aws_route53_zone"`), and validation for its ACM certificates lands in the same subzone — no cross-account IAM plumbing needed.

### 🎯 What each env deployment produces

- **1× `aws_route53_zone`** for that env, `prevent_destroy = true`.
- **`nameservers`** output — the four AWS-assigned NS records. This is the whole point.
- **(prod only)** N × `aws_route53_record` with `type = "NS"`, one per subzone, pointing at each subzone's `nameservers`. 48-hour TTL by design.

### 🧰 Everything else

- 🔁 **DRY config** via one root `terragrunt.hcl` — backend, provider, tags, `root_domain`, and the derived `zone_name` per env in one place.
- 🤖 **Plan on PR, apply on merge** — sticky per-env plan comments, per-env apply concurrency.
- 🔐 **OIDC-only** to AWS — no long-lived access keys anywhere.
- 🛡️ **IaC scanning** on every PR via Trivy (HIGH/CRITICAL gate).

---

## 💵 Estimated monthly cost

**~$1.50/mo total across all three envs, forever.**

| Item | Pricing | This repo's usage |
|---|---|---|
| Route53 hosted zone | $0.50/mo per zone | 3 zones (dev, qa, prod) → **$1.50/mo** |
| Route53 queries | $0.40/million (first 1B), then $0.20/million | Internal use: essentially free |
| Health checks | $0.50/mo each | Not used |

No S3, no KMS, no NAT, no compute. This is the cheapest repo in the family.

---

## 📁 Repository layout

```text
terraform/
├── terragrunt.hcl                 # 🔧 Shared root: backend, provider, tags, root_domain, derived zone_name
├── environments/
│   ├── dev/                       # dev.<root_domain>
│   ├── qa/                        # qa.<root_domain>
│   └── prod/                      # <root_domain> — owns the apex + delegation NS records
└── modules/
    └── dns/                       # 🌍 The single reusable module
        ├── main.tf                # aws_route53_zone (prevent_destroy = true)
        ├── delegations.tf         # aws_route53_record NS entries (for_each over var.delegations)
        ├── variables.tf
        ├── outputs.tf
        └── README.md

.github/workflows/
├── terraform-plan.yml
├── terraform-apply.yml
└── trivy.yml
```

---

## 📚 Table of contents

1. [How the delegation pattern works](#1--how-the-delegation-pattern-works)
2. [Things you MUST change before deploying](#2-️-things-you-must-change-before-deploying)
3. [Bootstrap order — the once-per-repo dance](#3--bootstrap-order--the-once-per-repo-dance)
4. [AWS setup — OIDC & IAM](#4-️-aws-setup--letting-github-actions-assume-the-roles)
5. [GitHub setup](#5--github-setup)
6. [Local usage](#6--local-usage)
7. [How CI decides what to deploy](#7--how-the-ci-decides-what-to-deploy)
8. [Onboarding checklist](#8--onboarding-checklist)
9. [Working with this from app repos](#9--working-with-this-from-app-repos)

---

## 1. 🧭 How the delegation pattern works

**Why not just one zone in the prod account?** Because then every app repo in every account would need a cross-account IAM role to write records in the prod zone, and one dev-env misfire could corrupt production DNS. Delegated subzones give each env full autonomy over its own DNS surface with the parent zone as the only cross-account touchpoint.

**Why not per-env zones with the parent domain at the registrar?** Because a registrar can point one domain at exactly one set of nameservers. If prod owns the apex and dev/qa own subzones, every env still resolves through prod for the apex delegation lookup, and each env is autonomous for its own records.

The flow at query time:

```
who owns "app.dev.example.com"?
  1. resolver asks a root nameserver → get .com's NS
  2. resolver asks .com's NS         → get example.com's NS   ← managed at your registrar
  3. resolver asks example.com's NS  → get dev.example.com's NS  ← the delegation NS record in prod's zone
  4. resolver asks dev.example.com's NS → get the actual A record  ← lives in the dev-account zone
```

Steps 3 and 4 are what this repo sets up. Step 2 is what you set up **once, at your domain registrar**, using prod's `nameservers` output.

---

## 2. ⚠️ Things you MUST change before deploying

> 🔍 **Rule of thumb:** `grep -R REPLACE_ME_ .` — every match is a placeholder you need to fill in. The table below is the complete list.

| # | Placeholder | File | What to set it to |
|---|---|---|---|
| 1 | `REPLACE_ME_PROJECT_NAME` | [`terraform/terragrunt.hcl`](terraform/terragrunt.hcl) | Short project slug (e.g. `platform-dns`). Used in the state-file key and tags. |
| 2 | `REPLACE_ME_TEAM_NAME` | [`terraform/terragrunt.hcl`](terraform/terragrunt.hcl) | Owning team name. Applied as a default tag. |
| 3 | `REPLACE_ME_ROOT_DOMAIN` | [`terraform/terragrunt.hcl`](terraform/terragrunt.hcl) | Your apex domain, no trailing dot (e.g. `example.com`). Drives every env's `zone_name`. |
| 4 | `REPLACE_ME_DEV_ACCOUNT_ID` | both workflows in [`.github/workflows/`](.github/workflows/) | 12-digit AWS account ID for `dev`. |
| 5 | `REPLACE_ME_QA_ACCOUNT_ID` | both workflows in [`.github/workflows/`](.github/workflows/) | 12-digit AWS account ID for `qa`. |
| 6 | `REPLACE_ME_PROD_ACCOUNT_ID` | both workflows in [`.github/workflows/`](.github/workflows/) | 12-digit AWS account ID for `prod`. |
| 7 | `REPLACE_ME_GHA_ROLE` | both workflows in [`.github/workflows/`](.github/workflows/) | IAM role name that the GitHub Actions OIDC principal assumes. See [section 4](#4-️-aws-setup--letting-github-actions-assume-the-roles). |

### 2a. 📝 Repo-wide config — [`terraform/terragrunt.hcl`](terraform/terragrunt.hcl)

| Local | Current value | What to set it to |
|---|---|---|
| `project` | `REPLACE_ME_PROJECT_NAME` | Short project slug. |
| `team` | `REPLACE_ME_TEAM_NAME` | Owning team name. |
| `region` | `us-east-1` | AWS region for the state backend and provider. Route53 is a global service, so this only affects state/provider, not the zone. |
| `root_domain` | `REPLACE_ME_ROOT_DOMAIN` | Your apex domain, no trailing dot. |

The derived `zone_name` local is:

```hcl
zone_name = local.environment == "prod" ? local.root_domain : "${local.environment}.${local.root_domain}"
```

So for `root_domain = "example.com"`: dev gets `dev.example.com`, qa gets `qa.example.com`, prod gets `example.com`.

### 2b. 🎛️ Per-env inputs

Every env's `terragrunt.hcl` ships with the full override list. Only prod has a required input (`delegations`, once subzones exist); the others are cosmetic defaults.

| Env | File | Required inputs | Optional overrides |
|---|---|---|---|
| `dev`  | [`environments/dev/terragrunt.hcl`](terraform/environments/dev/terragrunt.hcl)   | — (all wired from root) | `zone_name`, `zone_comment` |
| `qa`   | [`environments/qa/terragrunt.hcl`](terraform/environments/qa/terragrunt.hcl)     | — (all wired from root) | `zone_name`, `zone_comment` |
| `prod` | [`environments/prod/terragrunt.hcl`](terraform/environments/prod/terragrunt.hcl) | `delegations` (once subzones exist) | `zone_name`, `zone_comment` |

Full block for reference — dev / qa (nothing required, all overrides commented):

```hcl
inputs = {
  # Optional overrides (defaults shown):
  # zone_name    = "dev.example.com"          # auto-derived from root_domain + environment
  # zone_comment = "Managed by Terraform"
  # delegations  = {}                          # only used by the apex zone (prod); leave unset here
}
```

Prod — `delegations` uncommented (empty until subzones exist; populate after step 1 of the bootstrap):

```hcl
inputs = {
  # Optional overrides (defaults shown):
  # zone_name    = "example.com"              # auto-derived from root_domain (prod uses the apex)
  # zone_comment = "Managed by Terraform"

  # delegations — REQUIRED once subzones exist. Populate with each subzone's
  # four nameservers (from its `terragrunt output nameservers`).
  delegations = {
    # "dev.example.com" = ["ns-1234.awsdns-56.co.uk.", "ns-789.awsdns-12.net.", "ns-345.awsdns-67.com.", "ns-901.awsdns-23.org."]
    # "qa.example.com"  = ["ns-...", ...]
  }
}
```

> ⚙️ **Overriding `zone_name`** — the root `terragrunt.hcl` derives it as `prod == root_domain`, everything else as `<env>.<root_domain>`. Override per env only if you need an unusual naming (e.g. `sandbox` mapped to `test.example.com`).

### 2c. 🔑 Workflow role map — [`terraform-plan.yml`](.github/workflows/terraform-plan.yml) & [`terraform-apply.yml`](.github/workflows/terraform-apply.yml)

Both files define an `AWS_ROLE_ARNS` map keyed by environment folder name:

```yaml
AWS_ROLE_ARNS: |
  {
    "dev":  "arn:aws:iam::REPLACE_ME_DEV_ACCOUNT_ID:role/REPLACE_ME_GHA_ROLE",
    "qa":   "arn:aws:iam::REPLACE_ME_QA_ACCOUNT_ID:role/REPLACE_ME_GHA_ROLE",
    "prod": "arn:aws:iam::REPLACE_ME_PROD_ACCOUNT_ID:role/REPLACE_ME_GHA_ROLE"
  }
```

Both files must stay in sync — the map is copied verbatim between them by design.

---

## 3. 🚀 Bootstrap order — the once-per-repo dance

The delegation map in prod depends on the nameservers of the subzones — a real chicken-and-egg. Terraform doesn't automate the cross-account handoff (deliberately, per CLAUDE.md — a real second consumer would justify it). Instead, apply in this order once:

**Step 1 — Apply every non-prod env first.**

```bash
cd terraform/environments/dev
terragrunt init
terragrunt apply
terragrunt output nameservers   # copy the 4 NS values
```

Repeat for `qa`. Save the two 4-element lists.

**Step 2 — Fill in prod's delegation map.**

Edit [`terraform/environments/prod/terragrunt.hcl`](terraform/environments/prod/terragrunt.hcl) — the `delegations = {}` block is already there; add one entry per subzone:

```hcl
inputs = {
  delegations = {
    "dev.example.com" = [
      "ns-1234.awsdns-56.co.uk.",
      "ns-789.awsdns-12.net.",
      "ns-345.awsdns-67.com.",
      "ns-901.awsdns-23.org.",
    ]
    "qa.example.com" = [
      # ...
    ]
  }
}
```

**Step 3 — Apply prod.**

```bash
cd terraform/environments/prod
terragrunt init
terragrunt apply
terragrunt output nameservers   # copy the 4 NS values for the APEX zone
```

**Step 4 — Point your registrar at prod's nameservers.**

In whatever registrar owns the domain (Route53 registrar, Namecheap, GoDaddy, Cloudflare Registrar, …), update the domain's nameservers to the four values you just got.

DNS propagates in **minutes to a few hours** globally. Once it does, every FQDN in every subzone resolves.

**Steady state (after bootstrap):** normal PR-plan / merge-apply flow. `dev` and `qa` almost never change again. `prod` changes only when a new subzone is added or an existing subzone is recreated (rare).

---

## 4. ☁️ AWS setup — letting GitHub Actions assume the roles

Do this once **per AWS account** (`dev`, `qa`, `prod`).

### 4a. 🪪 Create the GitHub OIDC provider in the account

If not already present:

- **Provider URL:** `https://token.actions.githubusercontent.com`
- **Audience:** `sts.amazonaws.com`

### 4b. 👤 Create the IAM role that GitHub will assume

**Trust policy** — pin the repo + event/branch:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": [
            "repo:<ORG>/<REPO>:pull_request",
            "repo:<ORG>/<REPO>:ref:refs/heads/main"
          ]
        }
      }
    }
  ]
}
```

**Minimum apply-role policy** (everything the `dns` module actually calls):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "Route53Zones",
      "Effect": "Allow",
      "Action": [
        "route53:CreateHostedZone",
        "route53:DeleteHostedZone",
        "route53:GetHostedZone",
        "route53:ListHostedZones",
        "route53:ListHostedZonesByName",
        "route53:UpdateHostedZoneComment",
        "route53:ChangeTagsForResource",
        "route53:ListTagsForResource"
      ],
      "Resource": "*"
    },
    {
      "Sid": "Route53Records",
      "Effect": "Allow",
      "Action": [
        "route53:ChangeResourceRecordSets",
        "route53:ListResourceRecordSets",
        "route53:GetChange"
      ],
      "Resource": "*"
    }
  ]
}
```

Route53 hosted-zone APIs don't support resource-level permissions on
`CreateHostedZone` (there's no ARN before creation) — `Resource: "*"` is
unavoidable. After creation, `ChangeResourceRecordSets` can be tightened
to `arn:aws:route53:::hostedzone/<ZONE_ID>` if you want; not worth doing
until you have multiple unrelated zones in the same account.

The plan role needs the `Get*` / `List*` subset of the above.

### 4c. 🗄️ State bucket permissions

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": [
        "arn:aws:s3:::<ENV>-infra-tf-state",
        "arn:aws:s3:::<ENV>-infra-tf-state/*"
      ]
    }
  ]
}
```

### 4d. 📥 Paste the role ARNs into the workflows

Put each account's role ARN into `AWS_ROLE_ARNS` in both [`terraform-plan.yml`](.github/workflows/terraform-plan.yml) and [`terraform-apply.yml`](.github/workflows/terraform-apply.yml).

---

## 5. 🐙 GitHub setup

> 🛡️ **Branch protection on `main`** — require these checks before merge:
> - `Format check`
> - `Plan <env>` (per affected environment)
> - `Trivy IaC scan`
>
> The merge itself is the approval gate — apply runs automatically for every affected env after merge.

---

## 6. 💻 Local usage

Once the placeholders are replaced:

```bash
aws sso login --profile <your-profile>
export AWS_PROFILE=<your-profile>

cd terraform/environments/dev
terragrunt init
terragrunt plan       # first run: 1 to add (aws_route53_zone.main)
terragrunt apply
terragrunt output nameservers
```

Then hop to the prod account, paste those NS values into [`environments/prod/terragrunt.hcl`](terraform/environments/prod/terragrunt.hcl), and apply prod.

---

## 7. 🧭 How CI decides what to deploy

Both plan and apply workflows share the same detection logic:

| Files changed | Result |
|---|---|
| `terraform/environments/<env>/**` | 🎯 Plan/apply that env only |
| `terraform/modules/**` | 📦 Plan/apply **every** env (modules are shared) |
| `terraform/terragrunt.hcl` | 🌍 Plan/apply **every** env (root config affects all) |

> 🎛️ The apply workflow additionally accepts a `workflow_dispatch` input to force-apply a comma-separated list of environments.

---

## 8. ✅ Onboarding checklist

- [ ] Replace `project`, `team`, and `root_domain` in [`terraform/terragrunt.hcl`](terraform/terragrunt.hcl)
- [ ] Confirm the state bucket name pattern (`<env>-infra-tf-state`) matches your accounts
- [ ] Create the S3 state bucket in each AWS account
- [ ] Create the GitHub OIDC provider + per-env IAM plan/apply roles in each account (see [section 4](#4-️-aws-setup--letting-github-actions-assume-the-roles))
- [ ] Put role ARNs into `AWS_ROLE_ARNS` in **both** [`terraform-plan.yml`](.github/workflows/terraform-plan.yml) and [`terraform-apply.yml`](.github/workflows/terraform-apply.yml)
- [ ] Apply `dev` and `qa` — record each subzone's `nameservers` output
- [ ] Paste the two 4-element `nameservers` lists into [`environments/prod/terragrunt.hcl`](terraform/environments/prod/terragrunt.hcl)'s `delegations` map
- [ ] Apply `prod` — record the apex zone's `nameservers` output
- [ ] At your domain registrar, point the domain at prod's four nameservers (**one-time, external step**)
- [ ] Wait for DNS propagation (minutes to hours); verify with `dig NS example.com` and `dig NS dev.example.com`
- [ ] Turn on branch protection for `main` with the required checks listed in [section 5](#5--github-setup)

---

## 9. 🧩 Working with this from app repos

Once bootstrapped, an application repo that needs DNS records in `dev.example.com` looks like this:

```hcl
data "aws_route53_zone" "env" {
  name = "dev.example.com" # or read from your own env-specific input
}

resource "aws_route53_record" "app" {
  zone_id = data.aws_route53_zone.env.zone_id
  name    = "api"
  type    = "A"
  alias {
    name                   = aws_lb.main.dns_name
    zone_id                = aws_lb.main.zone_id
    evaluate_target_health = true
  }
}

resource "aws_acm_certificate" "app" {
  domain_name       = "api.dev.example.com"
  validation_method = "DNS"
}

resource "aws_route53_record" "app_cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.app.domain_validation_options :
    dvo.domain_name => { name = dvo.resource_record_name, record = dvo.resource_record_value, type = dvo.resource_record_type }
  }
  zone_id = data.aws_route53_zone.env.zone_id
  name    = each.value.name
  type    = each.value.type
  records = [each.value.record]
  ttl     = 60
}
```

The app repo's IAM apply role needs `route53:ChangeResourceRecordSets` on the env's specific zone ARN. That's a targeted permission grant — the app repo cannot touch prod's apex zone, other envs' subzones, or its own subzone's NS records (that's the delegation from prod, not a record inside the subzone).

**No shared cert output on the apex zone by default.** If you later find that many apps want the same wildcard cert (`*.example.com`), that's the point to add a variable-gated `aws_acm_certificate` here and expose its ARN as an output — not before.

---

<div align="center">

Made with 🧱 Terraform · 🧬 Terragrunt · ☁️ AWS · 🐙 GitHub Actions

</div>
