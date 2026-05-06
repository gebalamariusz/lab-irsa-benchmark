provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(var.tags, {
      Project   = "irsa-benchmark"
      Setup     = "D-roles-anywhere"
      Owner     = "mariusz"
      ManagedBy = "terraform"
    })
  }
}
