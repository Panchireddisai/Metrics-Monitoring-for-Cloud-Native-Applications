#!/usr/bin/env bash
# collect_metrics.sh — Run all experiments and save results to logs/
# Usage: bash logs/collect_metrics.sh
#
# Prerequisites:
#   kubectl -n monitoring port-forward svc/prometheus 9090:9090 &
#
# FIXES vs original version:
#   Exp3: Original query returned only 2 results (API server + Prometheus) because
#         kubernetes-nodes was DOWN (TLS error) so cAdvisor metrics were never scraped.
#         Fixed by: apply updated prometheus-configmap.yaml first (insecure_skip_verify: true
#         + kubernetes-cadvisor job), then re-run this script.
#   Exp4: NEW experiment — saves custom OTel application metrics that were described
#         in paper Section IV-D but had NO corresponding JSON evidence file.

set -euo pipefail

PROM="http://localhost:9090/api/v1/query"
LOGS_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "================================================"
echo " Metrics Monitoring — collect_metrics.sh"
echo " Prometheus: ${PROM}"
echo " Output:     ${LOGS_DIR}"
echo "================================================"
echo ""

# ── Experiment 1 ── Request and Error Rate ────────────────────────────────────
echo "[1/4] Experiment 1 — Request rate per service (5-min window)"
curl -s "${PROM}?query=rate(http_server_duration_milliseconds_count%5B5m%5D)" \
  | python3 -m json.tool > "${LOGS_DIR}/exp1_request_rate.json"
echo "  → saved exp1_request_rate.json"

echo "[1b] Experiment 1b — Error rate (5xx responses)"
curl -s "${PROM}?query=rate(http_server_duration_milliseconds_count%7Bhttp_status_code%3D~%225..%22%7D%5B5m%5D)" \
  | python3 -m json.tool > "${LOGS_DIR}/exp1_error_rate.json"
echo "  → saved exp1_error_rate.json"

# ── Experiment 2 ── Latency Percentiles ──────────────────────────────────────
echo ""
echo "[2/4] Experiment 2 — Latency percentiles (P50 / P95 / P99)"
for QUANTILE in 0.50 0.95 0.99; do
  LABEL=$(echo "$QUANTILE" | tr -d '.')
  QUERY="histogram_quantile(${QUANTILE}%2C+rate(http_server_duration_milliseconds_bucket%5B5m%5D))"
  curl -s "${PROM}?query=${QUERY}" \
    | python3 -m json.tool > "${LOGS_DIR}/exp2_latency_p${LABEL}.json"
  echo "  → saved exp2_latency_p${LABEL}.json"
done

# ── Experiment 3 ── CPU and Memory per Pod ───────────────────────────────────
echo ""
echo "[3/4] Experiment 3 — CPU and memory per pod (otel-demo namespace)"
echo "      Requires kubernetes-cadvisor scrape job UP."
echo "      Apply fixed prometheus-configmap.yaml first if you see empty results."

# CPU per container in otel-demo (container!="" excludes pause containers)
curl -s "${PROM}?query=rate(container_cpu_usage_seconds_total%7Bnamespace%3D%22otel-demo%22%2Ccontainer!%3D%22%22%7D%5B5m%5D)" \
  | python3 -m json.tool > "${LOGS_DIR}/exp3_cpu.json"
echo "  → saved exp3_cpu.json"

# Memory working set per container in otel-demo (excludes kernel cache)
curl -s "${PROM}?query=container_memory_working_set_bytes%7Bnamespace%3D%22otel-demo%22%2Ccontainer!%3D%22%22%7D" \
  | python3 -m json.tool > "${LOGS_DIR}/exp3_memory.json"
echo "  → saved exp3_memory.json"

# ── Experiment 4 ── Custom OTel Application Metrics (NEW) ────────────────────
echo ""
echo "[4/4] Experiment 4 — Custom OTel application metrics (NEW)"
echo "      These are app-defined business metrics only visible via OTel SDK."
echo "      Evidence for paper Section IV-D (RQ3)."

# Recommendation service call counter (Python service)
curl -s "${PROM}?query=app_recommendations_counter_total" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_recommendations_counter.json"
echo "  → saved exp4_recommendations_counter.json"

# Feature flag evaluation requests (flagd daemon)
curl -s "${PROM}?query=feature_flag_evaluation_requests_total" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_feature_flag_evaluations.json"
echo "  → saved exp4_feature_flag_evaluations.json"

# Kafka consumer records (Go accounting service)
curl -s "${PROM}?query=kafka_consumer_records_consumed_total" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_kafka_consumer.json"
echo "  → saved exp4_kafka_consumer.json"

# Total active time-series (the cardinality KPI — 32,926 in paper)
curl -s "${PROM}?query=prometheus_tsdb_head_series" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_tsdb_series_count.json"
echo "  → saved exp4_tsdb_series_count.json"

# Series count breakdown per scrape job
curl -s "${PROM}?query=count+by+%28job%29+%28%7B__name__%21%3D%22%22%7D%29" \
  | python3 -m json.tool > "${LOGS_DIR}/exp4_series_by_job.json"
echo "  → saved exp4_series_by_job.json"

echo ""
echo "================================================"
echo " All experiments complete."
echo ""
echo " Files in ${LOGS_DIR}:"
ls -lh "${LOGS_DIR}"/exp*.json 2>/dev/null
echo "================================================"
