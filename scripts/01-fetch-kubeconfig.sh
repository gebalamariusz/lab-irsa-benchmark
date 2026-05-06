#!/bin/bash
# ============================================================
# Pobiera kubeconfig z K3s CP, zamienia 127.0.0.1 na EIP CP
# ============================================================
set -e

cd "$(dirname "$0")/.."

CP_EIP=$(cd terraform/01-baseline && terraform output -raw cp_eip)
echo "Control plane EIP: $CP_EIP"

echo "Fetching kubeconfig..."
scp -i ~/.ssh/id_rsa -o StrictHostKeyChecking=no \
  ubuntu@$CP_EIP:/etc/rancher/k3s/k3s.yaml \
  ./kubeconfig

echo "Patching server URL..."
sed -i.bak "s|127.0.0.1|$CP_EIP|g" ./kubeconfig
rm -f ./kubeconfig.bak

echo "Setting KUBECONFIG..."
export KUBECONFIG="$(pwd)/kubeconfig"
echo "Run: export KUBECONFIG=$(pwd)/kubeconfig"

echo "Testing connection..."
kubectl get nodes -o wide

echo ""
echo "=== Kubeconfig saved to: ./kubeconfig ==="
echo "=== To use: export KUBECONFIG=$(pwd)/kubeconfig ==="
