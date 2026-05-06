variable "aws_region" {
  description = "AWS region for the lab"
  type        = string
  default     = "eu-central-1"
}

variable "name" {
  description = "Name prefix for all resources"
  type        = string
  default     = "lab-irsa"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "lab"
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.50.0.0/16"
}

variable "subnet_cidr" {
  description = "Public subnet CIDR"
  type        = string
  default     = "10.50.1.0/24"
}

variable "az" {
  description = "Availability Zone for nodes"
  type        = string
  default     = "eu-central-1a"
}

variable "instance_type" {
  description = "EC2 instance type for K3s nodes"
  type        = string
  default     = "t3.medium"
}

variable "k3s_version" {
  description = "K3s version to install"
  type        = string
  default     = "v1.35.4+k3s1"
}

variable "ssh_public_key_path" {
  description = "Path to SSH public key (laptop)"
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "tags" {
  description = "Additional tags for all resources"
  type        = map(string)
  default     = {}
}
