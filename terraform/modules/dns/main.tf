# One Route53 public hosted zone.
#
# Whether this is the apex zone (prod) or a subzone (dev/qa) is decided
# entirely by var.zone_name — the module is the same code either way.
# The apex zone is set apart only by having a non-empty var.delegations
# map (see delegations.tf).
#
# prevent_destroy is mandatory here: destroying a hosted zone rotates its
# nameservers, which breaks every domain that resolves through it until DNS
# TTLs expire globally (hours to days). Deletion is a two-PR process: drop
# the flag in one PR with justification, then destroy in the next.

resource "aws_route53_zone" "main" {
  name    = var.zone_name
  comment = var.zone_comment

  lifecycle {
    prevent_destroy = true
  }
}
