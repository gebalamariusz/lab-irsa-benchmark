variable "aws_region" {
  default = "eu-central-1"
}

variable "name" {
  default = "lab-irsa"
}

variable "environment" {
  default = "lab"
}

variable "ca_cert_path" {
  description = "Path to self-signed CA cert PEM (z ca/ folder)"
  default     = "../../ca/ca.crt"
}

variable "pod_common_name" {
  description = "CN w pod cert (matchowane w trust policy condition)"
  default     = "lab-pod-1"
}

variable "tags" {
  type    = map(string)
  default = {}
}
