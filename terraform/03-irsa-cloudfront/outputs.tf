output "acm_validation_records" {
  description = "Rekordy CNAME do dodania w GoDaddy DNS dla ACM validation"
  value = {
    for dvo in aws_acm_certificate.oidc.domain_validation_options : dvo.domain_name => {
      name  = dvo.resource_record_name
      value = dvo.resource_record_value
      type  = dvo.resource_record_type
    }
  }
}

output "godaddy_validation_record_name" {
  description = "Wartość Name dla GoDaddy DNS (bez .haitmg.pl. suffix)"
  value = replace(
    [for dvo in aws_acm_certificate.oidc.domain_validation_options : dvo.resource_record_name][0],
    ".haitmg.pl.",
    ""
  )
}

output "godaddy_validation_record_value" {
  description = "Wartość Value dla GoDaddy DNS"
  value = [for dvo in aws_acm_certificate.oidc.domain_validation_options : dvo.resource_record_value][0]
}

output "cloudfront_domain" {
  description = "CloudFront default domain (dXXX.cloudfront.net) - jako CNAME target dla oidc.lab.haitmg.pl"
  value       = aws_cloudfront_distribution.oidc.domain_name
}

output "godaddy_cf_alias_record_name" {
  description = "Name dla GoDaddy CF alias record (bez .haitmg.pl)"
  value       = "oidc.lab"
}

output "oidc_issuer" {
  description = "OIDC issuer URL dla K3s flag"
  value       = local.oidc_issuer
}

output "oidc_provider_arn" {
  description = "AWS IAM OIDC Provider ARN"
  value       = try(aws_iam_openid_connect_provider.k3s_cf.arn, "(stworzy się w stage 2 po DNS validation)")
}

output "irsa_role_arn" {
  description = "IAM Role ARN dla pod testu"
  value       = try(aws_iam_role.irsa_pod.arn, "(stworzy się w stage 2)")
}

output "service_account_name" {
  value = var.service_account
}

output "namespace" {
  value = var.namespace
}
