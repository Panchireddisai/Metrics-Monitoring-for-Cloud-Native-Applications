# Experiments Reference

**Project:** Metrics Monitoring for Cloud-Native Applications on Kubernetes  
**Student:** Sai Kiran Panchireddi — Matr. 953658 — HAW Kiel  
**Paper section:** IV. Experimental Evaluation

This file maps each paper experiment to its PromQL query, log file, expected result, and the paper section that reports it. Use this alongside `reproduce.sh` to verify or reproduce individual results.

---

## Environment

| Component | Version | Notes |
|-----------|---------|-------|
| Kubernetes | v1.29 | Docker Desktop v4.28, WSL2, single-node |
| Prometheus | v2.51.0 | Scrape interval: 15s, evaluation interval: 15s |
| Grafana | v10.4.0 | Dashboard ID 3662 (Prometheus 2.0 Overview), auto-provisioned |
| Alertmanager | v0.27.0 | 5 alerting rules, 30s group interval |
| OTel Demo App | v1.9.0 | 14 microservices, 8 languages |
| OTel Collector | (bundled with OTel Demo) | OTLP/gRPC :4317, Prometheus export :9464, self-metrics :8888 |
| Locust load gen | (bundled) | Sustained HTTP traffic during all Stack 2 experiments |

---

## Experiment 1 — Metric Cardinality

**Paper section:** IV-A  
**Research question:** How does enabling OTel instrumentation change the total number of active time series in Prometheus?

### Queries

```promql
-- Total active time series (run once per stack)
prometheus_tsdb_head_series

-- Cardinality breakdown per scrape job
count by(job) ({__name__!=""})

-- Infrastructure jobs only (Stack 1 scope)
count({job=~"kubernetes-apiservers|kubernetes-nodes|kubernetes-cadvisor|prometheus"})

-- OTel Collector application metrics only (net-new in Stack 2)
count({job="otel-collector-metrics"})
```

### Log files

| File | Description | Expected value |
|------|-------------|----------------|
| `logs/stack1_series_count.json` | Total TSDB series with Stack 1 only | ~41,016 |
| `logs/exp4_tsdb_series_count.json` | Total TSDB series with Stack 2 active | ~44,558 |
| `logs/exp4_series_by_job.json` | Per-job breakdown | see below |
| `logs/stack2_series_count.json` | Series in otel-collector-metrics job | ~7,605 |

### Expected per-job breakdown (Stack 2)

| Scrape job | Series count |
|------------|-------------|
| kubernetes-apiservers | 20,060 |
| kubernetes-cadvisor | 6,087 |
| otel-collector-metrics | 7,605 |
| kubernetes-nodes | 2,101 |
| prometheus | 792 |
| otel-collector-internal | 119 |

### Key result
Stack 2 added **+3,542 net-new series (+8.6%)** over Stack 1 (41,016 → 44,558).  
Note: The otel-collector-metrics job has 7,605 series total, but 4,063 of those overlap with infrastructure metrics already in the TSDB from Stack 1 (kubernetes-cadvisor, kubernetes-pods jobs). Only 3,542 are truly net-new application-level label combinations.

---

## Experiment 2 — Application Latency Visibility

**Paper section:** IV-B  
**Research question:** Can Prometheus (Stack 1) answer latency questions at per-service, per-route granularity? What are the observed latency percentiles under Stack 2?

### Queries

```promql
-- P50 latency (frontend-proxy, GET 200) — Stack 2 only
histogram_quantile(0.50, rate(http_server_duration_milliseconds_bucket[5m]))

-- P95 latency
histogram_quantile(0.95, rate(http_server_duration_milliseconds_bucket[5m]))

-- P99 latency
histogram_quantile(0.99, rate(http_server_duration_milliseconds_bucket[5m]))

-- Filter to a specific service and route
histogram_quantile(0.95,
  rate(http_server_duration_milliseconds_bucket{
    service_name="frontend-proxy",
    http_request_method="GET",
    http_response_status_code="200"
  }[5m])
)
```

### Log files

| File | Percentile | Expected (frontend-proxy GET 200) |
|------|-----------|----------------------------------|
| `logs/exp2_latency_p50.json` | P50 | ~149 ms |
| `logs/exp2_latency_p95.json` | P95 | ~2,305 ms |
| `logs/exp2_latency_p99.json` | P99 | ~4,675 ms |

Also saved with zero-padded names:
`logs/exp2_latency_p050.json`, `logs/exp2_latency_p095.json`, `logs/exp2_latency_p099.json`

### Key result
Stack 1 **cannot** answer latency questions — it has no application-level histograms. Stack 2 provides per-service, per-route, per-method, per-status-code latency at P50/P95/P99.

---

## Experiment 3 — Error Rate Measurement

**Paper section:** IV-C  
**Research question:** What is the HTTP 5xx error rate under Locust load?

### Queries

```promql
-- 5xx error rate as a fraction of total requests
(
  sum(rate(http_server_duration_milliseconds_count{http_status_code=~"5.."}[5m]))
  /
  sum(rate(http_server_duration_milliseconds_count[5m]))
)

-- Raw per-route request rate (all status codes)
rate(http_server_duration_milliseconds_count[5m])

-- Raw 5xx count rate only
rate(http_server_duration_milliseconds_count{http_status_code=~"5.."}[5m])
```

### Log files

| File | Description | Expected value |
|------|-------------|----------------|
| `logs/exp1_error_rate.json` | Per-route 5xx rate | 0 (all values zero) |
| `logs/exp1_request_rate.json` | Per-route request rate | GET 200 ≈ 0.35/s, POST 200 ≈ 0.09/s |

### Key result
Zero HTTP 5xx errors observed during all experiments. The `HighErrorRate` alert rule (>5% 5xx for 2 minutes) never fired. This validates system stability under sustained Locust load.

---

## Experiment 4 — Resource Overhead of the OTel Pipeline

**Paper section:** IV-D  
**Research question:** What CPU and memory does the OTel Collector add to the cluster?

### Queries

```promql
-- CPU usage per container in otel-demo namespace (fractional cores)
rate(container_cpu_usage_seconds_total{namespace="otel-demo", container!=""}[5m])

-- Memory working set per container (excludes kernel page cache)
container_memory_working_set_bytes{namespace="otel-demo", container!=""}
```

> **Requires:** `kubernetes-cadvisor` scrape job active  
> Apply `k8s/prometheus/prometheus-configmap.yaml` and `k8s/prometheus/prometheus-kubelet-rbac.yaml` first.

### Log files

| File | Description |
|------|-------------|
| `logs/exp3_cpu.json` | CPU usage per container (fractional cores) |
| `logs/exp3_memory.json` | Memory working set per container (bytes) |

### Expected values (key containers)

| Container | CPU (cores) | Memory |
|-----------|------------|--------|
| otelcol (OTel Collector) | ~0.07 | ~109 MB |
| loadgenerator (Locust) | ~0.72 | ~1,089 MB |
| kafka | ~0.17 | ~587 MB |
| frauddetectionservice | — | ~248 MB |

### Key result
The OTel Collector's resource footprint is small relative to the application: 0.07 cores and 109 MB RAM. The dominant consumer is the Locust load generator (0.72 cores, 1,089 MB), which drives all traffic. No `HighCpuUsage` alert fired during experiments.

---

## Experiment 5 — Grafana Dashboard Validation

**Paper section:** IV-E  
**Research question:** Does the auto-provisioned Grafana dashboard correctly visualise Prometheus data?

### Steps to reproduce

1. Open Grafana at `http://localhost:30300` (admin / admin123)
2. Navigate to Dashboards → "Prometheus 2.0 Overview" (Dashboard ID 3662)
3. Verify panels show live data matching the values in `exp4_series_by_job.json`

### Dashboard file

`k8s/grafana/dashboards/prometheus-overview.json`  
Auto-provisioned via `k8s/grafana/provisioning/grafana-dashboard-provisioner.yaml`

### Key result
All 6 dashboard panels loaded successfully with live Prometheus data. No manual import step required — the dashboard is provisioned automatically from the ConfigMap on Grafana startup.

---

## Alerting Rules Reference

Defined in `k8s/prometheus/prometheus-rules.yaml`. All 5 rules use metrics available in Stack 2.

| Rule | Metric | Threshold | Duration |
|------|--------|-----------|----------|
| HighErrorRate | http_server_duration_milliseconds_count | >5% 5xx | 2 min |
| HighLatencyP95 | http_server_duration_milliseconds_bucket | P95 > 500ms | 2 min |
| PodCrashLooping | container_restart_count | >3 restarts/15min | 5 min |
| HighCpuUsage | container_cpu_usage_seconds_total | >0.8 cores | 5 min |
| ScrapeTargetDown | up | == 0 | 1 min |

---

## Stack 1 vs Stack 2 — What Each Can Answer

| Question | Stack 1 | Stack 2 |
|----------|---------|---------|
| Pod CPU / memory usage? | ✓ (cAdvisor) | ✓ |
| Which node is overloaded? | ✓ | ✓ |
| Is a pod crash-looping? | ✓ | ✓ |
| Is any scrape target down? | ✓ | ✓ |
| What is P95 latency for `frontend-proxy`? | ✗ | ✓ |
| Which route is slowest? | ✗ | ✓ |
| What is the 5xx error rate per service? | ✗ | ✓ |
| How many recommendations were served? | ✗ | ✓ |
| How many Kafka records were consumed? | ✗ | ✓ |
