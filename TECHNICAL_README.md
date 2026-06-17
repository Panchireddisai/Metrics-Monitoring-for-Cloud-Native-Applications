# Technical README — Reproducing the Experiments

**Project:** Metrics Monitoring for Cloud-Native Applications  
**Course:** Applied Cloud Computing — HAW Kiel  
**Author:** Sai Kiran Panchireddi (Matr. 953658)

---

## 1. My Hardware and Environment

I ran everything on a Windows 11 laptop with the following specs:

| Component | What I used |
|---|---|
| OS | Windows 11 Home 23H2 |
| RAM | 16 GB physical — allocated **8 GB** to Docker |
| CPU | Intel Core i7 — allocated **4 cores** to Docker |
| Disk | ~100 GB free space minimum (images are big) |
| Network | Regular home WiFi — no special requirements |

I used **Docker Desktop** with the built-in Kubernetes. I did NOT use a real cloud provider or a separate VM. Everything runs locally via WSL2.

![Docker Desktop with Kubernetes running](screenshots/20_docker_desktop_kubernetes_running_environment.png)

> **Note:** You can see in the screenshot that Docker Desktop is using the WSL2 backend and Kubernetes shows as running at the bottom. This is the baseline you need before doing anything else.

---

## 2. Software Prerequisites


| Tool | Version I used | How to install |
|---|---|---|
| Docker Desktop | 4.28 | https://www.docker.com/products/docker-desktop |
| kubectl | 1.29.3 (bundled with Docker Desktop) | comes with Docker Desktop |
| Helm | 3.14.x | `winget install Helm.Helm` on Windows |
| Prometheus | v2.51.0 (deployed via Docker image) | `prom/prometheus:v2.51.0` — defined in `k8s/prometheus/prometheus-deployment.yaml` |
| Grafana | v10.4.0 (deployed via Docker image) | `grafana/grafana:10.4.0` — defined in `k8s/grafana/grafana-deployment.yaml` |
| Git | any recent version | for cloning the repo |
| curl | any | `winget install curl` or use Git Bash |
| Python 3 | 3.11+ | only needed for pretty-printing JSON output |
| Terminal | Git Bash or PowerShell | I used Git Bash — some curl commands may differ in PowerShell |

### Docker Desktop Settings

After installing Docker Desktop, you need to:

1. Open Settings → Resources → Advanced
2. Set Memory to at least **8 GB**
3. Set CPUs to at least **4**
4. Go to Settings → Kubernetes → Enable Kubernetes → Apply & Restart


### Verify kubectl works

```bash
kubectl cluster-info
kubectl get nodes
```

Expected:
```
NAME                 STATUS   ROLES           AGE   VERSION
desktop-control-plane   Ready    control-plane   ...   v1.29.x
```

One thing I noticed: `kubectl cluster-info` sometimes shows a TLS handshake error even when the cluster is running fine. Don't panic — if `kubectl get nodes` shows `Ready`, you're good.

---

## 3. Clone the Repository

```bash
git clone <repo-url>
cd Acc_Cloud_project
```

The folder structure you should see:

```
.
├── k8s/
│   ├── namespace/
│   ├── prometheus/
│   ├── grafana/
│   └── otel-demo/
├── logs/
├── paper/
├── slides/
├── screenshots/
├── README.md
└── TECHNICAL_README.md    ← you're reading this
```

---

## 4. Setting Up the Monitoring Stack


### Step 1 — Create the Namespaces

```bash
kubectl apply -f k8s/namespace/namespace.yaml
kubectl get namespaces
```

You should see `monitoring` and `otel-demo` in the list. If you only see the default Kubernetes namespaces, the yaml didn't apply correctly.

---

### Step 2 — Deploy Prometheus

```bash
# RBAC first — Prometheus needs ClusterRole to scrape pods/nodes
kubectl apply -f k8s/prometheus/prometheus-rbac.yaml

# ConfigMap with all 7 scrape job configs (scrape_interval: 15s globally)
kubectl apply -f k8s/prometheus/prometheus-configmap.yaml

# Alerting rules (5 rules: HighErrorRate, HighLatencyP95, PodCrashLooping, HighCpuUsage, ScrapeTargetDown)
kubectl apply -f k8s/prometheus/prometheus-rules.yaml

# Actual deployment (prom/prometheus:v2.51.0) + NodePort service on port 30090
# Data retention is set to 15 days via --storage.tsdb.retention.time=15d
kubectl apply -f k8s/prometheus/prometheus-deployment.yaml
```

Check the pod is running:

```bash
kubectl -n monitoring get pods
```

Wait until status is `Running` (usually takes 20-30 seconds). Then access the UI:

```bash
kubectl -n monitoring port-forward svc/prometheus 9090:9090
```

Open http://localhost:9090 in the browser. The Prometheus interface should load.

Go to **Status → Targets** to see which scrape jobs are active:

![Prometheus targets — all configured scrape jobs](screenshots/01_prometheus_targets_all_scrape_jobs.png)

You'll notice that `kubernetes-nodes` shows as DOWN with a TLS certificate error. This is expected — the node's kubelet certificate doesn't include the IP SAN for `172.18.0.2`, which is the WSL2 virtual IP. I kept it in the config because it shows up in targets and is still valuable as a scrape job definition, even if the actual scrape fails. See the known issues section below.

![kubernetes-apiservers UP but kubernetes-nodes DOWN with TLS error](screenshots/22_prometheus_targets_k8s_nodes_TLS_cert_IP_SANs_error.png)

The important thing at this stage is that `prometheus (1/1 up)` is green.

---

### Step 3 — Deploy Grafana

```bash
kubectl apply -f k8s/grafana/grafana-datasource.yaml
kubectl apply -f k8s/grafana/grafana-deployment.yaml
```

Wait for the Grafana pod to be Running:

```bash
kubectl -n monitoring get pods
```

Access the UI:

```bash
kubectl -n monitoring port-forward svc/grafana 3000:3000
```

Open http://localhost:3000 and log in with `admin` / `admin123` (or NodePort **http://localhost:30300** if not using port-forward).

The Prometheus datasource is pre-configured in `grafana-datasource.yaml`, so you don't need to add it manually. You can verify it's working under **Connections → Data Sources → Prometheus → Save & Test**.

#### Import the Dashboards

The most useful dashboard for this project is the **Prometheus 2.0 Overview** (Dashboard ID **3662**).

Go to **Dashboards → Import**, enter `3662` in the ID field, click Load, select Prometheus as the datasource, and click Import.

![Importing Prometheus 2.0 Overview dashboard by ID](screenshots/08_grafana_import_dashboard_prometheus_overview_id3662.png)

After import you should see the overview dashboard with uptime, total series count, memory chunks, etc.:

![Grafana Prometheus 2.0 Overview dashboard showing 32,926 total series](screenshots/05_grafana_prometheus_overview_dashboard.png)

The **Total Series** KPI is one of the key numbers from the experiment — we measured **32,926** active time series once the OTel demo was running:

![32,926 total series KPI panel](screenshots/04_grafana_32926_total_series_kpi.png)

---

### Step 4 — Deploy the OpenTelemetry Demo Application

Add the Helm chart repository:

```bash
helm repo add open-telemetry https://open-telemetry.github.io/opentelemetry-helm-charts
helm repo update
```

Install the demo with our custom values file. The values file disables the demo's built-in Grafana, Jaeger, Prometheus, and OpenSearch since we have our own:

```bash
helm install otel-demo open-telemetry/opentelemetry-demo \
  --namespace otel-demo \
  --values k8s/otel-demo/otel-demo-values.yaml \
  --wait --timeout 10m
```

Apply the services for the OTel Collector endpoints and the ExternalName service that lets the otel-demo namespace reach Prometheus by DNS name:

```bash
# Creates otel-collector-metrics (port 9464) and otel-collector-internal (port 8888) services
kubectl apply -f k8s/otel-demo/otel-collector-scrape.yaml

# Creates an ExternalName service in otel-demo pointing to prometheus.monitoring.svc.cluster.local
# This lets the OTel Collector resolve "prometheus" inside the otel-demo namespace
kubectl apply -f k8s/otel-demo/prometheus-externalname.yaml
```

Check all pods are up:

```bash
kubectl -n otel-demo get pods
```

All should eventually reach `Running` or `Completed`. There are 14 services total.

Access the demo application frontend:

```bash
kubectl -n otel-demo port-forward svc/otel-demo-frontendproxy 8080:8080
```

Open http://localhost:8080 — you should see the Telescope Store frontend:

![OTel Demo Application — Telescope Store frontend at localhost:8080](screenshots/16_otel_demo_app_telescope_store_frontend.png)

The app has a built-in load generator (Locust) that runs automatically. You don't need to do anything extra to generate traffic.

---

### Step 5 — Verify OTel Metrics Are Flowing into Prometheus

This is the critical step that confirms the two stacks are actually connected.

Go back to Prometheus (**http://localhost:9090**) → **Status → Targets**.

You should now see `otel-collector-metrics (1/1 up)`:

![OTel Collector metrics port 9464 showing 1/1 UP](screenshots/24_prometheus_targets_otel_collector_metrics_1of1_UP.png)

Try a test query in the Prometheus Graph UI:

```promql
http_server_duration_milliseconds_count
```

You should get results — these are OTel-instrumented metrics from the demo services:

![PromQL query showing http_server_duration_milliseconds_count with OTel labels](screenshots/10_promql_http_server_duration_milliseconds_count_labels.png)

If you get no results, the OTel collector might still be starting up. Wait 2-3 minutes and try again.

Also verify the alerting rules are loaded by clicking the **Alerts** tab:

![Prometheus Alerts page showing all 5 configured alerting rules](screenshots/26_prometheus_alerts_5_rules_HighLatencyP95_firing.png)

All 5 rules should appear: `HighErrorRate`, `HighLatencyP95`, `PodCrashLooping`, `HighCpuUsage`, `ScrapeTargetDown`. In the screenshot you can see `HighLatencyP95` is actually firing (1 active) because P95 latency under load exceeded 500ms — this confirms the alerting setup is working.

---

## 5. Running the Experiments

Make sure the Prometheus port-forward is running first. I usually open it in a separate terminal:

```bash
# In a separate terminal — leave this running
kubectl -n monitoring port-forward svc/prometheus 9090:9090
```

Then run the automated script:

```bash
bash logs/collect_metrics.sh
```

This runs 4 experiment steps and saves everything to `logs/`. It takes maybe 30 seconds.

Alternatively you can run individual queries manually. Here are the ones I used:

### Experiment 1 — Request and Error Rate

```bash
# Request rate per service (5-minute window)
curl 'http://localhost:9090/api/v1/query?query=rate(http_server_duration_milliseconds_count[5m])' \
  | python3 -m json.tool > logs/exp1_request_rate.json

# 5xx error rate
curl 'http://localhost:9090/api/v1/query?query=rate(http_server_duration_milliseconds_count{http_status_code=~"5.."}[5m])' \
  | python3 -m json.tool > logs/exp1_error_rate.json
```

### Experiment 2 — Latency Percentiles (P50 / P95 / P99)

Run these as PromQL queries in the browser or via curl:

```promql
histogram_quantile(0.50, rate(http_server_duration_milliseconds_bucket[5m]))
histogram_quantile(0.95, rate(http_server_duration_milliseconds_bucket[5m]))
histogram_quantile(0.99, rate(http_server_duration_milliseconds_bucket[5m]))
```

The graph output for P95 latency looks like this:

![P95 latency histogram_quantile graph in Prometheus](screenshots/12_promql_latency_p95_histogram_quantile_graph.png)

And the request rate graph per service:

![Request rate per service time series graph](screenshots/13_promql_request_rate_frontend_timeseries.png)

The actual values I measured for the `frontend-proxy` service (HTTP 200, port 8080) were:  
- **P50 = 149 ms**, **P95 = 2,305 ms**, **P99 = 4,675 ms**

The high P95/P99 values are partly because the Locust load generator runs a full end-to-end page load, which includes rendering and asset fetches.

### Experiment 3 — CPU and Memory per Pod

```bash
curl 'http://localhost:9090/api/v1/query?query=rate(container_cpu_usage_seconds_total{namespace="otel-demo"}[5m])' \
  | python3 -m json.tool > logs/exp3_cpu.json

curl 'http://localhost:9090/api/v1/query?query=container_memory_working_set_bytes{namespace="otel-demo"}' \
  | python3 -m json.tool > logs/exp3_memory.json
```

### Experiment 4 — Metric Cardinality Comparison

To count active time series in Prometheus:

```bash
curl http://localhost:9090/api/v1/query?query=prometheus_tsdb_head_series
```

For a breakdown by job label (shows how many series each scrape job contributes):

```promql
count by (job) ({__name__!=""})
```

---

## 6. Checking OTel Labels and Cardinality

One of the key findings in the paper is that OTel metrics have significantly more labels than plain Prometheus infra metrics. You can see this clearly by looking at the label set of any `http_server_duration_*` metric:

![OTel metric labels showing high cardinality from instrumented services](screenshots/09_promql_otel_metric_labels_high_cardinality.png)

The OTel SDK adds labels like `http.method`, `http.status_code`, `net.host.name`, `net.host.port`, `telemetry.sdk.name`, `service.name` etc. Compare this to a plain Prometheus scrape target which only has `job`, `instance`, and whatever the exporter exposes.

The baseline Prometheus-only series count before adding OTel was ~31,703:

![Grafana showing 31,703 total series — Prometheus-only baseline before OTel](screenshots/23_grafana_31703_series_baseline_prometheus_only.png)

After deploying the OTel demo and enabling the collector scrape, it went up to **32,926**. That's roughly +1,223 additional series from the OTel instrumented app.

---

## 7. Grafana — Final Dashboard State

After everything is running, the Grafana Overview dashboard shows storage metrics, scrape durations, and overall health:

![Grafana dashboard showing errors, uptime, and storage panels](screenshots/07_grafana_errors_failures_uptime_storage_panel.png)

The series count panel and appended samples rate are useful for understanding Prometheus scrape performance:

![Grafana series count and appended samples chart](screenshots/06_grafana_series_count_and_appended_samples.png)

---

## 8. Known Issues and Workarounds

**kubernetes-nodes TLS error**

`kubernetes-nodes (0/1 up)` will always be DOWN with this error:
```
tls: failed to verify certificate: x509: cannot validate certificate for 172.18.0.2 
because it doesn't contain any IP SANs
```
This is a known WSL2 + Docker Desktop limitation. The kubelet's certificate is issued for the hostname `desktop-control-plane` but Prometheus tries to reach it by IP. Fix: add `insecure_skip_verify: true` to the `kubernetes-nodes` scrape job in `prometheus-configmap.yaml`. I chose not to do this for the experiment to keep the config realistic.

**otel-collector-internal (port 8888) always DOWN**

The internal telemetry port of the OTel Collector is not exposed as a ClusterIP service by the Helm chart by default. The `otel-collector-metrics` job (port 9464) works fine — that's the Prometheus exporter. The internal one is less critical.

**Helm install timeout**

If `helm install` times out, the images are probably still downloading. Run:
```bash
kubectl -n otel-demo get pods
```
Wait for all pods to reach Running, then retry the port-forward commands. You don't need to re-install.

**Port 9090 already in use**

If you already have something on port 9090, use a different local port:
```bash
kubectl -n monitoring port-forward svc/prometheus 19090:9090
```
Then replace `localhost:9090` with `localhost:19090` in all commands.

---

## 9. Teardown

When you're done:

```bash
helm uninstall otel-demo --namespace otel-demo

kubectl delete -f k8s/grafana/
kubectl delete -f k8s/prometheus/
kubectl delete -f k8s/namespace/namespace.yaml
```

The namespaces and all resources will be removed. Docker Desktop keeps the images cached, so the next install is faster.

---

## 10. Experiment Output Files

All results are in the `logs/` directory:

| File | Contents |
|---|---|
| `exp1_request_rate.json` | Per-service HTTP request rate (req/s) |
| `exp1_error_rate.json` | 5xx error rate per service |
| `exp2_latency_p50.json` | P50 latency in ms per service |
| `exp2_latency_p95.json` | P95 latency in ms per service |
| `exp2_latency_p99.json` | P99 latency in ms per service |
| `exp3_cpu.json` | CPU usage rate per pod in otel-demo namespace |
| `exp3_memory.json` | Memory working set bytes per pod |

The JSON files are raw Prometheus API responses. To read a specific value, look for the `"result"` array — each entry has a `"metric"` object (the labels) and a `"value"` array `[timestamp, "value_string"]`.

---
