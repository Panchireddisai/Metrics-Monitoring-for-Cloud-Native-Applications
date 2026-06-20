# collect_metrics.ps1 — PowerShell version of collect_metrics.sh
# Run this after: kubectl -n monitoring port-forward svc/prometheus 9090:9090
# Usage: cd "C:\Users\saiki\OneDrive\Desktop\Acc_Cloud _project"; .\logs\collect_metrics.ps1

$PROM = "http://localhost:9090/api/v1/query"
$LOGS = "C:\Users\saiki\OneDrive\Desktop\Acc_Cloud _project\logs"

function Query($q, $file) {
    $encoded = [uri]::EscapeDataString($q)
    $url = "$PROM`?query=$encoded"
    try {
        $result = Invoke-WebRequest -Uri $url -UseBasicParsing | Select-Object -Expand Content
        $result | Out-File "$LOGS\$file" -Encoding utf8
        Write-Host "  -> saved $file"
    } catch {
        Write-Host "  ERROR on $file`: $_"
    }
}

Write-Host "================================================"
Write-Host " Metrics Monitoring - collect_metrics.ps1"
Write-Host " Prometheus: $PROM"
Write-Host " Output:     $LOGS"
Write-Host "================================================"

# Experiment 1 - Request and Error Rate
Write-Host "`n[1/4] Experiment 1 - Request rate per service"
Query "rate(http_server_duration_milliseconds_count[5m])" "exp1_request_rate.json"

Write-Host "[1b] Experiment 1b - Error rate (5xx)"
Query "rate(http_server_duration_milliseconds_count{http_status_code=~`"5..`"}[5m])" "exp1_error_rate.json"

# Experiment 2 - Latency Percentiles
Write-Host "`n[2/4] Experiment 2 - Latency P50 / P95 / P99"
Query "histogram_quantile(0.50, rate(http_server_duration_milliseconds_bucket[5m]))" "exp2_latency_p050.json"
Query "histogram_quantile(0.95, rate(http_server_duration_milliseconds_bucket[5m]))" "exp2_latency_p095.json"
Query "histogram_quantile(0.99, rate(http_server_duration_milliseconds_bucket[5m]))" "exp2_latency_p099.json"

# Experiment 3 - CPU and Memory per Pod
Write-Host "`n[3/4] Experiment 3 - CPU and memory per pod (otel-demo namespace)"
Query "rate(container_cpu_usage_seconds_total{namespace=`"otel-demo`",container!=`"`"}[5m])" "exp3_cpu.json"
Query "container_memory_working_set_bytes{namespace=`"otel-demo`",container!=`"`"}" "exp3_memory.json"

# Experiment 4 - Custom OTel Metrics
Write-Host "`n[4/4] Experiment 4 - Custom OTel application metrics"
Query "app_recommendations_counter_total" "exp4_recommendations_counter.json"
Query "feature_flag_evaluation_requests_total" "exp4_feature_flag_evaluations.json"
Query "kafka_consumer_records_consumed_total" "exp4_kafka_consumer.json"
Query "prometheus_tsdb_head_series" "exp4_tsdb_series_count.json"
Query "count by(job) ({__name__!=`"`"})" "exp4_series_by_job.json"

# Stack comparison counts
Write-Host "`n[Bonus] Stack 1 vs Stack 2 series counts"
Query "count({job=~`"kubernetes-apiservers|kubernetes-nodes|kubernetes-cadvisor|prometheus`"})" "stack1_series_count.json"
Query "count({job=`"otel-collector-metrics`"})" "stack2_series_count.json"

Write-Host "`n================================================"
Write-Host " All experiments complete."
Write-Host "================================================"
