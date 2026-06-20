#!/usr/bin/env bash
# reproduce.sh — Full end-to-end reproduction of all experiments in this project.
#
# This script deploys both monitoring stacks and collects all experiment data,
# enabling a grader or reviewer to reproduce the results reported in the paper:
#   "Metrics Monitoring for Cloud-Native Applications on Kubernetes"
#   HAW Kiel — Applied Cloud Computing — Matr. 953658
#
# ─── Prerequisites ────────────────────────────────────────────────────────────
#   1. Docker Desktop with Kubernetes enabled (tested: v4.28, K8s v1.29)
#      Settings → Kubernetes → Enable Kubernetes → Apply & Restart
#   2. kubectl available in PATH  (verify: kubectl version --client)
#   3. helm available in PATH     (verify: helm version)
#      Install: https://helm.sh/docs/intro/install/
#   4. curl and python3 in PATH   (standard on macOS/Linux; Git Bash on Windows)
#
# ─── What this script does ────────────────────────────────────────────────────
#   Phase 0:  Verify prerequisites
#   Phase 1:  Deploy Stack 1 (Prometheus + Grafana + Alertmanager — infra scraping only)
#   Phase 2:  Collect Experiment 1 baseline cardinality (Stack 1 = 41,016 series)
#   Phase 3:  Deploy Stack 2 (OTel Demo app + OTel Collector → Prometheus)
#   Phase 4:  Wait for all 14 microservices and Locust load generator to be Ready
#   Phase 5:  Collect all 5 experiments (cardinality, latency, error rate, resource, series)
#   Phase 6:  Print summary with links and expected vs. actual values
#
# ─── Runtime ──────────────────────────────────────────────────────────────────
#   ~8–12 minutes total (mostly waiting for OTel Demo pods to start)
#
# ─── Output ───────────────────────────────────────────────────────────────────
#   logs/stack1_series_count.json  — Stack 1 cardinality baseline
#   logs/exp4_tsdb_series_count.json — Stack 2 total TSDB series
#   logs/exp4_series_by_job.json   — cardinality breakdown by scrape job
#   logs/exp2_latency_p050.json    — P50 latency (expected ~149ms)
#   logs/exp2_latency_p095.json    — P95 latency (expected ~2305ms)
#   logs/exp2_latency_p099.json    — P99 latency (expected ~4675ms)
#   logs/exp1_error_rate.json      — HTTP 5xx rate (expected 0)
#   logs/exp1_request_rate.json    — HTTP request rate per route
#   logs/exp3_cpu.json             — CPU usage per pod in otel-demo namespace
#   logs/exp3_memory.json          — Memory usage per pod in otel-demo namespace
#   logs/exp4_*.json               — Custom OTel application metrics
#
# ─── Stopping / Cleanup ───────────────────────────────────────────────────────
#   kubectl delete namespace monitoring otel-demo
#   helm uninstall otel-demo -n otel-demo   (if Helm release still exists)

set -euo pipefail

PROM_URL="http://localhost:9090"
GRAFANA_URL="http://localhost:30300"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOGS_DIR="${SCRIPT_DIR}/logs"
K8S_DIR="${SCRIPT_DIR}/k8s"

# Colour helpers (gracefully degrade if terminal doesn't support colours)
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
ok()   { echo -e "${GREEN}  ✓ $*${NC}"; }
warn() { echo -e "${YELLOW}  ⚠ $*${NC}"; }
err()  { echo -e "${RED}  ✗ $*${NC}"; exit 1; }
hdr()  { echo ""; echo "══════════════════════════════════════════════════"; echo " $*"; echo "══════════════════════════════════════════════════"; }

# ─── Phase 0: Prerequisites ───────────────────────────────────────────────────
hdr "Phase 0 — Checking prerequisites"

command -v kubectl >/dev/null 2>&1 || err "kubectl not found. Install from https://kubernetes.io/docs/tasks/tools/"
command -v helm    >/dev/null 2>&1 || err "helm not found. Install from https://helm.sh/docs/intro/install/"
command -v curl    >/dev/null 2>&1 || err "curl not found."
command -v python3 >/dev/null 2>&1 || err "python3 not found."

kubectl get nodes --no-headers 2>/dev/null | grep -q "Ready" \
  || err "Kubernetes cluster is not Ready. Enable Kubernetes in Docker Desktop and try again."
ok "kubectl: cluster is Ready"
ok "helm, curl, python3: present"

# ─── Phase 1: Deploy Stack 1 ──────────────────────────────────────────────────
hdr "Phase 1 — Deploying Stack 1 (Prometheus + Grafana + Alertmanager)"
echo "  Stack 1 = Prometheus direct scraping via pod annotations."
echo "  No application code changes required."
echo ""

kubectl apply -f "${K8S_DIR}/namespace/namespace.yaml"
ok "Namespaces: monitoring, otel-demo"

# RBAC must be created before the Prometheus pod starts, otherwise service discovery fails
kubectl apply -f "${K8S_DIR}/prometheus/prometheus-rbac.yaml"
kubectl apply -f "${K8S_DIR}/prometheus/prometheus-kubelet-rbac.yaml"
ok "RBAC: ServiceAccount + ClusterRoleBindings"

kubectl apply -f "${K8S_DIR}/prometheus/prometheus-configmap.yaml"
kubectl apply -f "${K8S_DIR}/prometheus/prometheus-rules.yaml"
ok "Config: prometheus-configmap.yaml + prometheus-rules.yaml"

kubectl apply -f "${K8S_DIR}/prometheus/prometheus-deployment.yaml"
kubectl apply -f "${K8S_DIR}/grafana/grafana-datasource.yaml"
kubectl apply -f "${K8S_DIR}/grafana/grafana-dashboard-configmap.yaml"
kubectl apply -f "${K8S_DIR}/grafana/provisioning/grafana-dashboard-provisioner.yaml"
kubectl apply -f "${K8S_DIR}/grafana/grafana-deployment.yaml"
kubectl apply -f "${K8S_DIR}/alertmanager/alertmanager-deployment.yaml"
ok "Deployments: Prometheus, Grafana, Alertmanager"

echo ""
echo "  Waiting for Stack 1 pods to be Ready..."
kubectl -n monitoring rollout status deployment/prometheus   --timeout=120s
kubectl -n monitoring rollout status deployment/grafana      --timeout=120s
kubectl -n monitoring rollout status deployment/alertmanager --timeout=120s
ok "Stack 1 is Ready"
echo ""
echo "  Access:"
echo "    Prometheus:   ${PROM_URL}  (NodePort 30090)"
echo "    Grafana:      ${GRAFANA_URL}  (NodePort 30300, admin/admin123)"
echo "    Alertmanager: http://localhost:30093  (NodePort 30093)"

# ─── Phase 2: Collect Stack 1 baseline cardinality ───────────────────────────
hdr "Phase 2 — Experiment 1 (paper): Stack 1 cardinality baseline"
echo "  Starting port-forward to Prometheus on localhost:9090..."

# Start port-forward in background; save PID to clean up later
kubectl -n monitoring port-forward svc/prometheus 9090:9090 >/dev/null 2>&1 &
PF_PID=$!
echo "  port-forward PID: ${PF_PID}"
sleep 5   # allow port-forward to establish

# Wait until Prometheus API responds
WAIT=0
until curl -sf "${PROM_URL}/-/ready" >/dev/null 2>&1; do
  sleep 2; WAIT=$((WAIT+2))
  [ $WAIT -gt 60 ] && err "Prometheus did not become ready within 60s."
done
ok "Prometheus API is responding"

# Stack 1 baseline: count series from infrastructure scrape jobs only
# (otel-demo and otel-collector-* jobs do not yet exist in Stack 1)
curl -s "${PROM_URL}/api/v1/query?query=prometheus_tsdb_head_series" \
  | python3 -m json.tool > "${LOGS_DIR}/stack1_series_count.json"
ok "Stack 1 baseline saved → logs/stack1_series_count.json"

STACK1_VAL=$(python3 -c "
import json, sys
d = json.load(open('${LOGS_DIR}/stack1_series_count.json'))
print(int(float(d['data']['result'][0]['value'][1])))
" 2>/dev/null || echo "N/A")
echo "  Stack 1 total TSDB series: ${STACK1_VAL}  (paper reports 41,016)"

kill ${PF_PID} 2>/dev/null || true

# ─── Phase 3: Deploy Stack 2 ──────────────────────────────────────────────────
hdr "Phase 3 — Deploying Stack 2 (OTel Demo + OTel Collector)"
echo "  Stack 2 adds the OTel Demo app (14 microservices, 8 languages)."
echo "  The OTel SDK in each service pushes metrics via OTLP/gRPC to the"
echo "  OTel Collector, which exposes them on :9464 for Prometheus to scrape."
echo ""

# ExternalName Service allows otel-demo pods to reach Prometheus as 'prometheus:9090'
kubectl apply -f "${K8S_DIR}/otel-demo/prometheus-externalname.yaml"
ok "ExternalName Service: prometheus.otel-demo → prometheus.monitoring"

# Add OpenTelemetry Helm chart repository (idempotent)
helm repo add open-telemetry https://open-telemetry.github.io/opentelemetry-helm-charts \
  >/dev/null 2>&1 || true
helm repo update >/dev/null 2>&1
ok "Helm repo: open-telemetry added/updated"

# Install OTel Demo — this pulls ~14 container images; allow extra time on first run
echo "  Installing OTel Demo via Helm (this may take 3-5 minutes on first run)..."
helm upgrade --install otel-demo open-telemetry/opentelemetry-demo \
  --namespace otel-demo \
  --version 0.26.3 \
  --values "${K8S_DIR}/otel-demo/otel-demo-values.yaml" \
  --wait --timeout 10m
ok "OTel Demo Helm release installed"

# Apply OTel Collector scrape Services so Prometheus can reach ports 9464 and 8888
kubectl apply -f "${K8S_DIR}/otel-demo/otel-collector-scrape.yaml"
ok "OTel Collector scrape Services: ports 9464 (app metrics) + 8888 (self-metrics)"

# ─── Phase 4: Wait for workloads and load ────────────────────────────────────
hdr "Phase 4 — Waiting for all 14 microservices and Locust load generator"
echo "  (Locust generates sustained HTTP load — required for latency experiments)"
echo ""

kubectl -n otel-demo wait --for=condition=ready pod -l app.kubernetes.io/instance=otel-demo \
  --timeout=300s
ok "All otel-demo pods are Ready"

echo "  Waiting 60s for Locust to generate enough traffic for stable percentiles..."
sleep 60
ok "Traffic warm-up complete"

# ─── Phase 5: Collect all experiments ────────────────────────────────────────
hdr "Phase 5 — Collecting all experiments"

kubectl -n monitoring port-forward svc/prometheus 9090:9090 >/dev/null 2>&1 &
PF_PID=$!
sleep 5

WAIT=0
until curl -sf "${PROM_URL}/-/ready" >/dev/null 2>&1; do
  sleep 2; WAIT=$((WAIT+2))
  [ $WAIT -gt 60 ] && err "Prometheus did not become ready."
done

# Run the full collection script (all 5 experiments)
bash "${LOGS_DIR}/collect_metrics.sh"

kill ${PF_PID} 2>/dev/null || true

# ─── Phase 6: Summary ─────────────────────────────────────────────────────────
hdr "Phase 6 — Summary"
echo ""
echo "  Deployment complete. Access the running environment:"
echo "    Prometheus:   http://localhost:30090"
echo "    Grafana:      http://localhost:30300   (admin / admin123)"
echo "    Alertmanager: http://localhost:30093"
echo ""
echo "  To reproduce a specific experiment query in Prometheus UI:"
echo "    Experiment 1: prometheus_tsdb_head_series"
echo "    Experiment 2: histogram_quantile(0.95, rate(http_server_duration_milliseconds_bucket[5m]))"
echo "    Experiment 3: rate(http_server_duration_milliseconds_count{http_status_code=~\"5..\"}[5m])"
echo "    Experiment 4: rate(container_cpu_usage_seconds_total{namespace=\"otel-demo\"}[5m])"
echo "    Experiment 5: Open Grafana → Dashboard ID 3662 (Prometheus 2.0 Overview)"
echo ""
echo "  Raw JSON evidence files:"
ls -lh "${LOGS_DIR}"/exp*.json "${LOGS_DIR}"/stack*.json 2>/dev/null
echo ""
echo "  See EXPERIMENTS.md for the full experiment-to-file mapping."
echo ""
ok "Reproduction complete."
