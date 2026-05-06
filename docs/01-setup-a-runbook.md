# Setup A Runbook (baseline)

## Cel
Postawić 3-node K3s cluster + zweryfikować że pod używa EC2 Instance Profile (baseline patterns).

## Etapy

### 1. Terraform init (1x)

```bash
cd terraform/01-baseline
terraform init
```

### 2. Terraform plan + apply

```bash
terraform plan -out=plan.tfplan
# zerknij na plan, sprawdz czy nic dziwnego
terraform apply plan.tfplan
```

Czas apply: ~5-7 min (VPC + EC2 launch + EIP allocation).
Po apply EC2 nodes potrzebują kolejne ~3-5 min na cloud-init (K3s install + workers join).

### 3. Sprawdz że K3s zaczął działać

```bash
# Z poziomu ~/Documents/Company/lab-irsa-benchmark/
CP_EIP=$(cd terraform/01-baseline && terraform output -raw cp_eip)

# SSH na CP, sprawdz logi cloud-init
ssh -i ~/.ssh/id_rsa ubuntu@$CP_EIP "sudo tail -50 /var/log/user-data.log"

# Workers powinny dolaczyc po ~2-3 min od CP ready
ssh -i ~/.ssh/id_rsa ubuntu@$CP_EIP "sudo kubectl get nodes -o wide"
```

Oczekiwany output (po ~5-8 min od apply):
```
NAME                  STATUS   ROLES                  AGE   VERSION
ip-10-50-1-10         Ready    control-plane,master   3m    v1.35.4+k3s1
ip-10-50-1-20         Ready    <none>                 1m    v1.35.4+k3s1
ip-10-50-1-21         Ready    <none>                 1m    v1.35.4+k3s1
```

### 4. Pobierz kubeconfig

```bash
bash scripts/01-fetch-kubeconfig.sh
export KUBECONFIG=$(pwd)/kubeconfig

kubectl get nodes
# powinno dzialac z laptopa
```

### 5. Test pod (Setup A)

```bash
bash scripts/02-test-baseline.sh
```

Oczekiwany output:
```
=== sts:GetCallerIdentity ===
{
  "UserId": "AROAXXXXXXXX:i-XXXX",
  "Account": "498127364509",
  "Arn": "arn:aws:sts::498127364509:assumed-role/lab-irsa-lab-k3s-node/i-XXXX"
}

Expected ARN format: arn:aws:sts::ACCT:assumed-role/lab-irsa-lab-k3s-node/i-XXXX
```

**Jeśli widzisz ten ARN - Setup A działa.** Pod fallbackuje do Instance Profile (przez IMDSv2).

### 6. Acceptance criteria

- [ ] 3 nodes Ready
- [ ] Pod returns `arn:aws:sts::498127364509:assumed-role/lab-irsa-lab-k3s-node/...`
- [ ] `aws s3 ls` wykonuje się bez błędu
- [ ] CloudTrail loguje `sts:AssumeRole` z `aws:userid = AROXXXX:...`

### 7. Cleanup po Setup A

NIE usuwamy infry teraz - Setup B/C/D używają tego samego klastra.
Tylko `kubectl delete pod aws-test-baseline`.

## Troubleshooting

### CP nie ma kubectl
```bash
ssh -i ~/.ssh/id_rsa ubuntu@$CP_EIP "sudo journalctl -u k3s -n 100"
```

### Workers nie dołączają
```bash
WORKER_EIP=$(cd terraform/01-baseline && terraform output -json worker_eips | jq -r '.[0]')
ssh -i ~/.ssh/id_rsa ubuntu@$WORKER_EIP "sudo journalctl -u k3s-agent -n 100"
```

### Pod test fails - "Unable to locate credentials"
Pod nie potrafi dotrzeć do IMDSv2. K3s/flannel może blokować. Sprawdź:
```bash
kubectl exec aws-test-baseline -- curl -s http://169.254.169.254/latest/meta-data/iam/info
# Powinno zwrocic IAM info dla instance profile
```
