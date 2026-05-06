# Benchmark cold start dla wszystkich setupów
# Czas mierzony: kubectl apply pod → pierwszy successful aws sts get-caller-identity

$ErrorActionPreference = "Continue"

$results = @()

function Measure-ColdStart {
    param(
        [string]$SetupName,
        [string]$PodName,
        [string]$Container,
        [string]$ManifestPath,
        [hashtable]$Replacements,
        [int]$Iterations = 10
    )

    Write-Host ""
    Write-Host "=== Setup $SetupName ($Iterations runs) ===" -ForegroundColor Cyan

    for ($i = 1; $i -le $Iterations; $i++) {
        # Cleanup
        kubectl delete pod $PodName --grace-period=0 --force --ignore-not-found 2>&1 | Out-Null
        kubectl wait --for=delete pod/$PodName --timeout=30s 2>&1 | Out-Null

        # Apply manifest z placeholders zamienionymi
        $content = Get-Content $ManifestPath -Raw
        foreach ($key in $Replacements.Keys) {
            $content = $content -replace $key, $Replacements[$key]
        }

        $startTime = Get-Date
        $content | kubectl apply -f - 2>&1 | Out-Null

        # Poll until first successful sts call
        $stsOk = $false
        $maxWait = 120 # seconds
        $waitedMs = 0
        while (-not $stsOk -and $waitedMs -lt ($maxWait * 1000)) {
            $execArgs = if ($Container) { "-c", $Container } else { @() }
            $output = & kubectl exec $PodName @execArgs -- aws sts get-caller-identity 2>$null
            if ($LASTEXITCODE -eq 0 -and $output -match '"Account"') {
                $stsOk = $true
            } else {
                Start-Sleep -Milliseconds 200
                $waitedMs += 200
            }
        }

        $endTime = Get-Date
        $elapsedMs = [math]::Round(($endTime - $startTime).TotalMilliseconds, 0)

        if ($stsOk) {
            Write-Host "  Run $i`: $elapsedMs ms" -ForegroundColor Green
            $script:results += [PSCustomObject]@{
                Setup = $SetupName
                Run = $i
                ElapsedMs = $elapsedMs
                Status = "OK"
            }
        } else {
            Write-Host "  Run $i`: TIMEOUT (>$maxWait s)" -ForegroundColor Red
            $script:results += [PSCustomObject]@{
                Setup = $SetupName
                Run = $i
                ElapsedMs = -1
                Status = "TIMEOUT"
            }
        }
    }
}

# === Setup A: Instance Profile baseline ===
Measure-ColdStart `
    -SetupName "A-instance-profile" `
    -PodName "aws-test-baseline" `
    -Container "" `
    -ManifestPath "k8s/pod-test-baseline.yaml" `
    -Replacements @{} `
    -Iterations 10

# === Setup C: IRSA via CloudFront ===
$cfRoleArn = terraform -chdir=terraform/03-irsa-cloudfront output -raw irsa_role_arn

Measure-ColdStart `
    -SetupName "C-irsa-cloudfront" `
    -PodName "aws-test-irsa-cf" `
    -Container "" `
    -ManifestPath "k8s/pod-test-irsa-cf.yaml" `
    -Replacements @{ "ROLE_ARN_PLACEHOLDER" = $cfRoleArn } `
    -Iterations 10

# === Setup D: IAM Roles Anywhere ===
$trustAnchor = terraform -chdir=terraform/04-roles-anywhere output -raw trust_anchor_arn
$profile = terraform -chdir=terraform/04-roles-anywhere output -raw profile_arn
$roleD = terraform -chdir=terraform/04-roles-anywhere output -raw role_arn

Measure-ColdStart `
    -SetupName "D-roles-anywhere" `
    -PodName "aws-test-roles-anywhere" `
    -Container "aws-cli" `
    -ManifestPath "k8s/pod-test-roles-anywhere.yaml" `
    -Replacements @{
        "TRUST_ANCHOR_ARN_PLACEHOLDER" = $trustAnchor
        "PROFILE_ARN_PLACEHOLDER" = $profile
        "ROLE_ARN_PLACEHOLDER" = $roleD
    } `
    -Iterations 10

# === Save results ===
$csvPath = "benchmark/cold-start-results.csv"
New-Item -ItemType Directory -Force -Path "benchmark" | Out-Null
$results | Export-Csv -Path $csvPath -NoTypeInformation
Write-Host ""
Write-Host "Results saved: $csvPath" -ForegroundColor Cyan

# === Quick stats ===
Write-Host ""
Write-Host "=== Summary (median, p95, mean) ===" -ForegroundColor Cyan
$results | Where-Object { $_.Status -eq "OK" } | Group-Object Setup | ForEach-Object {
    $values = ($_.Group | ForEach-Object { $_.ElapsedMs }) | Sort-Object
    $count = $values.Count
    $median = $values[[math]::Floor($count / 2)]
    $p95Index = [math]::Floor($count * 0.95)
    if ($p95Index -ge $count) { $p95Index = $count - 1 }
    $p95 = $values[$p95Index]
    $mean = [math]::Round(($values | Measure-Object -Average).Average, 0)

    Write-Host "$($_.Name): median=$median ms | p95=$p95 ms | mean=$mean ms (n=$count)" -ForegroundColor Yellow
}
