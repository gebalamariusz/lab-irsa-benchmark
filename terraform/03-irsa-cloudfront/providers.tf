provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(var.tags, {
      Project   = "irsa-benchmark"
      Setup     = "C-irsa-cloudfront"
      Owner     = "mariusz"
      ManagedBy = "terraform"
    })
  }
}

# CloudFront wymaga ACM cert w us-east-1!
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = merge(var.tags, {
      Project   = "irsa-benchmark"
      Setup     = "C-irsa-cloudfront"
      Owner     = "mariusz"
      ManagedBy = "terraform"
    })
  }
}
