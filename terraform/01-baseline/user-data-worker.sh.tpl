#!/bin/bash
set -ex
exec > /var/log/user-data.log 2>&1

# ============================================================
# K3s worker bootstrap
# Polluje SSM token od CP, dolacza do klastra
# ============================================================

apt-get update
apt-get install -y curl unzip

# AWS CLI v2 (Ubuntu 24.04 nie ma awscli w apt - v1 deprecated)
curl -sSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp
/tmp/aws/install
rm -rf /tmp/aws /tmp/awscliv2.zip

# Wait for K3s token in SSM (CP must finish init first)
echo "Waiting for K3s token in SSM..."
RETRIES=0
MAX_RETRIES=60
until TOKEN=$(aws ssm get-parameter \
  --region ${aws_region} \
  --name "${ssm_token_param}" \
  --with-decryption \
  --query 'Parameter.Value' \
  --output text 2>/dev/null); do

  RETRIES=$((RETRIES + 1))
  if [ $RETRIES -ge $MAX_RETRIES ]; then
    echo "Timeout waiting for K3s token ($MAX_RETRIES retries)"
    exit 1
  fi
  echo "Token not ready yet (retry $RETRIES/$MAX_RETRIES), waiting 10s..."
  sleep 10
done

echo "Got K3s token, installing agent..."

# Install K3s agent, point to CP via PRIVATE IP (cluster traffic stays in VPC)
curl -sfL https://get.k3s.io | \
  INSTALL_K3S_VERSION=${k3s_version} \
  K3S_URL=https://${cp_private_ip}:6443 \
  K3S_TOKEN="$TOKEN" \
  sh -

echo "=== K3s agent ready ==="
