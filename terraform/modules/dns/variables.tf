variable "project" {
  description = "Project slug used in tags. Wired from the root terragrunt.hcl."
  type        = string
}

variable "environment" {
  description = "Environment name (dev/qa/prod). Wired from the root terragrunt.hcl."
  type        = string
}

variable "zone_name" {
  description = "Fully-qualified domain name of the hosted zone (e.g. `example.com` for prod, `dev.example.com` for dev). Derived by the root terragrunt.hcl from `root_domain` + environment."
  type        = string

  validation {
    condition     = length(var.zone_name) > 0 && !endswith(var.zone_name, ".")
    error_message = "zone_name must be non-empty and must not end with a trailing dot."
  }
}

variable "zone_comment" {
  description = "Free-text comment stored on the Route53 zone. Visible in the console."
  type        = string
  default     = "Managed by Terraform"
}

variable "delegations" {
  description = "Map of subdomain FQDN to a list of nameservers for that subdomain's hosted zone (living in a different account). One NS record per key is created in THIS zone. Only the apex zone (prod) uses this; leave empty for subzones."
  type        = map(list(string))
  default     = {}

  validation {
    condition = alltrue([
      for ns_list in values(var.delegations) : length(ns_list) >= 2 && length(ns_list) <= 8
    ])
    error_message = "Each delegation must have between 2 and 8 nameservers (Route53 always returns exactly 4 by default)."
  }
}
