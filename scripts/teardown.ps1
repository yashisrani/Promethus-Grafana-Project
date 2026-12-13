<#
.SYNOPSIS
    Removes all resources created by setup.ps1.

.PARAMETER HelmReleaseName
    Helm release name used during setup. Default: "monitoring"

.PARAMETER MonitoringNamespace
    Kubernetes namespace for the monitoring stack. Default: "monitoring"

.PARAMETER AppNamespace
    Kubernetes namespace for the sample app. Default: "demo"

.EXAMPLE
    .\teardown.ps1
#>

param(
    [string]$HelmReleaseName     = "monitoring",
    [string]$MonitoringNamespace = "monitoring",
    [string]$AppNamespace        = "demo"
)

$ErrorActionPreference = "Continue"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir   = Split-Path -Parent $ScriptDir

function Write-Step([string]$msg) {
    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor Yellow
    Write-Host "  $msg" -ForegroundColor Yellow
    Write-Host ("=" * 64) -ForegroundColor Yellow
}

Write-Step "Removing sample app resources"
kubectl delete -f "$RootDir\sample-app\kubernetes\servicemonitor.yaml" --ignore-not-found 2>&1 | Out-Null
kubectl delete -f "$RootDir\sample-app\kubernetes\service.yaml"        --ignore-not-found 2>&1 | Out-Null
kubectl delete -f "$RootDir\sample-app\kubernetes\deployment.yaml"     --ignore-not-found 2>&1 | Out-Null
kubectl delete namespace $AppNamespace --ignore-not-found 2>&1 | Out-Null
Write-Host "  [OK] sample app namespace '$AppNamespace' removed" -ForegroundColor Green

Write-Step "Removing Grafana dashboard ConfigMap"
kubectl delete -f "$RootDir\monitoring\grafana-dashboard-configmap.yaml" --ignore-not-found 2>&1 | Out-Null
Write-Host "  [OK] Dashboard ConfigMap removed" -ForegroundColor Green

Write-Step "Uninstalling kube-prometheus-stack Helm release"
helm uninstall $HelmReleaseName -n $MonitoringNamespace 2>&1
Write-Host "  [OK] Helm release '$HelmReleaseName' uninstalled" -ForegroundColor Green

Write-Step "Removing monitoring namespace"
kubectl delete namespace $MonitoringNamespace --ignore-not-found 2>&1 | Out-Null
Write-Host "  [OK] Namespace '$MonitoringNamespace' removed" -ForegroundColor Green

Write-Step "Removing sample app image from Minikube"
minikube image rm sample-metrics-app:latest 2>&1 | Out-Null
Write-Host "  [OK] Image removed from Minikube" -ForegroundColor Green

Write-Host ""
Write-Host "  Teardown complete. Run setup.ps1 to start again." -ForegroundColor Cyan
Write-Host ""
