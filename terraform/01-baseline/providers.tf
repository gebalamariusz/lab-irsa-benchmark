provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(var.tags, {
      Project   = "irsa-benchmark"
      Setup     = "A-instance-profile"
      Owner     = "mariusz"
      ManagedBy = "terraform"
    })
  }
}
