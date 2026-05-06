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
  description = "Globally-unique S3 bucket name dla OIDC discovery"
  type        = string
  # ZMIEN to gdy bucket already exists (S3 names sa global)
  default = "lab-irsa-mariusz-oidc-public-2026"
}

variable "namespace" {
  description = "K8s namespace dla pod test"
  default     = "default"
}

variable "service_account" {
  description = "K8s ServiceAccount name dla pod test"
  default     = "irsa-test-s3-sa"
}

variable "tags" {
  type    = map(string)
  default = {}
}
