<#
.SYNOPSIS
    Automated setup script for Prometheus + Grafana + Sample App on Minikube.

.DESCRIPTION
    This script:
      1. Verifies prerequisites (minikube, kubectl, helm, docker)
      2. Adds the prometheus-community Helm repository
      3. Installs kube-prometheus-stack in the 'monitoring' namespace
      4. Builds the sample app Docker image inside Minikube
      5. Deploys the sample app Kubernetes manifests to the 'demo' namespace
      6. Applies the Grafana dashboard ConfigMap
      7. Prints port-forward and access instructions

.PARAMETER HelmReleaseName
    Name for the Helm release. Default: "monitoring"

.PARAMETER MonitoringNamespace
    Kubernetes namespace for the monitoring stack. Default: "monitoring"

.PARAMETER AppNamespace
    Kubernetes namespace for the sample app. Default: "demo"

.PARAMETER AppImageName
    Docker image name for the sample app. Default: "sample-metrics-app"

.PARAMETER AppImageTag
    Docker image tag for the sample app. Default: "latest"

.EXAMPLE
    .\setup.ps1
    .\setup.ps1 -HelmReleaseName monitoring -MonitoringNamespace monitoring
#>

param(
    [string]$HelmReleaseName      = "monitoring",
    [string]$MonitoringNamespace  = "monitoring",
    [string]$AppNamespace         = "demo",
    [string]$AppImageName         = "sample-metrics-app",
    [string]$AppImageTag          = "latest"
)

$ErrorActionPreference = "Stop"

# Resolve paths relative to this script's location
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir   = Split-Path -Parent $ScriptDir

# ── Helper functions ─────────────────────────────────────────────────────────

function Write-Step([string]$msg) {
    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host "  $msg" -ForegroundColor Cyan
    Write-Host ("=" * 64) -ForegroundColor Cyan
}

function Write-OK([string]$msg)   { Write-Host "  [OK]  $msg" -ForegroundColor Green  }
function Write-Info([string]$msg) { Write-Host "  [..] $msg"  -ForegroundColor Yellow }
function Write-Err([string]$msg)  { Write-Host "  [!!] $msg"  -ForegroundColor Red    }

function Require-Command([string]$name) {
    if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
        Write-Err "$name is not installed or not in PATH."
        Write-Host "  Install it and re-run this script." -ForegroundColor Yellow
        exit 1
    }
    Write-OK "$name found"
}

# $ErrorActionPreference = "Stop" only affects PowerShell cmdlets, NOT external
# binaries like helm/kubectl/minikube. Call Assert-ExitCode after every critical
# external command so failures abort the script with a clear message.
function Assert-ExitCode([string]$context) {
    if ($LASTEXITCODE -ne 0) {
        Write-Err "$context failed with exit code $LASTEXITCODE. Aborting."
        exit $LASTEXITCODE
    }
}

# ── Step 1: Prerequisites ────────────────────────────────────────────────────

Write-Step "Step 1: Checking prerequisites"

Require-Command "minikube"
Require-Command "kubectl"
Require-Command "helm"
Require-Command "docker"

# Check Minikube status
$mkStatus = (minikube status --format="{{.Host}}" 2>&1).ToString().Trim()
if ($mkStatus -ne "Running") {
    Write-Err "Minikube is not running (status: $mkStatus)."
    Write-Host ""
    Write-Host "  Start Minikube first:" -ForegroundColor Yellow
    Write-Host "    minikube start --memory=4096 --cpus=2 --driver=docker" -ForegroundColor White
    exit 1
}
Write-OK "Minikube is running"

# ── Step 2: Helm repository ──────────────────────────────────────────────────

Write-Step "Step 2: Adding Helm repositories"

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>&1 | Out-Null
helm repo update 2>&1 | Out-Null
Write-OK "prometheus-community Helm repo added and updated"

# ── Step 3: Install kube-prometheus-stack ────────────────────────────────────

Write-Step "Step 3: Installing kube-prometheus-stack via Helm"

kubectl create namespace $MonitoringNamespace --dry-run=client -o yaml | kubectl apply -f - | Out-Null
Write-Info "Namespace '$MonitoringNamespace' ensured"

Write-Info "Running: helm upgrade --install $HelmReleaseName ..."
Write-Info "This may take 5–10 minutes on first install (pulling images) ..."

helm upgrade --install $HelmReleaseName prometheus-community/kube-prometheus-stack `
    --namespace $MonitoringNamespace `
    --values "$RootDir\monitoring\prometheus-stack-values.yaml" `
    --wait `
    --timeout 10m
Assert-ExitCode "helm upgrade --install kube-prometheus-stack"

Write-OK "kube-prometheus-stack installed as release '$HelmReleaseName' in '$MonitoringNamespace'"

# ── Step 4: Build sample app image ───────────────────────────────────────────

Write-Step "Step 4: Building sample app Docker image inside Minikube"

Push-Location "$RootDir\sample-app"
try {
    Write-Info "Building image: ${AppImageName}:${AppImageTag}"
    Write-Info "Using: minikube image build (works with any Minikube driver)"
    minikube image build -t "${AppImageName}:${AppImageTag}" .
    Assert-ExitCode "minikube image build"
    Write-OK "Image built: ${AppImageName}:${AppImageTag}"
}
finally {
    Pop-Location
}

# ── Step 5: Deploy sample app ────────────────────────────────────────────────

Write-Step "Step 5: Deploying sample app to Kubernetes"

kubectl apply -f "$RootDir\sample-app\kubernetes\namespace.yaml"
kubectl apply -f "$RootDir\sample-app\kubernetes\deployment.yaml"
kubectl apply -f "$RootDir\sample-app\kubernetes\service.yaml"
kubectl apply -f "$RootDir\sample-app\kubernetes\servicemonitor.yaml"
Write-Info "Manifests applied. Waiting for Deployment to be ready ..."

kubectl rollout status deployment/sample-metrics-app -n $AppNamespace --timeout=120s
Assert-ExitCode "kubectl rollout status (sample-metrics-app)"
Write-OK "sample-metrics-app is running in namespace '$AppNamespace'"

# ── Step 6: Apply Grafana dashboard ──────────────────────────────────────────

Write-Step "Step 6: Applying Grafana dashboard ConfigMap"

kubectl apply -f "$RootDir\monitoring\grafana-dashboard-configmap.yaml"
Write-OK "Dashboard ConfigMap applied — it will appear in Grafana within ~60 seconds"

# ── Step 7: Print access instructions ────────────────────────────────────────

Write-Step "Setup Complete!"

# Discover the actual Prometheus service name.
# With release name "monitoring", the service is: monitoring-kube-prometheus-stack-prometheus
$promSvc = kubectl get svc -n $MonitoringNamespace -o jsonpath='{.items[*].metadata.name}' 2>&1
$promSvcName = ($promSvc.ToString() -split ' ' | Where-Object { $_ -like "*-kube-prometheus-stack-prometheus" } | Select-Object -First 1)
if (-not $promSvcName) { $promSvcName = "${HelmReleaseName}-kube-prometheus-stack-prometheus" }

Write-Host @"

  Open THREE separate PowerShell terminals and run one command per terminal:

  ┌─ Terminal 1 — Grafana ───────────────────────────────────────────────┐
  │  kubectl port-forward svc/$HelmReleaseName-grafana 3000:80 -n $MonitoringNamespace
  │  Open:  http://localhost:3000
  │  Login: admin / admin123
  └─────────────────────────────────────────────────────────────────────┘

  ┌─ Terminal 2 — Prometheus ────────────────────────────────────────────┐
  │  # Find the exact service name first:
  │  kubectl get svc -n $MonitoringNamespace | Select-String "prometheus"
  │
  │  kubectl port-forward svc/$promSvcName 9090:9090 -n $MonitoringNamespace
  │  Open:  http://localhost:9090
  └─────────────────────────────────────────────────────────────────────┘

  ┌─ Terminal 3 — Sample App ────────────────────────────────────────────┐
  │  kubectl port-forward svc/sample-metrics-app 8080:8080 -n $AppNamespace
  │  Open:  http://localhost:8080
  │  Metrics: http://localhost:8080/metrics
  └─────────────────────────────────────────────────────────────────────┘

