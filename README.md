# lab-irsa-benchmark

> Hands-on benchmark of 4 AWS authentication methods for self-hosted K3s on EC2.
> Companion code repository for the blog post:
> **[K3s on AWS in 2026: 4 IAM auth methods benchmarked](https://haitmg.pl/blog/self-hosted-k3s-aws-auth-benchmark/)**

## What's in this repo

Four Terraform stacks plus K8s manifests, benchmark scripts, and helper utilities to reproduce the post on your own AWS account:

| Setup | Description | Folder |
|-------|-------------|--------|
| A | EC2 Instance Profile (baseline) | `terraform/01-baseline` |
| B | IRSA via S3 public bucket | `terraform/02-irsa-s3` |
| C | IRSA via CloudFront + custom domain | `terraform/03-irsa-cloudfront` |
| D | IAM Roles Anywhere + self-signed CA | `terraform/04-roles-anywhere` |

## Benchmark results (10 runs per setup)

| Setup | Median | p95 | Mean |
|-------|--------|-----|------|
| A Instance Profile | 3.37 s | 4.75 s | 3.12 s |
| B IRSA-S3 (public) | 2.62 s | 3.69 s | 2.88 s |
| C IRSA-CloudFront | 4.01 s | 13.68 s | 5.69 s |
| D Roles Anywhere | 6.24 s | 8.08 s | 6.27 s |

Raw CSVs: [`benchmark/`](benchmark/). See blog post for failure scenarios, cost analysis, and decision matrix.

## Architecture

![K3s pod to AWS authentication architecture - 4 setups compared: Instance Profile, IRSA via S3, IRSA via CloudFront, IAM Roles Anywhere](docs/images/k3s-aws-auth-architecture.png)

All four ultimately call AWS STS. The difference is *what AWS validates* (IMDSv2 token vs OIDC JWT vs X.509 cert) and *where the trust anchor sits*.

## Cold start benchmark

![Cold start benchmark chart: median, mean, p95 across 4 setups, showing Setup C bimodal CloudFront cold cache outliers](docs/images/k3s-aws-auth-cold-start-benchmark.png)

## Prerequisites

- AWS account with IAM admin permissions (you'll create OIDC providers, IAM roles, Trust Anchors)
- Terraform `>= 1.9`
- `kubectl >= 1.30`
- `openssl >= 3.0` (older versions miss extensions AWS Roles Anywhere requires)
- `aws-cli >= 2.18`
- `python3 >= 3.10` (for `gen-irsa-keys.py`, requires `cryptography` package)
- For Setup C only: a domain you control with DNS access (the post uses GoDaddy CNAMEs)
- ~$3-5 to spend on EC2 if you run all 4 setups for a few hours

## Quick start

### 1. Setup A - cluster baseline (~6 min)

```bash
cd terraform/01-baseline
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars - at minimum set ssh_public_key_path

terraform init
terraform apply
# Wait ~5-7 min for cloud-init to finish K3s install
```

After apply, fetch kubeconfig:
```bash
bash ../../scripts/01-fetch-kubeconfig.sh
export KUBECONFIG=$(pwd)/../../kubeconfig
kubectl get nodes
```

Test pod (Instance Profile fallback):
```bash
bash ../../scripts/02-test-baseline.sh
# Expected ARN: arn:aws:sts::ACCT:assumed-role/lab-irsa-lab-k3s-node/i-XXXX
```

### 2. Setup B - IRSA via S3 public bucket (~3 min)

```bash
# Generate K3s SA signing keypair + JWKS + OIDC discovery
pip install cryptography
python scripts/gen-irsa-keys.py \
  --issuer "https://YOUR-BUCKET.s3.eu-central-1.amazonaws.com" \
  --output keys

cd terraform/02-irsa-s3
# Edit variables.tf or terraform.tfvars to set bucket_name (must be globally unique)
terraform init
terraform apply

# Copy signing key to K3s control plane
CP_EIP=$(terraform -chdir=../01-baseline output -raw cp_eip)
scp -i ~/.ssh/id_rsa keys/sa-signer.key keys/sa-signer.pub ubuntu@$CP_EIP:/tmp/
ssh -i ~/.ssh/id_rsa ubuntu@$CP_EIP \
  "sudo mkdir -p /etc/rancher/k3s/keys && \
   sudo mv /tmp/sa-signer.* /etc/rancher/k3s/keys/ && \
   sudo chmod 600 /etc/rancher/k3s/keys/sa-signer.key"

# Update K3s issuer + restart
ssh -i ~/.ssh/id_rsa ubuntu@$CP_EIP \
  "/tmp/update-k3s-irsa.sh 'https://YOUR-BUCKET.s3.eu-central-1.amazonaws.com'"
```

See `docs/02-setup-b-runbook.md` for full details.

### 3. Setup C - IRSA via CloudFront + custom domain

Three-stage apply with manual DNS steps in between (see post for why):

1. `terraform apply -target=aws_acm_certificate.oidc -target=...` (ACM + S3 + CF stub)
2. Add ACM validation CNAME to your DNS provider, wait propagation (~5-15 min)
3. `terraform apply -target=aws_acm_certificate_validation.oidc -target=...` (CF deploys)
4. Add CF alias CNAME (`oidc.yourdomain` → `dXXX.cloudfront.net`)
5. `terraform apply` (full - OIDC provider + IAM role)

### 4. Setup D - IAM Roles Anywhere + self-signed CA

```bash
# Generate CA + leaf cert with required X.509 extensions
bash scripts/gen-ca-and-cert.sh

cd terraform/04-roles-anywhere
terraform init
terraform apply
```

## Cleanup

In **reverse order** to avoid dependency issues:

```bash
cd terraform/04-roles-anywhere && terraform destroy -auto-approve && cd -
cd terraform/02-irsa-s3 && terraform destroy -auto-approve && cd -
cd terraform/03-irsa-cloudfront && terraform destroy -auto-approve && cd -
cd terraform/01-baseline && terraform destroy -auto-approve && cd -
```

Manual cleanup (Terraform doesn't manage these):
- DNS records added in your DNS provider (Setup C)
- Local `keys/`, `keys-cf/`, `ca/` private key material

## Repository layout

```
lab-irsa-benchmark/
├── terraform/
│   ├── 01-baseline/          # Cluster + Instance Profile (Setup A)
│   ├── 02-irsa-s3/           # IRSA via S3 public bucket (Setup B)
│   ├── 03-irsa-cloudfront/   # IRSA via CloudFront + custom domain (Setup C)
│   └── 04-roles-anywhere/    # IAM Roles Anywhere + self-signed CA (Setup D)
├── k8s/
│   ├── pod-test-baseline.yaml
│   ├── pod-test-irsa-s3.yaml
│   ├── pod-test-irsa-cf.yaml
│   └── pod-test-roles-anywhere.yaml
├── scripts/
│   ├── 01-fetch-kubeconfig.sh
│   ├── 02-test-baseline.sh
│   ├── benchmark-cold-start.ps1
│   ├── gen-ca-and-cert.sh
│   ├── gen-irsa-keys.py
│   ├── generate-charts.py
│   └── update-k3s-irsa.sh
├── benchmark/                # Raw cold-start benchmark CSVs
├── ca/                       # Self-signed CA certs (private keys gitignored)
├── keys/, keys-cf/           # K3s SA signing keys (private parts gitignored)
└── docs/
    ├── 01-setup-a-runbook.md
    └── 02-setup-b-runbook.md
```

## Security notes (read before pushing your fork)

This repo's `.gitignore` excludes:
- All private keys (`*.key`, `*.pem`)
- Kubeconfig files (contain cluster admin tokens)
- Terraform state files (may contain sensitive resource attributes)
- `terraform.tfvars` (contains your local SSH key path; use `.example` instead)

If you fork and customize, **double-check `git status --ignored` before pushing** to confirm nothing sensitive is staged.

The CA private key in `ca/ca.key` (after running `gen-ca-and-cert.sh`) signs pod certs trusted by AWS Roles Anywhere. Treat it like any production CA key - if leaked, an attacker can issue certs that AWS will accept.

## License

MIT - use, fork, learn, share. If you find an issue or want to add a setup (EKS Pod Identity? VPC Lattice?), PRs welcome.

## Author

Mariusz Gebala - [HAIT Consulting](https://haitmg.pl) - AWS Security Reviews and Cloud Architecture.

If your team needs help with self-hosted K8s on AWS or AWS security audits: [book a 20-min triage call](https://cal.com/haitmg/aws-triage).
