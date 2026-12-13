# Minikube Monitoring Demo: Prometheus + Grafana + Sample App

Complete setup for Prometheus + Grafana monitoring on Minikube with a simple Python Flask application that exposes custom metrics.

## Folder Structure

```
monitoring-demo/
├── README.md                              ← You are here
├── monitoring/
│   ├── prometheus-stack-values.yaml       ← Helm values for kube-prometheus-stack
│   └── grafana-dashboard-configmap.yaml   ← Auto-provisioned Grafana dashboard
├── sample-app/
│   ├── app.py                             ← Python Flask app with Prometheus metrics
│   ├── Dockerfile                         ← Docker build file
│   ├── requirements.txt                   ← Python dependencies
│   └── kubernetes/
│       ├── namespace.yaml                 ← demo namespace
│       ├── deployment.yaml                ← App Deployment
│       ├── service.yaml                   ← App Service
│       └── servicemonitor.yaml            ← Prometheus scrape target config
└── scripts/
    ├── setup.ps1                          ← One-click Windows automated setup
    └── teardown.ps1                       ← Full cleanup script
```

## Architecture

```
┌──────────────────────────────────────────────────────────────────┐
│                        Minikube Cluster                          │
│                                                                  │
│  ┌─────────────────────────────────────────────────────────┐    │
│  │              namespace: monitoring                       │    │
│  │                                                         │    │
│  │   ┌─────────────┐    ┌─────────────┐                   │    │
│  │   │  Prometheus │    │   Grafana   │                   │    │
│  │   │  :9090      │───▶│  :3000      │                   │    │
│  │   │             │    │  Dashboard  │                   │    │
│  │   └──────┬──────┘    └─────────────┘                   │    │
│  │          │ ServiceMonitor                               │    │
│  │          │ (scrapes /metrics every 15s)                 │    │
│  └──────────┼──────────────────────────────────────────────┘    │
│             │                                                    │
│  ┌──────────┼──────────────────────────────────────────────┐    │
│  │          │      namespace: demo                         │    │
│  │          ▼                                              │    │
│  │   ┌──────────────┐                                      │    │
│  │   │ sample-app   │  Exposes:                            │    │
│  │   │ Flask :8080  │  GET /          - Hello response     │    │
│  │   │              │  GET /items     - Simulated items    │    │
│  │   │              │  GET /health    - Health check       │    │
│  │   │              │  GET /metrics   - Prometheus metrics │    │
│  │   │              │  GET /simulate-load - Load generator │    │
│  │   └──────────────┘                                      │    │
│  └─────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────┘
         │                              │
   Port-forward :9090            Port-forward :3000
   Port-forward :8080
         │                              │
   http://localhost:9090       http://localhost:3000
   (Prometheus UI)             (Grafana Dashboard)
```

---

## Prerequisites

Ensure the following are installed and available in your PATH:

| Tool | Minimum Version | Check Command |
|------|----------------|---------------|
| Minikube | v1.30+ | `minikube version` |
| kubectl | v1.28+ | `kubectl version --client` |
| Helm | v3.12+ | `helm version` |
| Docker | v24+ | `docker version` |

**Start Minikube with sufficient resources:**
```powershell
minikube start --memory=4096 --cpus=2 --driver=docker
```

---

## Quick Start (Automated)

Run the automated setup script from PowerShell (as Administrator if needed):

```powershell
cd monitoring-demo\scripts
.\setup.ps1
```

This script will:
1. Verify all prerequisites
2. Add Helm repositories
3. Install kube-prometheus-stack in the `monitoring` namespace
4. Build the sample app Docker image inside Minikube
5. Deploy the sample app to the `demo` namespace
6. Apply the Grafana dashboard ConfigMap
7. Print access instructions

---

## Manual Step-by-Step Setup

### Step 1: Add Helm Repositories

```powershell
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
```

### Step 2: Install kube-prometheus-stack

This installs Prometheus, Grafana, Prometheus Operator, Node Exporter, and Kube State Metrics.

```powershell
kubectl create namespace monitoring

helm install monitoring prometheus-community/kube-prometheus-stack `
  --namespace monitoring `
  --values monitoring\prometheus-stack-values.yaml `
  --wait `
  --timeout 10m
```

Verify pods are running:
```powershell
kubectl get pods -n monitoring
```

Expected output (all pods should be Running/Ready):
```
NAME                                                      READY   STATUS    RESTARTS
monitoring-grafana-xxxx                                   3/3     Running   0
monitoring-kube-prometheus-stack-operator-xxxx            1/1     Running   0
monitoring-kube-state-metrics-xxxx                        1/1     Running   0
monitoring-prometheus-node-exporter-xxxx                  1/1     Running   0
prometheus-monitoring-kube-prometheus-stack-prometheus-0  2/2     Running   0
```

### Step 3: Build the Sample App Docker Image

The `minikube image build` command builds directly inside Minikube's internal Docker — no need to push to a registry.

```powershell
cd sample-app
minikube image build -t sample-metrics-app:latest .
cd ..
```

Verify the image exists in Minikube:
```powershell
minikube image ls | Select-String "sample-metrics-app"
```

### Step 4: Deploy the Sample App

```powershell
kubectl apply -f sample-app\kubernetes\namespace.yaml
kubectl apply -f sample-app\kubernetes\deployment.yaml
kubectl apply -f sample-app\kubernetes\service.yaml
kubectl apply -f sample-app\kubernetes\servicemonitor.yaml
```

Wait for the deployment to be ready:
```powershell
kubectl rollout status deployment/sample-metrics-app -n demo --timeout=120s
```

Verify:
```powershell
kubectl get pods,svc,servicemonitor -n demo
```

### Step 5: Apply the Grafana Dashboard

```powershell
kubectl apply -f monitoring\grafana-dashboard-configmap.yaml
```

The Grafana sidecar (grafana-sc-dashboard) automatically detects this ConfigMap and loads the dashboard within 30–60 seconds.

---

## Step 6: Access the Services

Open **three separate PowerShell terminals** and run one command in each:

**Terminal 1 — Grafana:**
```powershell
kubectl port-forward svc/monitoring-grafana 3000:80 -n monitoring
```
Open: http://localhost:3000  
Login: `admin` / `admin123`

**Terminal 2 — Prometheus:**
```powershell
# First, find the exact Prometheus service name
kubectl get svc -n monitoring | Select-String "prometheus"

# Then port-forward (replace <name> with actual service name)
kubectl port-forward svc/prometheus-monitoring-kube-prometheus-stack-prometheus 9090:9090 -n monitoring
```
Open: http://localhost:9090

**Terminal 3 — Sample App:**
```powershell
kubectl port-forward svc/sample-metrics-app 8080:8080 -n demo
```
Open: http://localhost:8080

---

## Step 7: View the Dashboard in Grafana

1. Open http://localhost:3000
2. Log in with `admin` / `admin123`
3. Click the **hamburger menu (☰)** → **Dashboards**
4. Find and open **"Sample App Metrics"**

The dashboard shows:
- **Request Rate by Endpoint** — requests per second
- **Request Latency Percentiles** — P50, P95, P99 response times
- **In-Progress Requests** — live requests being processed
- **Simulated Active Users** — gauge showing a background-simulated value
- **Total Requests** — cumulative request counter
- **Items in Store by Category** — bar gauge for inventory simulation

---

## Step 8: Generate Load to See Metrics

Open a new PowerShell terminal (with port-forward to :8080 active):

```powershell
# Continuous load generator — runs until you press Ctrl+C
while ($true) {
    Invoke-RestMethod http://localhost:8080/         | Out-Null
    Invoke-RestMethod http://localhost:8080/items    | Out-Null
    Invoke-RestMethod http://localhost:8080/simulate-load | Out-Null
    Start-Sleep -Milliseconds 300
}
```

You should see metrics updating in real time on the Grafana dashboard (auto-refreshes every 10 seconds).

---

## Prometheus Metrics Reference

| Metric Name | Type | Description |
|-------------|------|-------------|
| `sample_app_http_requests_total` | Counter | Total HTTP requests (labels: method, endpoint, http_status) |
| `sample_app_http_request_duration_seconds` | Histogram | Request duration in seconds (labels: method, endpoint) |
| `sample_app_in_progress_requests` | Gauge | Current in-flight requests |
| `sample_app_simulated_active_users` | Gauge | Simulated user count (background random) |
| `sample_app_items_in_store` | Gauge | Items per category (labels: category) |

### Useful PromQL Queries

Paste these into Prometheus at http://localhost:9090 or create new Grafana panels:

```promql
# Request rate per second over 5 minutes
rate(sample_app_http_requests_total[5m])

# Request rate grouped by endpoint
sum by (endpoint) (rate(sample_app_http_requests_total[5m]))

# P95 latency
histogram_quantile(0.95, rate(sample_app_http_request_duration_seconds_bucket[5m]))

# All latency percentiles
histogram_quantile(0.50, sum by (le) (rate(sample_app_http_request_duration_seconds_bucket[5m])))
histogram_quantile(0.95, sum by (le) (rate(sample_app_http_request_duration_seconds_bucket[5m])))
histogram_quantile(0.99, sum by (le) (rate(sample_app_http_request_duration_seconds_bucket[5m])))

# Error rate (non-200)
rate(sample_app_http_requests_total{http_status!="200"}[5m])

# CPU usage for the sample app pods
rate(container_cpu_usage_seconds_total{namespace="demo"}[5m])

# Memory usage for the sample app pods
container_memory_working_set_bytes{namespace="demo"}
```

---

## Explore Prometheus Built-in Metrics

The kube-prometheus-stack also collects:

| Metric Source | Example Query |
|---------------|---------------|
| Node CPU | `rate(node_cpu_seconds_total{mode!="idle"}[5m])` |
| Node Memory | `node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes` |
| Pod CPU | `rate(container_cpu_usage_seconds_total[5m])` |
| Kubernetes pods | `kube_pod_status_ready{condition="true"}` |
| Kubernetes deployments | `kube_deployment_status_replicas_available` |

Access the built-in Grafana dashboards:  
Grafana → Dashboards → browse the **Kubernetes / ...** folders.

---

## Cleanup

### Using the teardown script:
```powershell
cd monitoring-demo\scripts
.\teardown.ps1
```

### Manual cleanup:
```powershell
kubectl delete namespace demo
kubectl delete -f monitoring\grafana-dashboard-configmap.yaml
helm uninstall monitoring -n monitoring
kubectl delete namespace monitoring
```

---

## Troubleshooting

### No data in Grafana dashboard

**Check Prometheus targets:**
1. Open http://localhost:9090/targets
2. Look for `serviceMonitor/demo/sample-metrics-app`
3. It should show State = UP

**Check ServiceMonitor is created:**
```powershell
kubectl get servicemonitor -n demo
kubectl describe servicemonitor sample-metrics-app -n demo
```

**Check app is running and /metrics responds:**
```powershell
kubectl get pods -n demo
kubectl logs -n demo deployment/sample-metrics-app
kubectl port-forward svc/sample-metrics-app 8080:8080 -n demo
# In another terminal:
Invoke-RestMethod http://localhost:8080/metrics
```

### ImagePullBackOff for sample-metrics-app

The image was not built inside Minikube's Docker daemon. Fix:
```powershell
cd sample-app
minikube image build -t sample-metrics-app:latest .
kubectl rollout restart deployment/sample-metrics-app -n demo
```

### Grafana dashboard not appearing

Wait 60 seconds for the sidecar to detect the ConfigMap, then refresh Dashboards.

Check sidecar logs:
```powershell
$pod = kubectl get pod -n monitoring -l app.kubernetes.io/name=grafana -o jsonpath='{.items[0].metadata.name}'
kubectl logs -n monitoring $pod -c grafana-sc-dashboard
```

### Prometheus not scraping the app

Verify the ServiceMonitor and Prometheus operator RBAC are correct:
```powershell
# Check Prometheus picks up the ServiceMonitor
kubectl get prometheuses -n monitoring -o yaml | Select-String -Pattern "serviceMonitorSelector" -Context 0,5
```

If using a different Helm release name than `monitoring`, the ServiceMonitor may need the matching label. See the troubleshooting note inside `servicemonitor.yaml`.

### Port-forward fails with "service not found"

Find the exact service names:
```powershell
kubectl get svc -n monitoring
```
