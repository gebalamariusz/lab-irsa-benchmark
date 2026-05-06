data "http" "my_ip" {
  url = "https://api.ipify.org"
}

locals {
  my_ip_cidr = "${chomp(data.http.my_ip.response_body)}/32"

  ssh_public_key = file(pathexpand(var.ssh_public_key_path))

  # SSM Parameter Store path for K3s join token (CP write, workers read)
  ssm_token_param = "/${var.name}/${var.environment}/k3s-token"
}
