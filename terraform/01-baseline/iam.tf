################################################################################
# IAM Role + Instance Profile dla K3s nodes
#
# Setup A baseline: rola attached do EC2 da podom uprawnienia AWS
# (przez fallback IMDSv2 w AWS SDK).
#
# Permissions:
# - SSM PutParameter/GetParameter dla token sharing CP <-> workers
# - sts:GetCallerIdentity dla pod test
# - s3:ListAllMyBuckets jako "real test action"
################################################################################

resource "aws_iam_role" "k3s_node" {
  name = "${var.name}-${var.environment}-k3s-node"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_policy" "k3s_node" {
  name = "${var.name}-${var.environment}-k3s-node"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "TestPodPermissions"
        Effect = "Allow"
        Action = [
          "s3:ListAllMyBuckets",
          "sts:GetCallerIdentity"
        ]
        Resource = "*"
      },
      {
        Sid    = "K3sTokenSharing"
        Effect = "Allow"
        Action = [
          "ssm:PutParameter",
          "ssm:GetParameter"
        ]
        Resource = "arn:aws:ssm:${var.aws_region}:*:parameter${local.ssm_token_param}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "k3s_node" {
  role       = aws_iam_role.k3s_node.name
  policy_arn = aws_iam_policy.k3s_node.arn
}

resource "aws_iam_instance_profile" "k3s_node" {
  name = "${var.name}-${var.environment}-k3s-node"
  role = aws_iam_role.k3s_node.name
}
