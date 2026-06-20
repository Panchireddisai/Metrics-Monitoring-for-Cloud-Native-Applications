#!/usr/bin/env bash
# collect_metrics.sh — Queries Prometheus and saves raw JSON evidence for all experiments.
#
# Usage:
#   # Step 1: start port-forward in a separate terminal (or background it)
#   kubectl -n monitoring port-forward svc/prometheus 9090:9090 &
#   # Step 2: run this script from the project root
#   bash logs/collect_metrics.sh
#
# Experiment mapping (matches paper Section IV):
#   Experiment 1 — Metric Cardinality      → exp4_tsdb_series_count.json, exp4_series_by_job.json,
#                                             stack1_series_count.json, stack2_series_count.json
#   Experiment 2 — Application Latency     → exp2_latency_p050.json, exp2_latency_p095.json, exp2_latency_p099.json
#   Experiment 3 — Error Rate              → exp1_error_rate.json, exp1_request_rate.json
#   Experiment 4 — Resource Overhead       → exp3_cpu.json, exp3_memory.json
#   Experiment 5 — Dashboard Validation    → manual (Grafana UI, no JSON file)
#
# Note on file naming: exp1_*/exp2_*/exp3_*/exp4_* names reflect the order in which
# experiments were originally run on the cluster, not the final paper numbering.
# See EXPERIMENTS.md for the canonical mapping.
#
# Prerequisites:
#   - kubectl configured and port-forward active on localhost:9090
#   - Stack 2 deployed (OTel Demo running) for latency and cardinality queries
#   - prometheus-configmap.yaml applied (cAdvisor job required for resource queries)

set -euo pipefail

PROM="http://localhost:9090/api/v1/query"
LOGS_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "================================================"
echo " Metrics Monitoring — collect_metrics.sh"
echo " Prometheus: ${PROM}"
echo " Output:     ${LOGS_DIR}"
echo "================================================"
echo ""

# ── Experiment 3 (paper) — Error Rate & Request Rate ─────────────────────────
# Metric: http_server_duration_milliseconds_count (OTel spanmetrics connector)
# These metrics are only available in Stack 2 (OTel SDK instrumented).
echo "[1/5] Experiment 3 (paper) — Request rate per service (5-min window)"
curl -s "${PROM}?query=rate(http_server_duration_milliseconds_count%5B5m%5D)" \
  | python3 -m json.tool > "${LOGS_DIR}/exp1_request_rate.json"
echo "  -> saved exp1_request_rate.json"

echo "       Experiment 3 (paper) — Error rate (5xx responses)"
# URL-encoded: rate(http_server_duration_milliseconds_count{http_status_code=~"5.."}[5m])
curl -s "${PROM}?query=rate(http_server_duration_milliseconds_count%7Bhttp_status_code%3D~%225..%22%7D%5B5m%5D)" \
  | python3 -m json.tool > "${LOGS_DIR}/exp1_error_rate.json"
echo "  -> saved exp1_error_rate.json"
echo "     Expected: all values = 0 (zero 5xx errors observed during experiments)"

# ── Experiment 2 (paper) — Application Latency Percentiles ───────────────────
# Metric: http_server_duration_milliseconds_bucket (OTel spanmetrics histogram)
# Expected: P50~149ms, P95~2305ms, P99~4675ms for GET 200 frontend-proxy under Locust load
echo ""
echo "[2/5] Experiment 2 (paper) — Latency percentiles (P50 / P95 / P99)"
for QUANTILE in 0.50 0.95 0.99; do
  # Strip the decimal point for the filename label (0.50 -> 050, 0.95 -> 095, 0.99 -> 099)
  LABEL=$(echo "$QUANTILE" | tr -d '.' | sed 's/^5$/050/;s/^95$/095/;s/^99$/099/')
  # URL-encoded: histogram_quantile(Q, rate(http_server_duration_milliseconds_bucket[5m]))
  QUERY="histogram_quantile(${QUANTILE}%2C+rate(http_server_duration_milliseconds_bucket%5B5m%5D))"
  curl -s "${PROM}?query=${QUERY}" \
    | python3 -m json.tool > "${LOGS_DIR}/exp2_latency_p${LABEL}.json"
  echo "  -> saved exp2_latency_p${LABEL}.json"
done

# ── Experiment 4 (paper) — Resource Overhead of OTel Pipeline ────────────────
# Metrics: container_cpu_usage_seconds_total, container_memory_working_set_bytes
# Source: kubernetes-cadvisor scrape job (requires prometheus-kubelet-rbac.yaml applied)
# Expected: OTel Collector ~0.07 cores / 109 MB; Load Generator ~0.72 cores / 1089 MB
echo ""
echo "[3/5] Experiment 4 (paper) — CPU and memory per pod (otel-demo namespace)"
echo "      Requires: kubernetes-cadvisor job UP. If results are empty, ensure"
echo "      prometheus-configmap.yaml and prometheus-kubelet-rbac.yaml are applied."

# CPU: 5-minute rate of CPU seconds used (= fractional cores); container!="" excludes pause containers
curl -s "${PROM}?query=rate(container_cpu_usage_seconds_total%7Bnamespace%3D%22otel-demo%22%2Ccontainer!%3D%22%22%7D%5B5m%5D)" \
  | python3 -m json.tool > "${LOGS_DIR}/exp3_cpu.json"
echo "  -> saved exp3_cpu.json"

# Memory: working set bytes (RSS + anonymous pages, excludes kernel page cache)
curl -s "${PROM}?query=container_memory_working_set_bytes%7Bnamespace%3D%22otel-demo%22%2Ccontainer!%3D%22%22%7D" \
  | python3 -m json.tool > "${LOGS_DIR}/exp3_memory.json"
echo "  -> saved exp3_memory.json"

# ── Experiment 1 (paper) — Metric Cardinality ────────────────────────────────
# Metrics: prometheus_tsdb_head_series, count by(job) aggregation
# Expected: Stack 1 = 41,016 series; Stack 2 = 44,558 series; net increase = +3,542 (+8.6%)
# Note: Run this TWICE — once with Stack 1 only, once with Stack 2 — to get both counts.
echo ""
echo "[4/5] Experiment 1 (paper) — Metric cardinality"
echo "      These metrics capture the current TSDB state."
echo "      RUN ONCE FOR STACK 1 AND ONCE FOR STACK 2 to get both cardinality values."

# Total active time series in Prometheus TSDB head block
curl -s "${PROM}?query=prometheus_tsdb_head_series" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_tsdb_series_count.json"
echo "  -> saved exp4_tsdb_series_count.json"

# Cardinality breakdown per scrape job (shows otel-collector-metrics vs kubernetes-* jobs)
# URL-encoded: count by(job) ({__name__!=""})
curl -s "${PROM}?query=count+by+%28job%29+%28%7B__name__%21%3D%22%22%7D%29" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_series_by_job.json"
echo "  -> saved exp4_series_by_job.json"

# Stack 1 baseline: series from infrastructure jobs only
# URL-encoded: count({job=~"kubernetes-apiservers|kubernetes-nodes|kubernetes-cadvisor|prometheus"})
curl -s "${PROM}?query=count(%7Bjob%3D~%22kubernetes-apiservers%7Ckubernetes-nodes%7Ckubernetes-cadvisor%7Cprometheus%22%7D)" \
  | python3 -m json.tool > "${LOGS_DIR}/stack1_series_count.json"
echo "  -> saved stack1_series_count.json"

# Stack 2 addition: series from OTel Collector metrics endpoint only
# URL-encoded: count({job="otel-collector-metrics"})
curl -s "${PROM}?query=count(%7Bjob%3D%22otel-collector-metrics%22%7D)" \
  | python3 -m json.tool > "${LOGS_DIR}/stack2_series_count.json"
echo "  -> saved stack2_series_count.json"

# ── OTel Custom Application Metrics (supports Experiment 1 — cardinality evidence) ──
# These business-level metrics are only available via OTel SDK (not visible in Stack 1).
# They illustrate the *type* of data the +3,542 net-new series contain.
echo ""
echo "[5/5] Custom OTel application metrics (cardinality evidence)"

# Recommendation service call counter (emitted by Python recommendation service)
curl -s "${PROM}?query=app_recommendations_counter_total" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_recommendations_counter.json"
echo "  -> saved exp4_recommendations_counter.json"

# Feature flag evaluation counter (emitted by flagd feature flag daemon)
curl -s "${PROM}?query=feature_flag_evaluation_requests_total" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_feature_flag_evaluations.json"
echo "  -> saved exp4_feature_flag_evaluations.json"

# Kafka consumer records counter (emitted by Go accounting service)
curl -s "${PROM}?query=kafka_consumer_records_consumed_total" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_kafka_consumer.json"
echo "  -> saved exp4_kafka_consumer.json"

echo ""
echo "================================================"
echo " All experiments complete."
echo ""
echo " Files written to ${LOGS_DIR}:"
ls -lh "${LOGS_DIR}"/exp*.json "${LOGS_DIR}"/stack*.json 2>/dev/null
echo ""
echo " Next: open EXPERIMENTS.md for the mapping between"
echo " these files and the paper's Experiment 1-5 sections."
echo "================================================"
