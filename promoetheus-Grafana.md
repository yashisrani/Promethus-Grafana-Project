# Prometheus and Grafana — Quick Summary

## Prometheus

Prometheus is an open-source monitoring and alerting system that collects, stores, and queries metrics from applications, servers, and Kubernetes clusters.

### Key Features

- Scrapes metrics from endpoints such as `/metrics`
- Stores time-series data (metric values over time)
- Uses **PromQL** for querying metrics
- Supports alerting based on defined rules
- Widely used in Kubernetes and cloud-native environments

### Example Metrics

- Request count
- Response latency
- CPU usage
- Memory usage
- Pod status
- Application errors

---

## Grafana

Grafana is an open-source visualization and observability platform that transforms monitoring data into dashboards, charts, and alerts.

### Key Features

- Connects to Prometheus and other data sources
- Creates dashboards, graphs, gauges, and tables
- Supports alerting and reporting
- Provides real-time monitoring and visualization
- Helps teams analyze system performance and health

### Typical Dashboard Metrics

- Requests per second (RPS)
- Error rates
- Response times
- CPU and memory utilization
- Kubernetes cluster health
- Application availability

---

## How They Work Together

```text
Application / Kubernetes
          │
          ▼
     Prometheus
 (Collects Metrics)
          │
          ▼
       Grafana
 (Visualizes Metrics)
          │
          ▼
      Dashboards
```

### Workflow

1. Applications expose metrics through a `/metrics` endpoint.
2. Prometheus periodically scrapes and stores these metrics.
3. Grafana queries Prometheus for metric data.
4. Grafana displays the data in dashboards and visualizations.
5. Alerts can be configured for abnormal conditions.

---

## Example in a Flask Application

Metrics exposed by a Flask application:

- `sample_app_http_requests_total`
- `sample_app_http_request_duration_seconds`
- `sample_app_in_progress_requests`
- `sample_app_simulated_active_users`
- `sample_app_items_in_store`

Prometheus collects these metrics, and Grafana visualizes them as:

- Total Requests
- Requests Per Second (RPS)
- Average Latency
- P95/P99 Latency
- Active Users
- Inventory Levels
- In-Progress Requests

---


## One-Line Summary

- **Prometheus** collects, stores, and queries monitoring metrics.
- **Grafana** visualizes those metrics through dashboards and charts.

Together, they form a powerful monitoring and observability solution for modern applications and Kubernetes environments.