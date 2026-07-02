output "zone_id" {
  description = "ID of the Route53 hosted zone."
  value       = aws_route53_zone.main.zone_id
}

output "zone_arn" {
  description = "ARN of the Route53 hosted zone."
  value       = aws_route53_zone.main.arn
}

output "zone_name" {
  description = "FQDN of the hosted zone."
  value       = aws_route53_zone.main.name
}

output "nameservers" {
  description = "The four AWS-assigned nameservers for this hosted zone. For subzones (dev/qa), paste these into the prod env's `delegations` map. For the apex zone (prod), paste these into your domain registrar."
  value       = aws_route53_zone.main.name_servers
}

output "delegation_records" {
  description = "Map of delegation NS records created in this zone (empty for subzones)."
  value       = { for k, r in aws_route53_record.delegation : k => r.records }
}
