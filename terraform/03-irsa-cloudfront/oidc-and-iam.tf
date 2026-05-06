################################################################################
# Stage 2: ACM validation + IAM OIDC Provider + IAM Role
#
# Wymaga: rekordy CNAME w GoDaddy:
#   1. ACM validation: _xxxx.lab → xxxx.acm-validations.aws
#   2. CF alias:       oidc.lab  → dXXX.cloudfront.net
# Plus DNS propagation (~5-30 min)
################################################################################

# ACM validation - blokuje aż status ISSUED (DNS validated)
resource "aws_acm_certificate_validation" "oidc" {
  provider = aws.us_east_1

  certificate_arn = aws_acm_certificate.oidc.arn

  timeouts {
    create = "30m"
  }
}

# AWS IAM OIDC Provider - data source wymaga reachable HTTPS oidc.lab.haitmg.pl
data "tls_certificate" "cf_oidc" {
  url = local.oidc_issuer

  depends_on = [
    aws_acm_certificate_validation.oidc,
    aws_cloudfront_distribution.oidc,
  ]
}

resource "aws_iam_openid_connect_provider" "k3s_cf" {
  url             = local.oidc_issuer
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.cf_oidc.certificates[0].sha1_fingerprint]
}

################################################################################
# IAM Role dla pod testu (Setup C - oddzielna od Setup B)
################################################################################

resource "aws_iam_role" "irsa_pod" {
  name = "${var.name}-${var.environment}-irsa-pod-cf"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.k3s_cf.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${var.domain_name}:sub" = "system:serviceaccount:${var.namespace}:${var.service_account}"
          "${var.domain_name}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_policy" "irsa_pod" {
  name = "${var.name}-${var.environment}-irsa-pod-cf"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:ListAllMyBuckets",
        "sts:GetCallerIdentity"
      ]
      Resource = "*"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "irsa_pod" {
  role       = aws_iam_role.irsa_pod.name
  policy_arn = aws_iam_policy.irsa_pod.arn
}
