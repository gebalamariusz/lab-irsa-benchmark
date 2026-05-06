################################################################################
# VPC
################################################################################

module "vpc" {
  source  = "gebalamariusz/vpc/aws"
  version = "~> 1.0"

  name        = var.name
  environment = var.environment
  cidr_block  = var.vpc_cidr

  create_vpc           = true
  create_igw           = true
  enable_dns_support   = true
  enable_dns_hostnames = true
}

################################################################################
# Subnets
################################################################################

module "subnets" {
  source  = "gebalamariusz/subnets/aws"
  version = "~> 1.1"

  name        = var.name
  environment = var.environment
  vpc_id      = module.vpc.vpc_id

  subnets = {
    (var.subnet_cidr) = {
      az     = var.az
      tier   = "public"
      public = false # PA-style: zostawiamy false, EIP zamiast auto-assign
    }
  }

  create_route_table_per_tier = true
}

################################################################################
# Routes (public → IGW)
################################################################################

module "routes" {
  source  = "gebalamariusz/routes/aws"
  version = "~> 1.0"

  routes = {
    "public-to-igw" = {
      route_table_id         = module.subnets.route_table_ids_by_tier["public"]
      destination_cidr_block = "0.0.0.0/0"
      gateway_id             = module.vpc.internet_gateway_id
    }
  }
}

################################################################################
# Security Group
################################################################################

module "security_groups" {
  source  = "gebalamariusz/security-group/aws"
  version = "~> 1.0"

  name        = var.name
  environment = var.environment
  vpc_id      = module.vpc.vpc_id

  security_groups = {
    "k3s" = {
      description = "K3s cluster lockdown to Mariusz IP"

      ingress = [
        {
          port        = 22
          protocol    = "tcp"
          cidr_blocks = [local.my_ip_cidr]
          description = "SSH from Mariusz laptop"
        },
        {
          port        = 6443
          protocol    = "tcp"
          cidr_blocks = [local.my_ip_cidr]
          description = "K8s API from Mariusz laptop"
        },
        {
          port        = 443
          protocol    = "tcp"
          cidr_blocks = [local.my_ip_cidr]
          description = "HTTPS from Mariusz laptop"
        },
        {
          port        = -1
          protocol    = "-1"
          cidr_blocks = [var.vpc_cidr]
          description = "Internal cluster traffic"
        }
      ]

      egress = [
        {
          port        = -1
          protocol    = "-1"
          cidr_blocks = ["0.0.0.0/0"]
          description = "All outbound for image pulls + AWS APIs"
        }
      ]
    }
  }
}
