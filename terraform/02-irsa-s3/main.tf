################################################################################
# Setup B: IRSA via S3 public bucket
#
# Architektura:
#   K3s API server signs SA tokens RSA private key
#   Public key (JWKS) hosted w S3 public bucket
#   AWS IAM OIDC Provider points to S3 URL
#   Pod ma annotation -> webhook (lub manual) wstrzykuje AWS env vars
#   AWS SDK woła STS:AssumeRoleWithWebIdentity przez SA token
################################################################################

data "aws_caller_identity" "current" {}

locals {
  # OIDC issuer URL = S3 bucket REST endpoint
  oidc_issuer = "https://${var.bucket_name}.s3.${var.aws_region}.amazonaws.com"
}

################################################################################
# S3 bucket dla OIDC discovery (PUBLIC - smell, intentional w Setup B)
################################################################################

resource "aws_s3_bucket" "oidc" {
  bucket = var.bucket_name

  tags = {
    Name        = "${var.name}-${var.environment}-oidc-public"
    Description = "OIDC discovery dla K3s IRSA - public bucket smell"
  }
}

resource "aws_s3_bucket_ownership_controls" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  rule {
    object_ownership = "BucketOwnerPreferred"
  }
}

resource "aws_s3_bucket_public_access_block" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_policy" "oidc_public" {
  bucket = aws_s3_bucket.oidc.id

  depends_on = [aws_s3_bucket_public_access_block.oidc]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowPublicRead"
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.oidc.arn}/*"
    }]
  })
}

################################################################################
# Upload OIDC discovery + JWKS (pliki generowane lokalnie przez Python script)
################################################################################

resource "aws_s3_object" "oidc_config" {
  bucket       = aws_s3_bucket.oidc.id
  key          = ".well-known/openid-configuration"
  source       = "${path.module}/../../keys/openid-configuration.json"
  content_type = "application/json"
  etag         = filemd5("${path.module}/../../keys/openid-configuration.json")
}

resource "aws_s3_object" "oidc_jwks" {
  bucket       = aws_s3_bucket.oidc.id
  key          = "openid/v1/jwks"
  source       = "${path.module}/../../keys/jwks.json"
  content_type = "application/json"
  etag         = filemd5("${path.module}/../../keys/jwks.json")
}

################################################################################
# AWS IAM OIDC Provider - rejestrujemy K3s issuer w AWS IAM
################################################################################

# Pobierz thumbprint S3 TLS cert dynamically
data "tls_certificate" "s3_oidc" {
  url = local.oidc_issuer
}

resource "aws_iam_openid_connect_provider" "k3s_s3" {
  url             = local.oidc_issuer
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.s3_oidc.certificates[0].sha1_fingerprint]

  # Wymaga aby pliki byly juz w S3 (zeby tls fingerprint sie zgodzil)
  depends_on = [
    aws_s3_object.oidc_config,
    aws_s3_object.oidc_jwks,
  ]
}

################################################################################
# IAM Role dla pod testu
################################################################################

resource "aws_iam_role" "irsa_pod" {
  name = "${var.name}-${var.environment}-irsa-pod-s3"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.k3s_s3.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          # OIDC URL bez https:// jako prefix dla condition keys
          "${replace(local.oidc_issuer, "https://", "")}:sub" = "system:serviceaccount:${var.namespace}:${var.service_account}"
          "${replace(local.oidc_issuer, "https://", "")}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_policy" "irsa_pod" {
  name = "${var.name}-${var.environment}-irsa-pod-s3"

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
