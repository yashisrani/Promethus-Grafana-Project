"""
Sample Metrics App — Python Flask application with Prometheus instrumentation.

Endpoints:
  GET /               — Returns app info JSON
  GET /items          — Returns simulated item counts (variable latency)
  GET /simulate-load  — Runs a slow loop to generate latency metrics
  GET /health         — Liveness / readiness probe endpoint
  GET /metrics        — Prometheus metrics scrape endpoint

Metrics exposed:
  sample_app_http_requests_total           (Counter)   — requests by method/endpoint/status
  sample_app_http_request_duration_seconds (Histogram) — latency by method/endpoint
  sample_app_in_progress_requests          (Gauge)     — currently processing requests
  sample_app_simulated_active_users        (Gauge)     — background-simulated user count
  sample_app_items_in_store               (Gauge)     — inventory per category

Run locally:
  pip install -r requirements.txt
  python app.py
  curl http://localhost:8080/metrics
"""

from flask import Flask, jsonify, Response
import prometheus_client
from prometheus_client import Counter, Histogram, Gauge
import time
import random
import threading
import functools

# ── Disable default Python process metrics (optional; remove to keep them) ──
# prometheus_client.REGISTRY.unregister(prometheus_client.GC_COLLECTOR)
# prometheus_client.REGISTRY.unregister(prometheus_client.PLATFORM_COLLECTOR)
# prometheus_client.REGISTRY.unregister(prometheus_client.PROCESS_COLLECTOR)

app = Flask(__name__)

# ── Custom Prometheus Metrics ────────────────────────────────────────────────

REQUEST_COUNT = Counter(
    "sample_app_http_requests_total",
    "Total number of HTTP requests received",
    ["method", "endpoint", "http_status"],
)

REQUEST_LATENCY = Histogram(
    "sample_app_http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "endpoint"],
    buckets=[0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0],
)

IN_PROGRESS_REQUESTS = Gauge(
    "sample_app_in_progress_requests",
    "Number of HTTP requests currently being processed",
)

ACTIVE_USERS = Gauge(
    "sample_app_simulated_active_users",
    "Simulated number of active users in the system",
)

ITEMS_IN_STORE = Gauge(
    "sample_app_items_in_store",
    "Number of items currently in the store per category",
    ["category"],
)

# ── Background Simulator ─────────────────────────────────────────────────────
# Updates ACTIVE_USERS and ITEMS_IN_STORE every 5 seconds so the Grafana
# gauges show interesting changing values even without HTTP traffic.

_CATEGORIES = ["electronics", "clothing", "food", "books", "furniture"]


def _background_simulator():
    while True:
        ACTIVE_USERS.set(random.randint(5, 120))
        for cat in _CATEGORIES:
            ITEMS_IN_STORE.labels(category=cat).set(random.randint(10, 500))
        time.sleep(5)


threading.Thread(target=_background_simulator, daemon=True).start()


# ── Metrics decorator ────────────────────────────────────────────────────────

def track(endpoint_name):
    """
    Decorator that records request count, latency, and in-progress requests
    for the decorated route function.
    """
    def decorator(fn):
        @functools.wraps(fn)
        def wrapper(*args, **kwargs):
            method = "GET"
            IN_PROGRESS_REQUESTS.inc()
            start = time.perf_counter()
            http_status = "200"
            try:
                result = fn(*args, **kwargs)
                return result
            except Exception:
                http_status = "500"
                raise
            finally:
                elapsed = time.perf_counter() - start
                REQUEST_COUNT.labels(
                    method=method, endpoint=endpoint_name, http_status=http_status
                ).inc()
                REQUEST_LATENCY.labels(method=method, endpoint=endpoint_name).observe(elapsed)
                IN_PROGRESS_REQUESTS.dec()

        return wrapper
    return decorator


# ── Routes ───────────────────────────────────────────────────────────────────

@app.route("/")
@track("/")
def index():
    return jsonify(
        {
            "app": "Sample Metrics App",
            "version": "1.0.0",
            "description": "Simple Flask app with Prometheus metrics for Minikube demo",
            "endpoints": ["/", "/items", "/simulate-load", "/health", "/metrics"],
        }
    )


@app.route("/health")
def health():
    # Not tracked — liveness/readiness probes call this every 10-20 s and
    # would otherwise inflate the request counter and Total Requests panel.
    return jsonify({"status": "healthy", "timestamp": time.time()})


@app.route("/items")
@track("/items")
def items():
    # Simulate variable processing time (10–150 ms)
    time.sleep(random.uniform(0.01, 0.15))
    data = {cat: random.randint(10, 500) for cat in _CATEGORIES}
    return jsonify({"items": data, "total": sum(data.values())})


@app.route("/simulate-load")
@track("/simulate-load")
def simulate_load():
    # Simulate a slow endpoint — generates visible latency in Grafana
    iterations = 15
    for _ in range(iterations):
        time.sleep(random.uniform(0.01, 0.06))
    return jsonify({"message": "Load simulation complete", "iterations": iterations})


@app.route("/metrics")
def metrics():
    """Prometheus scrape endpoint — do not add @track to avoid recursion."""
    data = prometheus_client.generate_latest()
    return Response(data, status=200, mimetype=prometheus_client.CONTENT_TYPE_LATEST)


# ── Entry point ──────────────────────────────────────────────────────────────

if __name__ == "__main__":
    print("Starting Sample Metrics App on port 8089 ...")
    print("Metrics available at: http://0.0.0.0:8089/metrics")
    app.run(host="0.0.0.0", port=8089, threaded=True)
