################################################################################
# Setup D: IAM Roles Anywhere + self-signed CA
#
# Architektura (zupelnie inny paradigm niz IRSA):
#   - openssl self-signed CA (free, vs AWS Private CA $50/mc)
#   - CA wystawia client cert dla pod (CN=lab-pod-1)
#   - AWS Trust Anchor akceptuje certs podpisane przez nasz CA
#   - Profile + Role definiuja ktory cert moze assume jaka role
#   - Pod ma sidecar aws_signing_helper ktory serwuje IMDSv2-like endpoint
#   - Aws-cli woła localhost:9911 (myslec ze to IMDSv2) → helper robi
#     CreateSession z SigV4a → temp creds
################################################################################

data "aws_caller_identity" "current" {}

################################################################################
# Trust Anchor - rejestruje nasz CA cert w AWS
################################################################################

resource "aws_rolesanywhere_trust_anchor" "lab_ca" {
  name = "${var.name}-${var.environment}-ca"

  source {
    source_data {
      x509_certificate_data = file(var.ca_cert_path)
    }
    source_type = "CERTIFICATE_BUNDLE"
  }

  enabled = true
}

################################################################################
# IAM Role - z trust policy dla rolesanywhere service
################################################################################

resource "aws_iam_role" "ra_pod" {
  name = "${var.name}-${var.environment}-roles-anywhere-pod"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "rolesanywhere.amazonaws.com" }
      Action = [
        "sts:AssumeRole",
        "sts:TagSession",
        "sts:SetSourceIdentity"
      ]
      Condition = {
        StringEquals = {
          # Mozna scopowac per CN cert (only certs z CN=lab-pod-1 moga assume)
          "aws:PrincipalTag/x509Subject/CN" = var.pod_common_name
        }
        ArnEquals = {
          "aws:SourceArn" = aws_rolesanywhere_trust_anchor.lab_ca.arn
        }
      }
    }]
  })
}

resource "aws_iam_policy" "ra_pod" {
  name = "${var.name}-${var.environment}-roles-anywhere-pod"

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

resource "aws_iam_role_policy_attachment" "ra_pod" {
  role       = aws_iam_role.ra_pod.name
  policy_arn = aws_iam_policy.ra_pod.arn
}

################################################################################
# Profile - definiuje sesje (durations, source identity, role mapping)
################################################################################

resource "aws_rolesanywhere_profile" "lab_pod" {
  name             = "${var.name}-${var.environment}-pod-profile"
  role_arns        = [aws_iam_role.ra_pod.arn]
  enabled          = true
  duration_seconds = 3600 # 1h sessions, refresh by helper
}
