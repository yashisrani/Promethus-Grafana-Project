# Step-by-Step Setup Guide

## Minikube · Prometheus · Grafana · Sample App

Follow every step in order. Each step includes the exact command to run,
what to expect, and a verification check before moving on.

---

## Prerequisites

Before starting, confirm every tool is installed.  
Open **PowerShell** and run each check:

```powershell
minikube version
```

Expected: `minikube version: v1.30.0` or higher

```powershell
kubectl version --client
```

Expected: `Client Version: v1.28.0` or higher

```powershell
helm version
```

Expected: `version.BuildInfo{Version:"v3.12.0"...}` or higher

```powershell
docker version
```

Expected: Docker Engine version 24 or higher

> If any command is not found, install the missing tool before continuing.

---

## PART 1 — Start Minikube

### Step 1.1 — Start the Minikube cluster

```powershell
minikube start --memory=4096 --cpus=2 --driver=docker
```

This allocates 4 GB RAM and 2 CPUs to the local cluster.  
Wait for the command to complete (1–3 minutes on first run).

**Expected output (last lines):**

```
* Done! kubectl is now configured to use "minikube" cluster
```

---

### Step 1.2 — Verify the cluster is running

```powershell
minikube status
```

**Expected output:**

```
minikube
type: Control Plane
host: Running
kubelet: Running
apiserver: Running
kubeconfig: Configured
```

> If `host` is not `Running`, stop here and rerun Step 1.1.

---

### Step 1.3 — Verify kubectl connects to the cluster

```powershell
kubectl get nodes
```

**Expected output:**

```
NAME       STATUS   ROLES           AGE   VERSION
minikube   Ready    control-plane   ...   v1.28.x
```

> Status must be `Ready` before continuing.

---

## PART 2 — Install Prometheus + Grafana

### Step 2.1 — Add the Helm repository

```powershell
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
```

**Expected output:**

```
"prometheus-community" has been added to your repositories
```

_(If already added: `"prometheus-community" already exists with the same configuration`)_

---

### Step 2.2 — Update Helm repositories

```powershell
helm repo update
```

**Expected output:**

```
...Successfully got an update from the "prometheus-community" chart repository
Update Complete. Happy Helming!
```

---

### Step 2.3 — Create the monitoring namespace

```powershell
kubectl create namespace monitoring
```

**Expected output:**

```
namespace/monitoring created
```

---

### Step 2.4 — Install kube-prometheus-stack

Run this from the `monitoring-demo` folder root:

```powershell
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --values monitoring/prometheus-stack-values.yaml
```

> `--wait` holds the command until all pods are healthy.  
> This can take **5–10 minutes** on first run (images are being pulled).

### Step 2.4.1 — watch the pods come online in real time

```
kubectl get pods -n monitoring -w
```

**Expected final output:**

```
NAME: monitoring
LAST DEPLOYED: ...
NAMESPACE: monitoring
STATUS: deployed
REVISION: 1
```

> If it times out, check your internet connection and re-run the same command
> (`helm upgrade --install` instead of `helm install` for idempotency).

---

### Step 2.5 — Verify all monitoring pods are running

```powershell
kubectl get pods -n monitoring
```

Wait until every pod shows `Running` and the `READY` column shows all
containers ready (e.g., `3/3`, `2/2`, `1/1`). Re-run the command every
30 seconds until the list stabilises.

**Expected output (abbreviated):**

```
NAME                                                      READY   STATUS    RESTARTS
monitoring-grafana-xxxx                                   3/3     Running   0
monitoring-kube-prometheus-stack-operator-xxxx            1/1     Running   0
monitoring-kube-state-metrics-xxxx                        1/1     Running   0
monitoring-prometheus-node-exporter-xxxx                  1/1     Running   0
prometheus-monitoring-kube-prometheus-stack-prometheus-0  2/2     Running   0
```

> Do **not** continue until all pods are `Running`.

---

### Step 2.6 — Check available services

```powershell
kubectl get svc -n monitoring
```

**Note down** the exact names of these two services — you will need them
for port-forwarding in Part 4:

| Purpose    | Name pattern                                  |
| ---------- | --------------------------------------------- |
| Grafana    | `monitoring-grafana`                          |
| Prometheus | `monitoring-kube-prometheus-stack-prometheus` |

---

## PART 3 — Build and Deploy the Sample App

### Step 3.1 — Build the Docker image inside Minikube

Navigate to the sample-app folder:

```powershell
cd sample-app
```

Build the image directly inside Minikube's internal Docker daemon
(no registry needed):

```powershell
minikube image build -t sample-metrics-app:latest .
```

**Expected output (last lines):**

```
Successfully built xxxxxxxx
Successfully tagged sample-metrics-app:latest
```

Go back to the project root:

```powershell
cd ..
```

---

### Step 3.2 — Verify the image exists inside Minikube

```powershell
minikube image ls | grep sample-metrics-app
```

**Expected output:**

```
docker.io/library/sample-metrics-app:latest
```

> If nothing appears, the build failed. Repeat Step 3.1.

---

### Step 3.3 — Create the demo namespace

```powershell
kubectl apply -f sample-app/kubernetes/namespace.yaml
```

**Expected output:**

```
namespace/demo created
```

---

### Step 3.4 — Deploy the application

```powershell
kubectl apply -f sample-app/kubernetes/deployment.yaml
```

**Expected output:**

```
deployment.apps/sample-metrics-app created
```

---

### Step 3.5 — Create the Service

```powershell
kubectl apply -f sample-app/kubernetes/service.yaml
```

**Expected output:**

```
service/sample-metrics-app created
```

---

### Step 3.6 — Create the ServiceMonitor

The ServiceMonitor tells Prometheus Operator to scrape the app's `/metrics`
endpoint automatically.

```powershell
kubectl apply -f sample-app/kubernetes/servicemonitor.yaml
```

**Expected output:**

```
servicemonitor.monitoring.coreos.com/sample-metrics-app created
```

---

### Step 3.7 — Wait for the app to be ready

```powershell
kubectl rollout status deployment/sample-metrics-app -n demo --timeout=120s
```

**Expected output:**

```
deployment "sample-metrics-app" successfully rolled out
```

---

### Step 3.8 — Verify the app pod is running

```powershell
kubectl get pods -n demo
```

**Expected output:**

```
NAME                                  READY   STATUS    RESTARTS   AGE
sample-metrics-app-xxxxxxxxxx-xxxxx   1/1     Running   0          ...
```

> `READY` must show `1/1` before continuing.

---

### Step 3.9 — Apply the Grafana dashboard

```powershell
kubectl apply -f monitoring/grafana-dashboard-configmap.yaml
```

**Expected output:**

```
configmap/sample-app-dashboard created
```

> The Grafana sidecar picks this up automatically within ~60 seconds.

---

## PART 4 — Access the Services

You need **three separate PowerShell terminal windows** open simultaneously.
Each `port-forward` command keeps running — do not close the terminal.

---

### Terminal 1 — Grafana

```powershell
kubectl port-forward svc/monitoring-grafana 3000:80 -n monitoring
```

**Expected output:**

```
Forwarding from 127.0.0.1:3000 -> 3000
Forwarding from [::1]:3000 -> 3000
```

Open your browser: **<http://localhost:3000>**

| Field    | Value      |
| -------- | ---------- |
| Username | `admin`    |
| Password | `admin123` |

---

### Terminal 2 — Prometheus

First confirm the exact service name:

```powershell
kubectl get svc -n monitoring | Select-String "prometheus"
```

Then port-forward (replace `<name>` with the service name ending in `-prometheus`):

```powershell
kubectl port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090 -n monitoring
```

Open your browser: **<http://localhost:9090>**

---

### Terminal 3 — Sample App

```powershell
kubectl port-forward svc/sample-metrics-app 8089:8089 -n demo
```

Open your browser: **<http://localhost:8089>**

Test the endpoints:

- <http://localhost:8089/> — app info
- <http://localhost:8089/health> — health status
- <http://localhost:8089/items> — simulated item counts
- <http://localhost:8089/simulate-load> — slow endpoint (generates latency)
- <http://localhost:8089/metrics> — raw Prometheus metrics text

---

## PART 5 — Verify Prometheus is Scraping the App

### Step 5.1 — Check Prometheus targets

1. Open **<http://localhost:9090>**
2. Click **Status** → **Targets**
3. Look for `serviceMonitor/demo/sample-metrics-app`
4. Confirm **State = UP**

> If the target is missing or shows `DOWN`, wait 30 seconds and refresh.  
> See the Troubleshooting section at the bottom if it stays DOWN.

---

### Step 5.2 — Run a test query in Prometheus

1. Click **Graph** in the top menu
2. In the expression box, paste:

   ```
   sample_app_simulated_active_users
   ```

3. Click **Execute**
4. You should see a value between 5 and 120

Try more queries:

```promql
# Request rate (requires traffic first — see Part 6)
rate(sample_app_http_requests_total[5m])

# In-progress requests
sample_app_in_progress_requests

# Items in store by category
sample_app_items_in_store
```

---

## PART 6 — View Metrics in Grafana

### Step 6.1 — Open the dashboard

1. Open **<http://localhost:3000>**
2. Log in with `admin` / `admin123`
3. Click the **hamburger menu (☰)** on the left
4. Click **Dashboards**
5. Find and click **"Sample App Metrics"**

> If the dashboard is not listed yet, wait 60 seconds and refresh the page.
> The Grafana sidecar loads ConfigMap-provisioned dashboards within ~60 seconds.

---

### Step 6.2 — Generate traffic to see metrics

Open a **fourth PowerShell terminal** and run this load generator
(requires Terminal 3 port-forward to port 8080 to be active):

```powershell
while ($true) {
    Invoke-RestMethod http://localhost:8089/         | Out-Null
    Invoke-RestMethod http://localhost:8089/items    | Out-Null
    Invoke-RestMethod http://localhost:8089/simulate-load | Out-Null
    Start-Sleep -Milliseconds 300
}
```

for macos:

```
while true; do
  curl -s http://localhost:8089/ > /dev/null
  curl -s http://localhost:8089/items > /dev/null
  curl -s http://localhost:8089/simulate-load > /dev/null
  sleep 0.3
done
```

Press **Ctrl+C** to stop it when done.

---

### Step 6.3 — What you should see in the dashboard

| Panel                           | What it shows                                                           |
| ------------------------------- | ----------------------------------------------------------------------- |
| **Request Rate by Endpoint**    | Requests per second, split by `/`, `/items`, `/simulate-load`           |
| **Request Latency Percentiles** | P50 / P95 / P99 response times. `/simulate-load` will be visibly slower |
| **In-Progress Requests**        | Live count of requests being processed                                  |
| **Simulated Active Users**      | Background gauge, changes every 5 seconds                               |
| **Total Requests**              | Cumulative counter since the pod started                                |
| **Error Rate**                  | Fraction of non-200 responses                                           |
| **Items in Store by Category**  | Bar gauge per category (electronics, clothing, food, books, furniture)  |

The dashboard **auto-refreshes every 10 seconds**.

---

## PART 7 — Explore Built-in Kubernetes Dashboards

kube-prometheus-stack ships with pre-built dashboards for the cluster itself:

1. In Grafana → **Dashboards**
2. Browse the folders:
   - `Kubernetes / Compute Resources / Cluster` — overall cluster CPU and memory
   - `Kubernetes / Compute Resources / Namespace (Pods)` — select `demo` to see your app
   - `Node Exporter / Nodes` — host-level CPU, memory, disk, network
   - `Kubernetes / API Server` — API server request metrics

---

## Useful Commands Reference

```powershell
# --- Check pod status ---
kubectl get pods -n monitoring          # monitoring stack
kubectl get pods -n demo                # sample app

# --- Check logs ---
kubectl logs -n demo deployment/sample-metrics-app
kubectl logs -n monitoring -l app.kubernetes.io/name=grafana -c grafana

# --- Restart a deployment ---
kubectl rollout restart deployment/sample-metrics-app -n demo

# --- Describe a resource (for events/errors) ---
kubectl describe pod -n demo -l app=sample-metrics-app
kubectl describe servicemonitor sample-metrics-app -n demo

# --- List all ServiceMonitors ---
kubectl get servicemonitor -A

# --- Check Helm releases ---
helm list -n monitoring
```

---

## Cleanup (when done)

Run these commands **in order** to remove everything:

```powershell
# 1. Remove the sample app
kubectl delete namespace demo

# 2. Remove the Grafana dashboard ConfigMap
kubectl delete -f monitoring/grafana-dashboard-configmap.yaml

# 3. Uninstall the monitoring stack
helm uninstall monitoring -n monitoring

# 4. Remove the monitoring namespace
kubectl delete namespace monitoring

# 5. Remove the Docker image from Minikube
minikube image rm sample-metrics-app:latest

# 6. (Optional) Stop Minikube entirely
minikube stop
```

---

## Troubleshooting

### Prometheus target shows DOWN or is missing

```powershell
# Verify ServiceMonitor exists
kubectl get servicemonitor -n demo

# Verify Service has the correct label
kubectl get svc sample-metrics-app -n demo --show-labels

# Verify app pod is running
kubectl get pods -n demo

# Check app logs for errors
kubectl logs -n demo deployment/sample-metrics-app
```

The ServiceMonitor label `app: sample-metrics-app` must exactly match the
Service label `app: sample-metrics-app`.

---

### Pod stuck in ImagePullBackOff

The image was not built inside Minikube. Rebuild:

```powershell
cd sample-app
minikube image build -t sample-metrics-app:latest .
cd ..
kubectl rollout restart deployment/sample-metrics-app -n demo
```

---

### Grafana dashboard not appearing

The sidecar container `grafana-sc-dashboard` loads ConfigMaps asynchronously.
Wait 60 seconds, then refresh the Dashboards page.

Check sidecar logs:

```powershell
$pod = kubectl get pod -n monitoring -l app.kubernetes.io/name=grafana -o jsonpath='{.items[0].metadata.name}'
kubectl logs -n monitoring $pod -c grafana-sc-dashboard
```

Look for a line containing `sample-app-dashboard`.

---

### Port-forward disconnects

This is normal for long-running sessions. Simply re-run the
`kubectl port-forward` command in the same terminal.

---

### Helm install times out

```powershell
# Check which pods are not yet ready
kubectl get pods -n monitoring

# Describe a stuck pod to see the reason
kubectl describe pod -n monitoring <pod-name>
```

Common causes: insufficient memory (increase `--memory` in Step 1.1),
slow image pull (wait and retry).
