include "root" {
  path = find_in_parent_folders("terragrunt.hcl")
}

# Apex zone (e.g. example.com). Owns the root domain and the delegation
# records that point subdomain queries at each lower env's own hosted zone.
#
# BOOTSTRAP ORDER:
#   1. Apply dev, qa (each in its own account) first — each subzone is
#      created and outputs its four nameservers.
#   2. Paste each subzone's `terragrunt output nameservers` list into the
#      map below.
#   3. Apply prod — the apex zone comes up and the NS delegation records
#      route <env>.<root_domain> queries to the correct child zone.
#   4. Update your domain registrar (Route53, Namecheap, GoDaddy, etc.) to
#      point at THIS zone's nameservers (`terragrunt output nameservers`
#      here in prod). Do this exactly once.
#
# Nameservers rarely change; refresh this map only when a subzone is
# recreated (a rare, deliberate event).

inputs = {
  # Optional overrides (defaults shown):
  # zone_name    = "example.com"              # auto-derived from root_domain (prod uses the apex)
  # zone_comment = "Managed by Terraform"

  # delegations — REQUIRED once subzones exist. Populate with each subzone's
  # four nameservers (from its `terragrunt output nameservers`).
  delegations = {
    # "dev.example.com" = [
    #   "ns-1234.awsdns-56.co.uk.",
    #   "ns-789.awsdns-12.net.",
    #   "ns-345.awsdns-67.com.",
    #   "ns-901.awsdns-23.org.",
    # ]
    # "qa.example.com" = [
    #   "ns-...",
    # ]
  }
}
