output "cp_eip" {
  description = "Public IP of K3s control plane"
  value       = aws_eip.cp.public_ip
}

output "cp_private_ip" {
  description = "Private IP of K3s control plane (cluster internal)"
  value       = aws_instance.k3s_cp.private_ip
}

output "worker_eips" {
  description = "Public IPs of K3s workers"
  value       = [for eip in aws_eip.worker : eip.public_ip]
}

output "worker_private_ips" {
  description = "Private IPs of K3s workers"
  value       = [for w in aws_instance.k3s_worker : w.private_ip]
}

output "ssh_command_cp" {
  description = "SSH command to control plane"
  value       = "ssh -i ~/.ssh/id_rsa ubuntu@${aws_eip.cp.public_ip}"
}

output "ssh_commands_workers" {
  description = "SSH commands to workers"
  value       = [for eip in aws_eip.worker : "ssh -i ~/.ssh/id_rsa ubuntu@${eip.public_ip}"]
}

output "kubeconfig_fetch_command" {
  description = "Command to fetch kubeconfig from CP"
  value       = "scp -i ~/.ssh/id_rsa ubuntu@${aws_eip.cp.public_ip}:/etc/rancher/k3s/k3s.yaml ./kubeconfig && sed -i 's/127.0.0.1/${aws_eip.cp.public_ip}/g' ./kubeconfig"
}

output "ssm_token_param" {
  description = "SSM Parameter Store path for K3s join token"
  value       = local.ssm_token_param
}

output "iam_role_arn" {
  description = "IAM Role ARN attached to K3s nodes (Setup A baseline)"
  value       = aws_iam_role.k3s_node.arn
}

output "iam_instance_profile" {
  description = "Instance Profile name"
  value       = aws_iam_instance_profile.k3s_node.name
}
