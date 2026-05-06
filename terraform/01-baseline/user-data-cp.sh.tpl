#!/bin/bash
set -ex
exec > /var/log/user-data.log 2>&1

# ============================================================
# K3s control plane bootstrap
# Trigger: cloud-init on first boot
# ============================================================

apt-get update
apt-get install -y curl unzip

# AWS CLI v2 (Ubuntu 24.04 nie ma awscli w apt - v1 deprecated)
curl -sSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp
/tmp/aws/install
rm -rf /tmp/aws /tmp/awscliv2.zip

# K3s config - tls-san MUSI byc DO install (cert generated podczas init)
mkdir -p /etc/rancher/k3s
cat > /etc/rancher/k3s/config.yaml <<'EOF'
write-kubeconfig-mode: "0644"
tls-san:
  - "${cp_eip}"
  - "${cp_private_ip}"
disable:
  - traefik
EOF

# Install K3s server (control plane)
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION=${k3s_version} sh -

# Wait for cluster to be ready
until kubectl get nodes 2>/dev/null; do
  echo "Waiting for K3s to be ready..."
  sleep 5
done

# Wait for token file
while [ ! -f /var/lib/rancher/k3s/server/node-token ]; do
  sleep 2
done

# Push join token to SSM Parameter Store (workers will read)
TOKEN=$(cat /var/lib/rancher/k3s/server/node-token)
aws ssm put-parameter \
  --region ${aws_region} \
  --name "${ssm_token_param}" \
  --value "$TOKEN" \
  --type SecureString \
  --overwrite

# Production-grade taint na CP (NoSchedule, mimicks production EKS)
kubectl taint nodes --all node-role.kubernetes.io/control-plane=:NoSchedule || true

# Print cluster info
kubectl cluster-info
kubectl get nodes -o wide

echo "=== K3s control plane ready ==="
