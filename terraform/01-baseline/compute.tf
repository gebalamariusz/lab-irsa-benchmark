################################################################################
# AMI: Ubuntu 24.04 LTS noble (default w module ec2 Mariusza)
################################################################################

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

################################################################################
# SSH Key Pair (z laptopa)
################################################################################

resource "aws_key_pair" "lab" {
  key_name   = "${var.name}-${var.environment}"
  public_key = local.ssh_public_key
}

################################################################################
# EIPs (allocate first, associate later - chicken-and-egg z user_data)
################################################################################

resource "aws_eip" "cp" {
  domain = "vpc"
  tags   = { Name = "${var.name}-${var.environment}-cp-1" }
}

resource "aws_eip" "worker" {
  count = 2

  domain = "vpc"
  tags   = { Name = "${var.name}-${var.environment}-worker-${count.index + 1}" }
}

################################################################################
# Control Plane (1 instance)
################################################################################

resource "aws_instance" "k3s_cp" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = var.instance_type

  subnet_id                   = module.subnets.subnet_ids_by_tier["public"][0]
  vpc_security_group_ids      = [module.security_groups.security_group_ids["k3s"]]
  iam_instance_profile        = aws_iam_instance_profile.k3s_node.name
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = false

  user_data = templatefile("${path.module}/user-data-cp.sh.tpl", {
    aws_region      = var.aws_region
    k3s_version     = var.k3s_version
    cp_eip          = aws_eip.cp.public_ip
    cp_private_ip   = cidrhost(var.subnet_cidr, 10) # static, deterministic
    ssm_token_param = local.ssm_token_param
  })

  private_ip = cidrhost(var.subnet_cidr, 10) # 10.50.1.10

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.name}-${var.environment}-cp-1"
    Role = "control-plane"
  }
}

################################################################################
# Workers (2 instances)
################################################################################

resource "aws_instance" "k3s_worker" {
  count = 2

  ami           = data.aws_ami.ubuntu.id
  instance_type = var.instance_type

  subnet_id                   = module.subnets.subnet_ids_by_tier["public"][0]
  vpc_security_group_ids      = [module.security_groups.security_group_ids["k3s"]]
  iam_instance_profile        = aws_iam_instance_profile.k3s_node.name
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = false

  user_data = templatefile("${path.module}/user-data-worker.sh.tpl", {
    aws_region      = var.aws_region
    k3s_version     = var.k3s_version
    cp_private_ip   = aws_instance.k3s_cp.private_ip
    ssm_token_param = local.ssm_token_param
  })

  private_ip = cidrhost(var.subnet_cidr, 20 + count.index) # 10.50.1.20, 10.50.1.21

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = "${var.name}-${var.environment}-worker-${count.index + 1}"
    Role = "worker"
  }

  depends_on = [aws_instance.k3s_cp]
}

################################################################################
# EIP Associations (after instances exist)
################################################################################

resource "aws_eip_association" "cp" {
  instance_id   = aws_instance.k3s_cp.id
  allocation_id = aws_eip.cp.id
}

resource "aws_eip_association" "worker" {
  count = 2

  instance_id   = aws_instance.k3s_worker[count.index].id
  allocation_id = aws_eip.worker[count.index].id
}
