# Module: `dns`

Provisions one Route53 public hosted zone plus optional NS delegation
records used to point subdomains at hosted zones in other AWS accounts.

## Two modes, one module

The same module serves both roles in the delegated-subzone pattern:

| Role | `var.zone_name` | `var.delegations` | Where deployed |
|---|---|---|---|
| **Apex zone** (root of the domain) | `example.com` | `{ "dev.example.com" = [4 NS], "qa.example.com" = [4 NS] }` | The prod account |
| **Subzone** (delegated child of the apex) | `dev.example.com` | `{}` (empty) | The dev / qa account |

The only difference between the two deployments is whether `var.delegations`
is populated. When empty (subzones), no NS records are created; the module
just spins up a hosted zone and outputs its `nameservers`.

## Usage (from an environment's `terragrunt.hcl`)

For a subzone (dev / qa) — nothing to override, defaults are correct:

```hcl
include "root" {
  path = find_in_parent_folders("terragrunt.hcl")
}
```

For the apex (prod) — populate `delegations` with the nameservers each
subzone output during its own apply:

```hcl
include "root" {
  path = find_in_parent_folders("terragrunt.hcl")
}

inputs = {
  delegations = {
    "dev.example.com" = ["ns-1234.awsdns-56.co.uk.", "ns-789.awsdns-12.net.", "ns-345.awsdns-67.com.", "ns-901.awsdns-23.org."]
    "qa.example.com"  = ["ns-...", ...]
  }
}
```

`project`, `environment`, and `zone_name` are all wired from the root
`terragrunt.hcl` and should not be set per env.

## Bootstrap order

1. Apply **dev** and **qa** — each creates its own subzone, outputs `nameservers`.
2. Copy the four `nameservers` per subzone into the prod env's `delegations`
   map.
3. Apply **prod** — the apex zone comes up and the NS delegation records
   route `<env>.<root_domain>` queries to the correct child zone.
4. **Once, at your registrar** (Route53, Namecheap, GoDaddy, etc.):
   point the domain at the prod zone's `nameservers`. This is the one
   external step this module can't automate.

## Inputs

| Name | Type | Required | Default | Description |
|---|---|---|---|---|
| `project` | `string` | yes | — | Project slug. Wired from root. |
| `environment` | `string` | yes | — | `dev`/`qa`/`prod`. Wired from root. |
| `zone_name` | `string` | yes | — | FQDN of the zone (`example.com` or `dev.example.com`). Derived from `root_domain` + env at the root. |
| `zone_comment` | `string` | no | `Managed by Terraform` | Free-text comment stored on the zone. |
| `delegations` | `map(list(string))` | no | `{}` | Map of subdomain → 4 nameservers. Populate only on the apex zone. |

## Outputs

| Name | Description |
|---|---|
| `zone_id` | Route53 zone ID. |
| `zone_arn` | Route53 zone ARN. |
| `zone_name` | The zone's FQDN. |
| `nameservers` | The four AWS-assigned nameservers. Subzones publish these to prod's `delegations`; the apex publishes these to the registrar. |
| `delegation_records` | Map of created NS records (empty for subzones). |

## Notes

- **`prevent_destroy = true` on the zone.** Destroying a hosted zone rotates
  its nameservers — every domain resolving through it goes dark until DNS
  caches expire globally (hours to days). Two-PR deletion: drop the flag
  first with justification, then destroy in the next PR.
- **48-hour TTL on delegation records.** Long by design — NS records rarely
  change, and long TTLs cut recursive-resolver latency and reduce blast
  radius if a subzone is accidentally recreated.
- **No cert issuance here.** Per-app certs live in the app repo (ACM DNS
  validation writes into the same subzone the app owns). Shared wildcard
  certs are a candidate for a future addition to this module, gated behind
  a variable — not built until a second caller actually needs one.
- **No records other than delegation.** MX / SPF / DMARC / A / CNAME records
  for the org's actual services are the job of whatever repo owns those
  services. Adding a generic `records` map here would be a false economy —
  each additional record is a code review the owning team needs to make.

## Cost

Route53 hosted zones are **$0.50/mo per zone** (prorated hourly), independent
of query volume. Query pricing is $0.40/million for standard queries in the
first billion, $0.20/million after — negligible for internal domains, and
[eligible for the AWS free tier](https://aws.amazon.com/route53/pricing/)
in various ways.

For three envs (dev/qa/prod): **~$1.50/mo** across all accounts, forever.
