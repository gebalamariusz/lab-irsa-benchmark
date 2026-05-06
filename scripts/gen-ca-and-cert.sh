#!/bin/bash
# Generate self-signed CA + pod cert dla IAM Roles Anywhere
set -e

cd "$(dirname "$0")/.."
mkdir -p ca
cd ca

echo "[*] Generating self-signed CA (10 years validity)..."
openssl genrsa -out ca.key 4096
openssl req -x509 -new -nodes -key ca.key -sha256 -days 3650 \
  -out ca.crt \
  -subj "/CN=lab-irsa-benchmark-ca/O=HAIT/C=PL"
echo "[+] ca.crt + ca.key"

echo ""
echo "[*] Generating pod cert (90 days, CN=lab-pod-1)..."
openssl genrsa -out pod-cert.key 2048
openssl req -new -key pod-cert.key -out pod-cert.csr \
  -subj "/CN=lab-pod-1/O=HAIT/C=PL"

openssl x509 -req -in pod-cert.csr -CA ca.crt -CAkey ca.key \
  -CAcreateserial -out pod-cert.crt -days 90 -sha256
echo "[+] pod-cert.crt + pod-cert.key"

echo ""
echo "[*] Verify chain..."
openssl verify -CAfile ca.crt pod-cert.crt

echo ""
echo "[+] CA + cert ready in ca/ directory"
ls -la
