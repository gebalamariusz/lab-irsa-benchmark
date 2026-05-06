################################################################################
# Stage 1: ACM cert + S3 prywatny + CloudFront distribution
#
# Mariusz najpierw apply -target tych resources (~3 min)
# Po apply: dodaje 2 CNAME w GoDaddy (validation + alias), czeka DNS propagation
# Potem apply pełny (validation + OIDC + IAM role - sekcja stage 2)
################################################################################

data "aws_caller_identity" "current" {}

locals {
  oidc_issuer = "https://${var.domain_name}"
}

################################################################################
# ACM cert (us-east-1, CloudFront requirement)
################################################################################

resource "aws_acm_certificate" "oidc" {
  provider = aws.us_east_1

  domain_name       = var.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = {
    Name = "${var.name}-${var.environment}-oidc-cert"
  }
}

################################################################################
# S3 bucket - prywatny (OAC z CloudFront jako jedyny reader)
################################################################################

resource "aws_s3_bucket" "oidc" {
  bucket = var.bucket_name

  tags = {
    Name = "${var.name}-${var.environment}-oidc-private"
  }
}

resource "aws_s3_bucket_public_access_block" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

################################################################################
# CloudFront Origin Access Control (OAC) - modern replacement dla OAI
################################################################################

resource "aws_cloudfront_origin_access_control" "oidc" {
  name                              = "${var.name}-${var.environment}-oidc-oac"
  description                       = "OAC dla OIDC discovery bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

################################################################################
# CloudFront distribution
################################################################################

resource "aws_cloudfront_distribution" "oidc" {
  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = ""
  aliases             = [var.domain_name]
  comment             = "OIDC discovery dla K3s IRSA - Setup C"

  origin {
    domain_name              = aws_s3_bucket.oidc.bucket_regional_domain_name
    origin_id                = "s3-oidc"
    origin_access_control_id = aws_cloudfront_origin_access_control.oidc.id
  }

  default_cache_behavior {
    target_origin_id       = "s3-oidc"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]

    # Managed-CachingOptimized policy
    cache_policy_id = "658327ea-f89d-4fab-a63d-7e88639e58f6"
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.oidc.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  depends_on = [aws_acm_certificate_validation.oidc]

  tags = {
    Name = "${var.name}-${var.environment}-oidc-cf"
  }
}

################################################################################
# S3 bucket policy - tylko CloudFront (przez OAC) ma read
################################################################################

resource "aws_s3_bucket_policy" "oidc_cf_only" {
  bucket = aws_s3_bucket.oidc.id

  depends_on = [aws_cloudfront_distribution.oidc]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowCloudFrontServicePrincipalReadOnly"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.oidc.arn}/*"
      Condition = {
        StringEquals = {
          "AWS:SourceArn" = aws_cloudfront_distribution.oidc.arn
        }
      }
    }]
  })
}

################################################################################
# Upload OIDC discovery + JWKS (od Setup B - ale z innym issuer URL!)
# UWAGA: trzeba regenerować klucze z nowym issuer URL przed apply
################################################################################

resource "aws_s3_object" "oidc_config" {
  bucket       = aws_s3_bucket.oidc.id
  key          = ".well-known/openid-configuration"
  source       = "${path.module}/../../keys-cf/openid-configuration.json"
  content_type = "application/json"
  etag         = filemd5("${path.module}/../../keys-cf/openid-configuration.json")
}

resource "aws_s3_object" "oidc_jwks" {
  bucket       = aws_s3_bucket.oidc.id
  key          = "openid/v1/jwks"
  source       = "${path.module}/../../keys-cf/jwks.json"
  content_type = "application/json"
  etag         = filemd5("${path.module}/../../keys-cf/jwks.json")
}
