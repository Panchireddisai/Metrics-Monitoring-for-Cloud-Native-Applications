<<<<<<< HEAD
# Technical README — Metrics Monitoring for Cloud-Native Applications

**Project:** Metrics Monitoring for Cloud-Native Applications Comparing Prometheus Direct Scraping vs. OpenTelemetry Pipeline on Kubernetes  
**Course:** Applied Cloud Computing — HAW Kiel  
**Author:** Sai Kiran Panchireddi · Matriculation: 953658

---

## Table of Contents

1. [Research Question](#1-research-question)
2. [Prerequisites](#2-prerequisites)
3. [Repository Structure](#3-repository-structure)
4. [Environment Setup](#4-environment-setup)
5. [Deployment — Step by Step](#5-deployment--step-by-step)
6. [Verification](#6-verification)
7. [Running the Experiments](#7-running-the-experiments)
8. [Experiment Results](#8-experiment-results)
9. [PromQL Reference](#9-promql-reference)
10. [Alert Rules Reference](#10-alert-rules-reference)
11. [Troubleshooting](#11-troubleshooting)
12. [Teardown](#12-teardown)

---

## 1. Research Question

> **How does a Prometheus/Grafana-based monitoring stack compare to OpenTelemetry-instrumented metrics collection in terms of observability coverage, configuration effort, and alerting capability for cloud-native microservice applications deployed on Kubernetes?**

### Project Overview

For this project I set up two different monitoring stacks on the same Kubernetes cluster and measured how they compare:

- **Stack 1** – Prometheus + Grafana, scraping pod metrics directly via annotations
- **Stack 2** – The same thing, but with OpenTelemetry SDKs in the application and an OTel Collector in between

I wanted to see how much extra visibility you actually get from OTel compared to just running Prometheus, and whether it's worth the added setup complexity. The main things I looked at were cardinality (how many time series), latency metrics, error rates, and how much CPU/RAM the Collector uses.

---

Two stacks were deployed and measured side by side:

| Stack | Description |
|-------|-------------|
| **Stack 1** | Prometheus scrapes Kubernetes pod/node metrics directly (annotation-based, zero code changes) |
| **Stack 2** | OTel SDK → OTel Collector → Prometheus (app-level instrumentation via OTLP) |

---

> **⚠️ LaTeX compilation note:** The file `paper/IEEEtran.cls` in this repository is a 0-byte placeholder left from a failed installation attempt. **Delete it before compiling the paper.** The LaTeX build system will find the real `IEEEtran.cls` from your TeX distribution automatically once the empty file is removed.

---

## 2. Prerequisites

### 2.1 Hardware Requirements

| Component | Minimum Required | Used in This Project |
|-----------|-----------------|----------------------|
| RAM | 8 GB allocated to Docker | 8 GB |
| CPU | 4 cores allocated to Docker | 4 cores (Intel Core i7) |
| Disk | 20 GB free | ~100 GB free recommended |
| OS | Windows 10/11 with WSL2 | Windows 11 |

### 2.2 Software Requirements

| Tool | Version | How to Install |
|------|---------|---------------|
| Docker Desktop | **4.28** | https://www.docker.com/products/docker-desktop |
| Kubernetes | **v1.29** | Bundled with Docker Desktop — enable in Settings → Kubernetes |
| Helm | **v3.14** | `winget install Helm.Helm` or https://helm.sh/docs/intro/install/ |
| kubectl | v1.29 | Bundled with Docker Desktop |
| Git | any recent | https://git-scm.com |
| curl | any | Bundled with Git Bash; `winget install curl` for PowerShell |

### 2.3 Docker Desktop Configuration

Open **Settings → Resources → Advanced** and configure:

```
Memory:  8 GB  (minimum — less than this causes OOM kills on otel-demo pods)
CPUs:    4
Swap:    2 GB
```

Then navigate to **Settings → Kubernetes** → enable **Enable Kubernetes** → click **Apply & Restart**.

![Infrastructure Setup](Screenshots/Infrastructure%20Setup%20.png)

Confirm the cluster is accessible:

```bash
kubectl cluster-info
# Expected:
# Kubernetes control plane is running at https://127.0.0.1:6443
```

### 2.4 Add Helm Repositories

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo add open-telemetry https://open-telemetry.github.io/opentelemetry-helm-charts
helm repo update
```

---

## 3. Repository Structure

```
Acc_Cloud_project/
├── k8s/
│   ├── namespace/
│   │   └── namespace.yaml                        # Creates monitoring + otel-demo namespaces
│   ├── prometheus/
│   │   ├── prometheus-configmap.yaml             # 7 scrape jobs, 15s global interval
│   │   ├── prometheus-deployment.yaml            # Prometheus v2.51.0
│   │   ├── prometheus-rbac.yaml                  # ClusterRole + ClusterRoleBinding + ServiceAccount
│   │   ├── prometheus-kubelet-rbac.yaml          # ClusterRole for cAdvisor / kubelet metrics
│   │   └── prometheus-rules.yaml                 # 5 alerting rules
│   ├── grafana/
│   │   ├── grafana-deployment.yaml               # Grafana v10.4.0
│   │   ├── grafana-datasource.yaml               # Auto-provisioned Prometheus datasource
│   │   ├── grafana-dashboard-configmap.yaml      # Dashboard 3662 (Prometheus 2.0 Overview)
│   │   └── provisioning/
│   │       └── grafana-dashboard-provisioner.yaml
│   ├── otel-demo/
│   │   ├── otel-demo-values.yaml                 # OTel Demo Helm overrides (v1.9.0)
│   │   ├── otel-collector-scrape.yaml            # ExternalName services for Collector ports
│   │   └── prometheus-externalname.yaml          # Exposes Prometheus to otel-demo namespace
│   └── alertmanager/
│       └── alertmanager-deployment.yaml
├── logs/                                         # Experiment output (JSON — saved PromQL results)
│   ├── collect_metrics.sh                        # Script that produced all JSON files below
│   ├── collect_metrics.ps1                       # PowerShell equivalent (Windows)
│   ├── stack1_series_count.json                  # Exp 1: Stack 1 baseline TSDB series
│   ├── exp4_tsdb_series_count.json               # Exp 1: Stack 2 total TSDB series (~44,558)
│   ├── exp4_series_by_job.json                   # Exp 1: Series count per scrape job
│   ├── stack2_series_count.json                  # Exp 1: otel-collector-metrics job series (~7,605)
│   ├── exp2_latency_p50.json                     # Exp 2: P50 latency = 148.61 ms
│   ├── exp2_latency_p95.json                     # Exp 2: P95 latency = 2,305 ms
│   ├── exp2_latency_p99.json                     # Exp 2: P99 latency = 4,675 ms
│   ├── exp2_latency_p050.json                    # Exp 2: P50 (zero-padded, re-run)
│   ├── exp2_latency_p095.json                    # Exp 2: P95 (zero-padded, re-run)
│   ├── exp2_latency_p099.json                    # Exp 2: P99 (zero-padded, re-run)
│   ├── exp1_request_rate.json                    # Exp 3: HTTP request rates by method/status
│   ├── exp1_error_rate.json                      # Exp 3: HTTP 5xx rates (all zeros — no errors)
│   ├── exp3_cpu.json                             # Exp 4: CPU per container (otel-demo ns)
│   ├── exp3_memory.json                          # Exp 4: Memory per container (otel-demo ns)
│   ├── exp4_recommendations_counter.json         # OTel metric: recommendation service calls
│   ├── exp4_feature_flag_evaluations.json        # OTel metric: feature flag evaluations
│   └── exp4_kafka_consumer.json                  # OTel metric: Kafka consumer lag
├── paper/
│   ├── seminar_paper_IEEE.tex                    # IEEE-format LaTeX source (main deliverable)
│   ├── Research_paper.pdf                        # Compiled PDF output
│   └── cloud monitoring metrics.pptx            # Final presentation slides (16 slides)
├── Screenshots/                                  # Live system evidence (Prometheus + Grafana UI)
├── apply-fixes.sh                                # Incremental fix script (historical — run reproduce.sh instead)
├── reproduce.sh                                  # Full end-to-end reproduction script
├── Declaration_AI_usage_filled.docx             # AI usage declaration (HAW Kiel requirement)
├── Declaration_AI_usage.pdf                     # Original blank form (for reference)
├── EXPERIMENTS.md                                # Experiment-to-file mapping + PromQL queries
└── README.md                                     # This file
```

---

## 4. Environment Setup

### 4.1 The Application Under Test

I used the CNCF OpenTelemetry Demo app (v1.9.0) — a fake e-commerce store built out of 14 microservices in 8 different languages (Go, Python, Java, .NET, Node.js, Ruby, PHP, Rust). It already has OTel instrumentation baked in and ships with a Locust load generator, so I didn't have to write any traffic scripts.

The services are: Frontend · Cart · Checkout · Payment · ProductCatalog · Shipping · Email · Ad · FraudDetection · Recommendation · Currency · Quote · LoadGenerator · Collector. All metrics are sent over OTLP/gRPC on port 4317 to the Collector.

![All Pods Running](Screenshots/pods%20running%20(2).png)

### 4.2 Monitoring Architecture

**Stack 1 — Prometheus Direct Scraping (Baseline)**

```
Kubernetes Pods  (annotation: prometheus.io/scrape: "true")
      │
      │  HTTP Pull — every 15 s
      ▼
Prometheus v2.51.0  ──►  TSDB  ──►  Grafana v10.4.0
  7 scrape jobs configured   41,016 series (Stack 1)
  6 target groups in UI
  all active endpoints UP
```

**Stack 2 — OTel Pipeline (Full Stack)**

```
14 OTel-instrumented services
      │
      │  OTLP/gRPC (port 4317)
      ▼
OTel Collector  ──►  Prometheus Exporter (port 9464)
                          7,605 series (otel-collector-metrics job)
                          of which 3,542 are net-new vs Stack 1
                               │
                               │  HTTP Pull — every 15 s
                               ▼
                         Prometheus  ──►  Grafana
                         44,558 series (Stack 2)
```

---

## 5. Deployment — Step by Step

### Step 1 — Create Namespaces

```bash
kubectl apply -f k8s/namespace/namespace.yaml
```

Verify:

```bash
kubectl get namespaces | grep -E "monitoring|otel-demo"
# Expected output:
# monitoring   Active   Xs
# otel-demo    Active   Xs
```

### Step 2 — Deploy Prometheus

```bash
# RBAC must be applied first — Prometheus needs cluster-wide read access
kubectl apply -f k8s/prometheus/prometheus-rbac.yaml

# Apply scrape configuration and alert rules
kubectl apply -f k8s/prometheus/prometheus-configmap.yaml
kubectl apply -f k8s/prometheus/prometheus-rules.yaml

# Deploy Prometheus v2.51.0
kubectl apply -f k8s/prometheus/prometheus-deployment.yaml
```

Wait for the pod to be ready:

```bash
kubectl rollout status deployment/prometheus -n monitoring
# Expected: deployment "prometheus" successfully rolled out
```

Verify Prometheus is accessible:

```bash
kubectl port-forward -n monitoring svc/prometheus 9090:9090
# Open http://localhost:9090 in your browser
```

### Step 3 — Deploy Grafana

```bash
kubectl apply -f k8s/grafana/grafana-datasource.yaml
kubectl apply -f k8s/grafana/grafana-dashboard-configmap.yaml
kubectl apply -f k8s/grafana/provisioning/grafana-dashboard-provisioner.yaml
kubectl apply -f k8s/grafana/grafana-deployment.yaml
```

> **Auto-provisioned:** The Prometheus datasource URL `http://prometheus.monitoring.svc.cluster.local:9090` is pre-configured via ConfigMap — no manual Grafana setup is required.

Verify:

```bash
kubectl get pods -n monitoring
# Expected: grafana-* pod shows Running 1/1
```

### Step 4 — Deploy OTel Demo App

```bash
helm install otel-demo open-telemetry/opentelemetry-demo \
  --namespace otel-demo \
  --version 0.26.3 \
  -f k8s/otel-demo/otel-demo-values.yaml
```

> **Version note:** Helm chart version `0.26.3` corresponds to **OpenTelemetry Demo application v1.9.0**. These are two separate version numbers — the chart version and the app version are not the same.

Wait for all 14 microservices to reach Running state (~3–5 minutes):

```bash
kubectl get pods -n otel-demo --watch
# All pods must show STATUS=Running and READY=1/1 before proceeding
```

### Step 5 — Expose OTel Collector to Prometheus

```bash
# Create ExternalName services so Prometheus (monitoring ns) can reach Collector (otel-demo ns)
kubectl apply -f k8s/otel-demo/otel-collector-scrape.yaml

# Expose Prometheus endpoint back to otel-demo namespace
kubectl apply -f k8s/otel-demo/prometheus-externalname.yaml
```

The OTel Collector exposes two Prometheus scrape endpoints:

| Endpoint | Port | Content |
|----------|------|---------|
| `otel-collector-metrics` | **9464** | All 14 app services — OTLP → Prometheus bridge (7,605 series) |
| `otel-collector-internal` | **8888** | Collector self-metrics (queue depth, dropped spans, memory) |

### Step 6 — Deploy Alertmanager

```bash
kubectl apply -f k8s/alertmanager/alertmanager-deployment.yaml
```

### Final Check — All Components Running

```bash
kubectl get pods -n monitoring
kubectl get pods -n otel-demo
```

**Expected state — all pods Running:**

```
NAMESPACE    NAME                           READY   STATUS    RESTARTS   AGE
monitoring   prometheus-xxxxxxxxx-xxxxx     1/1     Running   0          Xm
monitoring   grafana-xxxxxxxxx-xxxxx        1/1     Running   0          Xm
monitoring   alertmanager-xxxxxxxxx-xxxxx   1/1     Running   0          Xm
otel-demo    otel-demo-frontend-*           1/1     Running   0          Xm
otel-demo    otel-demo-cartservice-*        1/1     Running   0          Xm
otel-demo    otel-demo-otelcol-*           1/1     Running   0          Xm
... (14 services total in otel-demo)
```

---

## 6. Verification

### 6.1 Access URLs

| Service | URL | Credentials |
|---------|-----|-------------|
| Prometheus | http://localhost:9090 | None |
| Grafana | http://localhost:3000 | `admin` / `admin` |
| OTel Demo App | http://localhost:8080 | None |
| Alertmanager | http://localhost:9093 | None |

### 6.2 Verify Prometheus Targets

Seven scrape jobs are configured. Six target groups appear in the Prometheus Targets UI (the `kubernetes-pods` job discovers individual pod endpoints via annotations rather than a single static endpoint). All active scrape endpoints must show status **UP**.

Open http://localhost:9090/targets:

![Prometheus Scrape Targets](Screenshots/Prometheus%20Time%20Series%20Collection%20and%20Processing%20Server%20-%20Google%20Chrome%2018-06-2026%2020_01_18.png)

| Job Name | Expected Status | Endpoint |
|----------|----------------|----------|
| `otel-collector-metrics` | **UP** | `otel-demo` namespace, port 9464 |
| `otel-collector-internal` | **UP** | `otel-demo` namespace, port 8888 |
| `prometheus` | **UP** | `localhost:9090` (self-scrape) |
| `kubernetes-apiservers` | **UP** | HTTPS, port 6443 |
| `kubernetes-nodes` | **UP** | HTTPS + `insecure_skip_verify: true` |
| `kubernetes-cadvisor` | **UP** | HTTPS, path `/metrics/cadvisor` |

### 6.3 Verify OTel Pipeline is Live

Run at http://localhost:9090/graph:

```promql
count({job="otel-collector-metrics"})
```

**Expected result: 7,605** — confirms all 14 app services are flowing through the OTel Collector pipeline.

![OTel Collector Series Count](Screenshots/count%28%7Bjob%3Dotel-collector-metrics%7D%29%20time%20series.png)

### 6.4 Verify Total Series Count

```promql
prometheus_tsdb_head_series
```

**Expected result: ~44,558** (Stack 2 with full OTel pipeline active)

![Total Series Count Stack 2](Screenshots/live_stack2_count.png)

### 6.5 Verify Grafana Dashboard

1. Open http://localhost:3000
2. Navigate to **Dashboards → Prometheus 2.0 Overview** (Dashboard ID: 3662)
3. Confirm the following values:

| Panel | Expected Value |
|-------|---------------|
| Total Series | ~44,558 |
| Uptime | ~97.84% |
| Memory Chunks | ~141,504 |

![Grafana Dashboard Overview](Screenshots/Prometheus%202.0%20Overview%20-%20Dashboards%20-%20Grafana%20-%20Google%20Chrome%2019-06-2026%2016_27_54.png)

### 6.6 Verify Alert Rules

Open http://localhost:9090/alerts — all 5 rules must be loaded. The active/inactive state depends on current workload conditions.

During testing no HTTP 5xx errors were observed, therefore the `HighErrorRate` alert did not fire. The `HighLatencyP95` rule was tested by generating sustained traffic and was able to trigger when latency exceeded the configured threshold.

![Alert Rules](Screenshots/Alerting%20.png)

| Rule | Condition | Measured State |
|------|-----------|----------------|
| `HighErrorRate` | 5xx > 5% for 2 min | **Inactive** — 0.0 req/s errors observed |
| `HighLatencyP95` | P95 > 500 ms per service | Inactive |
| `PodCrashLooping` | > 3 restarts / 15 min | **Inactive** — 0 restarts |
| `HighCpuUsage` | > 80% of 1 core | **Inactive** — max 0.72 cores (load-gen) |
| `ScrapeTargetDown` | `up == 0` | **Inactive** — all 6 targets UP |

---

## 7. Running the Experiments

> The Locust load generator runs automatically inside the OTel Demo deployment. No manual traffic generation is required. Wait ~5 minutes after all pods are Running before querying, so the TSDB accumulates stable data.

### Experiment 1 — Metric Cardinality

**Measure Stack 1 baseline** — run this query before applying Step 5 (OTel Collector not yet scraped).

> **Important:** Allow Prometheus to run for at least **10 minutes** before recording the Stack 1 baseline so the TSDB series count stabilizes. Querying too early will return a lower count that does not reflect steady-state cardinality.

```promql
prometheus_tsdb_head_series
# Expected: ~41,016
```

**Measure Stack 2** — after full deployment:

```promql
prometheus_tsdb_head_series
# Expected: ~44,558

# Per-job breakdown
count by(job) ({__name__!=""})
```

![Series by Job — Table](Screenshots/count%20by%28job%29%20%28%7B__name__%21%3D%7D%29%20table.png)

![Series by Job — Time Series](Screenshots/count%20by%28job%29%20%28%7B__name__%21%3D%7D%29%20time%20series.png)

### Experiment 2 — Application Latency

These queries only work with Stack 2 because the application exposes OpenTelemetry histogram metrics. In this deployment, Stack 1 collected infrastructure metrics only and therefore could not calculate application latency percentiles.

```promql
# P50 — median latency
histogram_quantile(0.50,
  rate(http_server_duration_milliseconds_bucket{
    http_method="GET", http_status_code="200"
  }[5m])
)

# P95 — 95th percentile
histogram_quantile(0.95,
  rate(http_server_duration_milliseconds_bucket[5m])
)

# P99 — tail latency
histogram_quantile(0.99,
  rate(http_server_duration_milliseconds_bucket[5m])
)
```

![P95 Latency Time Series](Screenshots/latency%200.95%20time%20series.png)

![P99 Latency Table](Screenshots/latency%200.99%20table.png)

### Experiment 3 — Error Rate

```promql
# 5xx error rate (should be zero under normal load)
rate(http_server_duration_milliseconds_count{
  http_status_code=~"5.."
}[5m])

# Successful HTTP 200 traffic
rate(http_server_duration_milliseconds_count{
  http_status_code="200"
}[5m])
```

![Per-Service Request Rates](Screenshots/per-service%20request%20rates%20with%20OTel%20labels%20table.png)

### Experiment 4 — Resource Usage (OTel Collector)

```promql
# CPU per container (otel-demo namespace only)
rate(container_cpu_usage_seconds_total{
  namespace="otel-demo",
  container!=""
}[5m])

# Memory (working set) per container
container_memory_working_set_bytes{
  namespace="otel-demo",
  container!=""
}
```

![CPU Consumers](Screenshots/cpu%20consumers%20time%20series.png)

![Memory Consumers](Screenshots/top%20memrory%20consumers%20time%20series.png)

> **Scope note:** Experiment 4 was scoped to the `otel-demo` namespace only. Prometheus (in the `monitoring` namespace) and the Kubernetes API server (in `kube-system`) were not isolated in this measurement.

### Experiment 5 — Series Count by Job

```promql
count by(job) ({__name__!=""})
```

Save the result as JSON for reproducibility:

```bash
curl -s 'http://localhost:9090/api/v1/query' \
  --data-urlencode 'query=count by(job) ({__name__!=""})' \
  | python3 -m json.tool > logs/exp4_series_by_job.json
```

---

## 8. Experiment Results

### 8.1 Metric Cardinality — Primary Finding

| Measurement | Value | Data Source |
|-------------|-------|-------------|
| Stack 1 series (infra only, OTel Collector DOWN) | **41,016** | `prometheus_tsdb_head_series` |
| Stack 2 series (app + infra, OTel Collector UP) | **44,558** | `prometheus_tsdb_head_series` |
| OTel app-level delta | **+3,542** | 44,558 − 41,016 |
| Relative cardinality increase | **+8.6%** | 3,542 ÷ 41,016 |
| OTel Collector job series specifically | **7,605** | `count({job="otel-collector-metrics"})` |
| TSDB memory chunks | **141,504** | `prometheus_tsdb_head_chunks` |
| Grafana Prometheus uptime | **97.84%** | Grafana dashboard |

Honestly the +8.6% was lower than I expected going in — with 14 services all emitting OTel metrics I assumed the cardinality jump would be much bigger. The Collector batches and aggregates quite well.

### 8.2 Application Latency Visibility (Stack 2 only)

| Percentile | Measured Value | PromQL Quantile |
|-----------|---------------|-----------------|
| P50 (median) | **149 ms** | `histogram_quantile(0.50, ...)` |
| P95 | **2,305 ms** | `histogram_quantile(0.95, ...)` |
| P99 | **4,675 ms** | `histogram_quantile(0.99, ...)` |

> These latency measurements were only available after enabling OpenTelemetry instrumentation. In the baseline deployment (Stack 1), Prometheus collected infrastructure metrics only, so application response time percentiles such as P50, P95 and P99 could not be measured.

![Latency Stack 2](Screenshots/live_stack2_latency.png)

### 8.3 Error Rate

| Metric | Value |
|--------|-------|
| HTTP 5xx error rate | **0.0 req/s** — zero errors across all routes |
| HTTP 200 GET rate | **0.35 req/s** |
| HTTP 200 POST rate | **0.09 req/s** |
| `HighErrorRate` alert | **Did not fire** (threshold: > 5% for 2 min) |

### 8.4 Observed Resource Consumption (Experiment 4)

> **Note:** Experiment 4 measures **observed resource consumption** and not a controlled before-vs-after overhead benchmark. The figures represent the OTel Collector's consumption during steady-state operation alongside the full OTel Demo workload, not an isolated incremental cost measurement.

| Component | CPU Usage | Memory Usage |
|-----------|-----------|--------------|
| **OTel Collector** | **0.07 cores** | **109 MB** |
| Load Generator (Locust) | 0.72 cores | 1,089 MB |
| Kafka | 0.17 cores | 587 MB |
| Fraud Detection | — | 248 MB |

### 8.5 Stack Comparison Summary

| Dimension | Stack 1 — Prometheus Direct | Stack 2 — OTel Pipeline |
|-----------|----------------------------|--------------------------|
| Metric Richness | 41,016 series (infra only) | 44,558 series (app + infra) |
| Setup Complexity | Lower deployment complexity | Higher — OTel SDK per service + Collector |
| Code Changes Required | **Zero** — annotation-based | OTel SDK per service |
| Application Latency Visibility | **Not measurable** | P50 149ms / P95 2,305ms / P99 4,675ms |
| Telemetry Standard | Prometheus exposition format | Vendor-neutral OpenTelemetry (OTLP) |
| Troubleshooting Information | Infrastructure metrics only | Infrastructure + application metrics |
| CPU Overhead | Not isolated (exp3 = otel-demo ns only) | OTel Collector: **0.07 cores** |
| Memory Overhead | Not isolated (exp3 = otel-demo ns only) | OTel Collector: **109 MB** |
| Alerting Coverage | Infra + basic pod health | App errors, latency per service |

### Things that took longer than expected

Cross-namespace scraping was the biggest headache. Prometheus sits in the `monitoring` namespace, the Collector is in `otel-demo` — getting the ExternalName services right and then figuring out why targets were still showing as unreachable took a few hours.

The TLS issue with `kubernetes-nodes` also burned some time. The kubelet certificate on Docker Desktop doesn't include the WSL2 bridge IP as a SAN, so standard TLS verification just fails. `insecure_skip_verify: true` fixes it but I had to dig through Prometheus logs to understand why the target was DOWN in the first place.

One thing I didn't expect: the Experiment 4 cAdvisor queries returned empty results at first, not because of a bug in the query but because the kubelet RBAC for `/metrics/cadvisor` is a separate ClusterRole from the general Prometheus RBAC. Easy to miss.

Overall the OTel setup has more moving parts, but once everything is wired up it gives you much more to work with — latency percentiles and per-route request rates aren't something you can get from infrastructure scraping alone.

---

## 9. PromQL Reference

### Cardinality

```promql
# Total active time series in TSDB
prometheus_tsdb_head_series

# Series per scrape job
count by(job) ({__name__!=""})

# OTel Collector app-level series only
count({job="otel-collector-metrics"})

# TSDB memory chunks
prometheus_tsdb_head_chunks
```

### Latency

```promql
# P50 median
histogram_quantile(0.50, rate(http_server_duration_milliseconds_bucket[5m]))

# P95
histogram_quantile(0.95, rate(http_server_duration_milliseconds_bucket[5m]))

# P99 — tail latency
histogram_quantile(0.99, rate(http_server_duration_milliseconds_bucket[5m]))
```

### Traffic and Errors

```promql
# Per-service, per-route request rate (OTel labels)
rate(http_server_duration_milliseconds_count{http_status_code="200"}[5m])

# HTTP 5xx error rate
rate(http_server_duration_milliseconds_count{http_status_code=~"5.."}[5m])

# Error ratio (used in HighErrorRate alert)
sum(rate(http_server_duration_milliseconds_count{http_status_code=~"5.."}[5m]))
/
sum(rate(http_server_duration_milliseconds_count[5m]))
```


### Resource Usage

```promql
# CPU per container (otel-demo namespace)
rate(container_cpu_usage_seconds_total{namespace="otel-demo", container!=""}[5m])

# Memory working set per container (excludes kernel page cache)
container_memory_working_set_bytes{namespace="otel-demo", container!=""}

# OTel Collector only (container name as it appears in cAdvisor labels)
rate(container_cpu_usage_seconds_total{namespace="otel-demo", container="opentelemetry-collector"}[5m])
container_memory_working_set_bytes{namespace="otel-demo", container="opentelemetry-collector"}
```

### Custom OTel Application Metrics

```promql
# Recommendations served
app_recommendations_counter_total

# Feature flag evaluations
feature_flag_evaluation_requests_total

# Kafka records consumed (fraud detection)
kafka_consumer_records_consumed_total
```

---

## 10. Alert Rules Reference

All 5 rules are defined in `k8s/prometheus/prometheus-rules.yaml` and evaluate metrics available only in Stack 2.

| Alert | Threshold | Duration | Observed During Experiments |
|-------|-----------|----------|-----------------------------|
| `HighErrorRate` | 5xx > 5% of requests | 2 min | **Did not fire** — 0 errors observed |
| `HighLatencyP95` | P95 > 500 ms per service | 2 min | Can trigger at `frontend-proxy` (P95 = 2,305 ms) |
| `PodCrashLooping` | > 3 restarts in 15 min | 5 min | Did not fire |
| `HighCpuUsage` | > 0.8 cores per container | 5 min | Did not fire |
| `ScrapeTargetDown` | `up == 0` for any target | 1 min | Did not fire |

Access the Alertmanager UI at any time:

```bash
kubectl -n monitoring port-forward svc/alertmanager 9093:9093
# open http://localhost:9093
```

To replace the webhook receiver with a real notification channel, edit `alertmanager.yml` in `k8s/alertmanager/alertmanager-deployment.yaml` — the config block includes commented examples for Slack, PagerDuty, and email.

---

## 11. Troubleshooting

### `kubernetes-nodes` target is DOWN in Prometheus

**Symptom:** Targets page shows `kubernetes-nodes` as DOWN with a TLS certificate error.

**Cause:** Docker Desktop's kubelet certificate doesn't include the WSL2 bridge IP (`172.18.x.x`) as a Subject Alternative Name, so TLS verification fails. This is a known Docker Desktop + WSL2 quirk, not a config mistake.

**Fix:** `insecure_skip_verify: true` is already set in `prometheus-configmap.yaml`. If it's still DOWN after applying the configmap, Prometheus is probably running the old config — restart it:

```bash
kubectl apply -f k8s/prometheus/prometheus-configmap.yaml
kubectl -n monitoring rollout restart deployment/prometheus
kubectl -n monitoring rollout status deployment/prometheus --timeout=60s
```

---

### Experiment 4 returns empty results (no otel-demo pod data)

**Symptom:** `rate(container_cpu_usage_seconds_total{namespace="otel-demo"}[5m])` returns `result: []`.

**Cause:** cAdvisor metrics (`/metrics/cadvisor`) need their own ClusterRole — the general Prometheus RBAC doesn't cover this subresource. Prometheus gets a `403 Forbidden` silently and just returns no data.

**Fix:** Apply both RBAC files and restart:

```bash
kubectl apply -f k8s/prometheus/prometheus-rbac.yaml
kubectl apply -f k8s/prometheus/prometheus-kubelet-rbac.yaml
kubectl -n monitoring rollout restart deployment/prometheus
```

---

### Grafana dashboard is missing or shows "No data"

**Symptom:** Grafana opens but the Prometheus 2.0 Overview dashboard is not visible, or panels show "No data".

**Cause A — ConfigMap not applied:**
```bash
kubectl apply -f k8s/grafana/grafana-dashboard-configmap.yaml
kubectl apply -f k8s/grafana/provisioning/grafana-dashboard-provisioner.yaml
kubectl -n monitoring rollout restart deployment/grafana
kubectl -n monitoring rollout status deployment/grafana --timeout=60s
```

**Cause B — Wrong data source URL.** Verify in Grafana → Connections → Data Sources → Prometheus → Test. The URL must be `http://prometheus.monitoring.svc.cluster.local:9090` (cluster-internal DNS, not localhost).

---

### OTel Demo Helm install times out

**Symptom:** `helm install` hangs or pods stay in `Pending` / `ImagePullBackOff`.

**Cause:** First-time image pull for 14 containers can easily take 5–10 minutes depending on your connection. The default Helm timeout isn't generous enough.

**Fix:** Add `--timeout 15m` and let it run:

```bash
helm upgrade --install otel-demo open-telemetry/opentelemetry-demo \
  --namespace otel-demo --version 0.26.3 \
  --values k8s/otel-demo/otel-demo-values.yaml \
  --wait --timeout 15m
```

If pods are `Pending`, check: `kubectl describe node`. Docker Desktop needs at least 4 CPUs and 8 GB RAM.

---

### `collect_metrics.sh` produces empty `result: []`

**Symptom:** JSON files are written but the `result` array is empty.

**Cause:** Usually either the pods aren't fully up yet, or Locust hasn't had enough time to generate traffic and populate the histograms.

**Fix:**
1. Check pods first: `kubectl -n otel-demo get pods` — everything should be `Running 1/1`.
2. Wait a couple of minutes after pods are ready before running the script — the TSDB needs time to accumulate data.
3. If that's fine, make sure the port-forward is actually running: `curl -s http://localhost:9090/-/ready`

---


## 12. Teardown

Remove all project resources from the cluster when done:

```bash
# Remove Stack 2 (OTel Demo Helm release and all its pods)
helm uninstall otel-demo -n otel-demo

# Remove Stack 1 (Prometheus, Grafana, Alertmanager and all config)
kubectl delete namespace monitoring

# Remove the otel-demo namespace
kubectl delete namespace otel-demo

# Confirm everything is gone
kubectl get all -n monitoring 2>/dev/null || echo "monitoring namespace removed"
kubectl get all -n otel-demo  2>/dev/null || echo "otel-demo namespace removed"
```

ClusterRole and ClusterRoleBinding are cluster-scoped, so they don't get deleted with the namespace. Clean those up separately:

```bash
kubectl delete clusterrole prometheus prometheus-kubelet-access 2>/dev/null || true
kubectl delete clusterrolebinding prometheus prometheus-kubelet-access 2>/dev/null || true
```

To remove the Helm repository:

```bash
helm repo remove open-telemetry
```

---

*Sai Kiran Panchireddi · Matr. 953658 · HAW Kiel Applied Cloud Computing*
=======
# Metrics Monitoring for Cloud-Native Applications



## Getting started

To make it easy for you to get started with GitLab, here's a list of recommended next steps.

Already a pro? Just edit this README.md and make it your own. Want to make it easy? [Use the template at the bottom](#editing-this-readme)!

## Add your files

* [Create](https://docs.gitlab.com/user/project/repository/web_editor/#create-a-file) or [upload](https://docs.gitlab.com/user/project/repository/web_editor/#upload-a-file) files
* [Add files using the command line](https://docs.gitlab.com/topics/git/add_files/#add-files-to-a-git-repository) or push an existing Git repository with the following command:

```
cd existing_repo
git remote add origin https://gitlab.iue.haw-kiel.de/acc-mp/acc_sose26/studentprojects_sose26/uel-2/panchireddi/metrics-monitoring-for-cloud-native-applications.git
git branch -M main
git push -uf origin main
```

## Integrate with your tools

* [Set up project integrations](https://gitlab.iue.haw-kiel.de/acc-mp/acc_sose26/studentprojects_sose26/uel-2/panchireddi/metrics-monitoring-for-cloud-native-applications/-/settings/integrations)

## Collaborate with your team

* [Invite team members and collaborators](https://docs.gitlab.com/user/project/members/)
* [Create a new merge request](https://docs.gitlab.com/user/project/merge_requests/creating_merge_requests/)
* [Automatically close issues from merge requests](https://docs.gitlab.com/user/project/issues/managing_issues/#closing-issues-automatically)
* [Enable merge request approvals](https://docs.gitlab.com/user/project/merge_requests/approvals/)
* [Set auto-merge](https://docs.gitlab.com/user/project/merge_requests/auto_merge/)

## Test and Deploy

Use the built-in continuous integration in GitLab.

* [Get started with GitLab CI/CD](https://docs.gitlab.com/ci/quick_start/)
* [Analyze your code for known vulnerabilities with Static Application Security Testing (SAST)](https://docs.gitlab.com/user/application_security/sast/)
* [Deploy to Kubernetes, Amazon EC2, or Amazon ECS using Auto Deploy](https://docs.gitlab.com/topics/autodevops/requirements/)
* [Use pull-based deployments for improved Kubernetes management](https://docs.gitlab.com/user/clusters/agent/)
* [Set up protected environments](https://docs.gitlab.com/ci/environments/protected_environments/)

***

# Editing this README

When you're ready to make this README your own, just edit this file and use the handy template below (or feel free to structure it however you want - this is just a starting point!). Thanks to [makeareadme.com](https://www.makeareadme.com/) for this template.

## Suggestions for a good README

Every project is different, so consider which of these sections apply to yours. The sections used in the template are suggestions for most open source projects. Also keep in mind that while a README can be too long and detailed, too long is better than too short. If you think your README is too long, consider utilizing another form of documentation rather than cutting out information.

## Name
Choose a self-explaining name for your project.

## Description
Let people know what your project can do specifically. Provide context and add a link to any reference visitors might be unfamiliar with. A list of Features or a Background subsection can also be added here. If there are alternatives to your project, this is a good place to list differentiating factors.

## Badges
On some READMEs, you may see small images that convey metadata, such as whether or not all the tests are passing for the project. You can use Shields to add some to your README. Many services also have instructions for adding a badge.

## Visuals
Depending on what you are making, it can be a good idea to include screenshots or even a video (you'll frequently see GIFs rather than actual videos). Tools like ttygif can help, but check out Asciinema for a more sophisticated method.

## Installation
Within a particular ecosystem, there may be a common way of installing things, such as using Yarn, NuGet, or Homebrew. However, consider the possibility that whoever is reading your README is a novice and would like more guidance. Listing specific steps helps remove ambiguity and gets people to using your project as quickly as possible. If it only runs in a specific context like a particular programming language version or operating system or has dependencies that have to be installed manually, also add a Requirements subsection.

## Usage
Use examples liberally, and show the expected output if you can. It's helpful to have inline the smallest example of usage that you can demonstrate, while providing links to more sophisticated examples if they are too long to reasonably include in the README.

## Support
Tell people where they can go to for help. It can be any combination of an issue tracker, a chat room, an email address, etc.

## Roadmap
If you have ideas for releases in the future, it is a good idea to list them in the README.

## Contributing
State if you are open to contributions and what your requirements are for accepting them.

For people who want to make changes to your project, it's helpful to have some documentation on how to get started. Perhaps there is a script that they should run or some environment variables that they need to set. Make these steps explicit. These instructions could also be useful to your future self.

You can also document commands to lint the code or run tests. These steps help to ensure high code quality and reduce the likelihood that the changes inadvertently break something. Having instructions for running tests is especially helpful if it requires external setup, such as starting a Selenium server for testing in a browser.

## Authors and acknowledgment
Show your appreciation to those who have contributed to the project.

## License
For open source projects, say how it is licensed.

## Project status
If you have run out of energy or time for your project, put a note at the top of the README saying that development has slowed down or stopped completely. Someone may choose to fork your project or volunteer to step in as a maintainer or owner, allowing your project to keep going. You can also make an explicit request for maintainers.
>>>>>>> d4c07abf66a1cef66ec8a7bc28bc818cc3a67bbd
