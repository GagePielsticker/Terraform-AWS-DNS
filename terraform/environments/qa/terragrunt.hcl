include "root" {
  path = find_in_parent_folders("terragrunt.hcl")
}

# qa.<root_domain> subzone (e.g. qa.example.com).
#
# After the first apply, run `terragrunt output nameservers` and hand those
# four NS records to the prod env, which owns the delegation.

inputs = {
  # Optional overrides (defaults shown):
  # zone_name    = "qa.example.com"           # auto-derived from root_domain + environment
  # zone_comment = "Managed by Terraform"
  # delegations  = {}                          # only used by the apex zone (prod); leave unset here
}
