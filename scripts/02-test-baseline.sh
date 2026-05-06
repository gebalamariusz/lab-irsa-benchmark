#!/bin/bash
# ============================================================
# Test Setup A: pod używający Instance Profile (baseline)
# ============================================================
set -e

cd "$(dirname "$0")/.."

if [ -z "$KUBECONFIG" ]; then
  export KUBECONFIG="$(pwd)/kubeconfig"
fi

echo "=== Setup A: Instance Profile baseline ==="
echo ""

# Mierzymy czas: od kubectl apply do pierwszego successful sts call
START_NS=$(date +%s%N)

kubectl apply -f k8s/pod-test-baseline.yaml

echo "Waiting for pod ready..."
kubectl wait --for=condition=Ready pod/aws-test-baseline --timeout=120s

echo ""
echo "=== sts:GetCallerIdentity ==="
kubectl exec aws-test-baseline -- aws sts get-caller-identity

END_NS=$(date +%s%N)
ELAPSED_MS=$(( (END_NS - START_NS) / 1000000 ))

echo ""
echo "=== Setup A test (Instance Profile baseline) ==="
echo "Elapsed (apply -> first STS OK): ${ELAPSED_MS}ms"
echo ""
echo "Expected ARN format: arn:aws:sts::ACCT:assumed-role/lab-irsa-lab-k3s-node/i-XXXX"
echo ""
echo "=== s3:ListAllMyBuckets test ==="
kubectl exec aws-test-baseline -- aws s3 ls

echo ""
echo "=== Cleanup ==="
echo "kubectl delete pod aws-test-baseline"
