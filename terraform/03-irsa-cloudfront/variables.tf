variable "aws_region" {
  default = "eu-central-1"
}

variable "name" {
  default = "lab-irsa"
}

variable "environment" {
  default = "lab"
}

variable "bucket_name" {
  description = "S3 bucket name (privatne, OAC dostep przez CloudFront)"
  default     = "lab-irsa-mariusz-oidc-private-2026"
}

variable "domain_name" {
  description = "Custom domain dla CloudFront alias"
  default     = "oidc.lab.haitmg.pl"
}

variable "namespace" {
  default = "default"
}

variable "service_account" {
  default = "irsa-test-cf-sa"
}

variable "tags" {
  type    = map(string)
  default = {}
}
