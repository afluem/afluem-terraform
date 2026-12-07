locals {
  aliases = {
    public     = { name = var.public_hostname, target = var.edge_load_balancer }
    submission = { name = var.submission_hostname, target = var.edge_load_balancer }
    track      = { name = var.track_hostname, target = var.track_load_balancer }
  }

  delivery_ips = sort(values(var.delivery_public_ips))
}

resource "aws_route53_record" "alias" {
  #checkov:skip=CKV2_AWS_23: points at load balancers or Elastic IPs created by sibling modules and passed in as variables
  for_each = { for k, v in local.aliases : k => v if !(k == "submission" && var.submission_hostname == var.public_hostname) }

  zone_id = var.zone_id
  name    = each.value.name
  type    = "A"

  alias {
    name                   = each.value.target.dns_name
    zone_id                = each.value.target.zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "hostname" {
  #checkov:skip=CKV2_AWS_23: points at load balancers or Elastic IPs created by sibling modules and passed in as variables
  zone_id = var.zone_id
  name    = var.hostname
  type    = "A"
  ttl     = var.ttl
  records = local.delivery_ips
}

resource "aws_route53_record" "mx" {
  zone_id = var.zone_id
  name    = var.hostname
  type    = "MX"
  ttl     = var.ttl
  records = ["10 ${var.hostname}."]
}

resource "aws_route53_record" "mta_sts" {
  #checkov:skip=CKV2_AWS_23: points at load balancers or Elastic IPs created by sibling modules and passed in as variables
  zone_id = var.zone_id
  name    = "mta-sts.${var.hostname}"
  type    = "A"
  ttl     = var.ttl
  records = local.delivery_ips
}

resource "aws_route53_record" "mta_sts_policy_id" {
  count = var.mta_sts_policy_id == null ? 0 : 1

  zone_id = var.zone_id
  name    = "_mta-sts.${var.hostname}"
  type    = "TXT"
  ttl     = var.ttl
  records = ["v=STSv1; id=${var.mta_sts_policy_id}"]
}

resource "aws_route53_record" "tls_rpt" {
  zone_id = var.zone_id
  name    = "_smtp._tls.${var.hostname}"
  type    = "TXT"
  ttl     = var.ttl
  records = ["v=TLSRPTv1; rua=mailto:tlsrpt@${var.hostname}"]
}

resource "aws_route53_record" "spf" {
  count = length(var.spf_ip4) == 0 ? 0 : 1

  zone_id = var.zone_id
  name    = "_spf.${var.hostname}"
  type    = "TXT"
  ttl     = var.ttl
  records = [join(" ", concat(["v=spf1"], [for ip in var.spf_ip4 : "ip4:${ip}"], ["-all"]))]
}

resource "aws_eip_domain_name" "delivery" {
  for_each = var.set_delivery_reverse_dns ? var.delivery_allocation_ids : {}

  allocation_id = each.value
  domain_name   = var.hostname

  depends_on = [aws_route53_record.hostname]
}
