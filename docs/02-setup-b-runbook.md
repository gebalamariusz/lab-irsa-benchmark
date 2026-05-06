# Setup B Runbook (IRSA via S3 public bucket)

## Co robimy
1. Generujemy RSA keypair lokalnie (Python)
2. Tworzymy S3 public bucket + IAM OIDC Provider + IAM Role (Terraform)
3. Kopiujemy private key na K3s CP, updateujemy K3s config (issuer URL = S3)
4. Test pod z manualnym projected SA token (bez webhook)

## Komendy (sekwencyjnie)

```powershell
# Z root: lab-irsa-benchmark/
cd C:\Users\Mariusz\Documents\Company\lab-irsa-benchmark

# 1. Install Python dep
pip install cryptography

# 2. Wygeneruj klucze + JWKS + OIDC config
$ISSUER = "https://lab-irsa-mariusz-oidc-public-2026.s3.eu-central-1.amazonaws.com"
python scripts/gen-irsa-keys.py --issuer $ISSUER

# Powinno stworzyc keys/sa-signer.key, .pub, jwks.json, openid-configuration.json

# 3. Terraform apply (S3 + upload + IAM OIDC + IAM Role)
cd terraform/02-irsa-s3
terraform init
terraform apply
# wpisz "yes"

# 4. Kopiuj private key na K3s CP
$CP_EIP = terraform -chdir=. output -raw oidc_issuer
$CP_EIP = terraform -chdir=../01-baseline output -raw cp_eip
cd ../..

scp -i "$HOME\.ssh\id_rsa" keys/sa-signer.key keys/sa-signer.pub ubuntu@${CP_EIP}:/tmp/
ssh -i "$HOME\.ssh\id_rsa" ubuntu@${CP_EIP} "sudo mkdir -p /etc/rancher/k3s/keys && sudo mv /tmp/sa-signer.* /etc/rancher/k3s/keys/ && sudo chmod 600 /etc/rancher/k3s/keys/sa-signer.key"

# 5. Update K3s config - dodaj IRSA flagi + restart
$ISSUER_OUT = terraform -chdir=terraform/02-irsa-s3 output -raw oidc_issuer
ssh -i "$HOME\.ssh\id_rsa" ubuntu@${CP_EIP} "bash -s -- '$ISSUER_OUT'" < scripts/update-k3s-irsa.sh

# 6. Re-pobierz kubeconfig (cert sie zmienil po K3s restart)
scp -i "$HOME\.ssh\id_rsa" "ubuntu@${CP_EIP}:/etc/rancher/k3s/k3s.yaml" .\kubeconfig
(Get-Content .\kubeconfig) -replace '127\.0\.0\.1', $CP_EIP | Set-Content .\kubeconfig
$env:KUBECONFIG = "$(Get-Location)\kubeconfig"
kubectl get nodes

# 7. Apply pod test - replace ROLE_ARN_PLACEHOLDER
$ROLE_ARN = terraform -chdir=terraform/02-irsa-s3 output -raw irsa_role_arn
(Get-Content k8s/pod-test-irsa-s3.yaml) -replace 'ROLE_ARN_PLACEHOLDER', $ROLE_ARN | kubectl apply -f -

# 8. Wait + test
kubectl wait --for=condition=Ready pod/aws-test-irsa-s3 --timeout=120s
kubectl exec aws-test-irsa-s3 -- aws sts get-caller-identity

# Oczekiwane: arn:aws:sts::498127364509:assumed-role/lab-irsa-lab-irsa-pod-s3/...
# UWAGA: roznica vs Setup A - session name != instance ID!
```

## Acceptance criteria

- [ ] `curl https://<bucket>.s3.<region>.amazonaws.com/.well-known/openid-configuration` zwraca JSON
- [ ] `aws iam list-open-id-connect-providers` pokazuje nasz provider
- [ ] K3s z nowym issuer URL (sprawdz w config.yaml)
- [ ] Pod returns ARN `assumed-role/lab-irsa-lab-irsa-pod-s3/...` (NIE k3s-node!)
- [ ] CloudTrail loguje `AssumeRoleWithWebIdentity` z `aud=sts.amazonaws.com`

## Troubleshooting

### `terraform apply` fails na `tls_certificate` data source
S3 bucket musi byc reachable HTTPS przed lookup. Sprawdz:
```powershell
curl https://<bucket>.s3.<region>.amazonaws.com/.well-known/openid-configuration
```
Jesli 403/404: bucket policy nie applied. Re-apply.

### Pod test fails "Unable to load credentials"
Pod nie widzi env vars. Sprawdz:
```powershell
kubectl exec aws-test-irsa-s3 -- env | grep AWS
```
Powinno: AWS_ROLE_ARN, AWS_WEB_IDENTITY_TOKEN_FILE.

### Pod test fails "Token signing certificate not trusted"
Klucze nie sync. K3s podpisuje token kluczem A, JWKS w S3 ma klucz B. Re-deploy:
```powershell
# Re-generate keys, re-apply terraform, re-copy na CP, re-restart K3s
```

### `AssumeRoleWithWebIdentity` returns "InvalidIdentityToken"
Issuer w trust policy != issuer w token. Sprawdz K3s config issuer == TF issuer:
```bash
ssh ubuntu@$CP_EIP "sudo grep service-account-issuer /etc/rancher/k3s/config.yaml"
```

## Cleanup po Setup B

```powershell
# Pod
kubectl delete pod aws-test-irsa-s3
kubectl delete sa irsa-test-s3-sa

# AWS resources (S3 + OIDC + IAM)
cd terraform/02-irsa-s3
terraform destroy
```
