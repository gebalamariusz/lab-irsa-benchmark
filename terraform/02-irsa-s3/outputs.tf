output "oidc_issuer" {
  description = "OIDC issuer URL (use w K3s flag service-account-issuer)"
  value       = local.oidc_issuer
}

output "oidc_provider_arn" {
  description = "AWS IAM OIDC Provider ARN"
  value       = aws_iam_openid_connect_provider.k3s_s3.arn
}

output "irsa_role_arn" {
  description = "IAM Role ARN dla pod testu (annotation eks.amazonaws.com/role-arn)"
  value       = aws_iam_role.irsa_pod.arn
}

output "service_account_name" {
  description = "K8s ServiceAccount name (do attachowania do pod)"
  value       = var.service_account
}

output "namespace" {
  description = "K8s namespace dla pod testu"
  value       = var.namespace
}

output "bucket_name" {
  description = "S3 bucket name (OIDC discovery + JWKS)"
  value       = aws_s3_bucket.oidc.id
}

output "openid_configuration_url" {
  description = "Full URL do openid-configuration"
  value       = "${local.oidc_issuer}/.well-known/openid-configuration"
}

output "jwks_url" {
  description = "Full URL do JWKS"
  value       = "${local.oidc_issuer}/openid/v1/jwks"
}
