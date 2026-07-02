# Delegation records — used by the parent (apex) zone to hand a subdomain
# off to a child zone living in a different AWS account.
#
# Each entry in var.delegations produces one NS record in this zone with a
# 48-hour TTL. Long TTL is deliberate: NS records rarely change, and long
# TTLs mean recursive resolvers cache them, cutting query latency and
# reducing the blast radius of a zone-recreate incident (see the
# prevent_destroy note in main.tf).
#
# for_each guards this — subzones (dev/qa) pass an empty map and no records
# are created.

resource "aws_route53_record" "delegation" {
  for_each = var.delegations

  zone_id = aws_route53_zone.main.zone_id
  name    = each.key
  type    = "NS"
  ttl     = 172800 # 48h
  records = each.value
}
