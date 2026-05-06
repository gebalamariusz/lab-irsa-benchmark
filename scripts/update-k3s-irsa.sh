#!/bin/bash
# ============================================================
# Update K3s server config dla IRSA self-hosted
# Args:
#   $1 = OIDC issuer URL (np. https://bucket.s3.region.amazonaws.com)
# ============================================================
set -e

if [ -z "$1" ]; then
  echo "Usage: $0 <OIDC_ISSUER_URL>"
  exit 1
fi

ISSUER_URL="$1"

# Backup current config
sudo cp /etc/rancher/k3s/config.yaml /etc/rancher/k3s/config.yaml.bak

# Append IRSA flagi (zamiast nadpisywac)
sudo tee /etc/rancher/k3s/config.yaml > /dev/null <<EOF
write-kubeconfig-mode: "0644"
tls-san:
  - "$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)"
  - "$(hostname -I | awk '{print $1}')"
disable:
  - traefik
kube-apiserver-arg:
  - "service-account-issuer=${ISSUER_URL}"
  - "service-account-signing-key-file=/etc/rancher/k3s/keys/sa-signer.key"
  - "service-account-key-file=/etc/rancher/k3s/keys/sa-signer.pub"
  - "api-audiences=sts.amazonaws.com,https://kubernetes.default.svc"
EOF

# Restart K3s
sudo systemctl restart k3s

# Wait for ready
echo "Waiting for K3s API server..."
until sudo kubectl get nodes 2>/dev/null; do
  sleep 2
done

echo ""
echo "K3s restarted z IRSA flags. Issuer: ${ISSUER_URL}"
sudo grep service-account-issuer /etc/rancher/k3s/config.yaml
