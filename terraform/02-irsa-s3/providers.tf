provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(var.tags, {
      Project   = "irsa-benchmark"
      Setup     = "B-irsa-s3-public"
      Owner     = "mariusz"
      ManagedBy = "terraform"
    })
  }
}
