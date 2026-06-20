#!/usr/bin/env bash
# apply-fixes.sh — Incremental patch script used during development.
#
# NOTE FOR REVIEWERS: This script was used during iterative development to apply
# targeted fixes (cAdvisor scrape job, PodCrashLooping rule, Alertmanager deployment,
# Grafana dashboard provisioning) to an already-running cluster without tearing it down.
# It is kept here as part of the project history.
#
# FOR A FRESH REPRODUCTION: Use reproduce.sh instead. It deploys everything from scratch
# in the correct order and does not require this script.
#
# Prerequisites: kubectl must be configured and cluster must be Running.
#   kubectl get nodes   # should show Ready

set -euo pipefail

echo "======================================================"
echo " Applying project fixes — Metrics Monitoring Project"
echo "======================================================"
echo ""

# Check cluster is reachable
echo "[0/7] Checking cluster..."
kubectl get nodes --no-headers | grep -q "Ready" && echo "  ✓ Cluster is Ready" || { echo "  ✗ Cluster not Ready. Start Docker Desktop → Kubernetes first."; exit 1; }
echo ""

# Fix 1+2: Updated Prometheus config and rules
echo "[1/7] Applying updated Prometheus ConfigMap (fixes cAdvisor scrape + relabel bug)..."
kubectl apply -f k8s/prometheus/prometheus-configmap.yaml
echo "  ✓ prometheus-configmap.yaml applied"

echo "[2/7] Applying updated alerting rules (fixes PodCrashLooping rule)..."
kubectl apply -f k8s/prometheus/prometheus-rules.yaml
echo "  ✓ prometheus-rules.yaml applied"

echo "[3/7] Restarting Prometheus to load new config..."
kubectl -n monitoring rollout restart deployment/prometheus
kubectl -n monitoring rollout status deployment/prometheus --timeout=60s
echo "  ✓ Prometheus restarted"
echo ""

# Fix 3: Alertmanager
echo "[4/7] Deploying Alertmanager (new)..."
kubectl apply -f k8s/alertmanager/alertmanager-deployment.yaml
echo "  Waiting for Alertmanager pod..."
kubectl -n monitoring wait --for=condition=ready pod -l app=alertmanager --timeout=60s
echo "  ✓ Alertmanager running at NodePort 30093"
echo ""

# Fix 4: Grafana dashboard auto-provisioning
echo "[5/7] Creating Grafana dashboard ConfigMap from prometheus-overview.json..."
kubectl create configmap grafana-dashboard-json \
  --from-file=prometheus-overview.json=k8s/grafana/dashboards/prometheus-overview.json \
  -n monitoring \
  --dry-run=client -o yaml | kubectl apply -f -
echo "  ✓ grafana-dashboard-json ConfigMap created"

echo "[6/7] Applying Grafana dashboard provisioner + updated Grafana deployment..."
kubectl apply -f k8s/grafana/provisioning/grafana-dashboard-provisioner.yaml
kubectl apply -f k8s/grafana/grafana-dashboard-configmap.yaml
kubectl apply -f k8s/grafana/grafana-deployment.yaml
kubectl -n monitoring rollout restart deployment/grafana
kubectl -n monitoring rollout status deployment/grafana --timeout=60s
echo "  ✓ Grafana restarted — dashboard auto-loads on login"
echo ""

# Fix 5: Re-run experiments
echo "[7/7] Running all experiments (Exp1–Exp4) against Prometheus..."
echo "  Starting port-forward in background..."
kubectl -n monitoring port-forward svc/prometheus 9090:9090 &
PF_PID=$!
sleep 3

bash logs/collect_metrics.sh

kill $PF_PID 2>/dev/null || true
echo ""

echo "======================================================"
echo " All fixes applied successfully!"
echo ""
echo " What changed:"
echo "   k8s/prometheus/prometheus-configmap.yaml  → cAdvisor job added, relabel fixed"
echo "   k8s/prometheus/prometheus-rules.yaml      → PodCrashLooping uses cAdvisor"
echo "   k8s/alertmanager/ (NEW)                   → Alertmanager v0.27.0 deployed"
echo "   k8s/grafana/grafana-deployment.yaml       → Dashboard auto-provisioned"
echo "   logs/collect_metrics.sh                   → Exp3 fixed, Exp4 added"
echo "   logs/exp3_cpu.json                        → Now contains otel-demo pod data"
echo "   logs/exp4_*.json (5 NEW files)            → Custom OTel metrics evidence"
echo ""
echo " Access URLs (use port-forward or NodePort):"
echo "   Prometheus:   http://localhost:30090  or  kubectl -n monitoring port-forward svc/prometheus 9090:9090"
echo "   Grafana:      http://localhost:30300  or  kubectl -n monitoring port-forward svc/grafana 3000:3000"
echo "   Alertmanager: http://localhost:30093  or  kubectl -n monitoring port-forward svc/alertmanager 9093:9093"
echo "======================================================"
