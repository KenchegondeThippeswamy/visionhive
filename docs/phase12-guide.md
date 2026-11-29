# Phase 12: Prometheus, Grafana, Alertmanager and Loki

## Goal and local layout

Phase 12 adds Kubernetes-native metrics, alerting, dashboards and pod logs. Minikube uses the `kube-prometheus-stack` Helm chart, which installs Prometheus Operator, Prometheus, Alertmanager, Grafana, node-exporter and kube-state-metrics. VisionHive application metrics are discovered through ServiceMonitors. Loki stores logs and Grafana Alloy collects pod logs.

The Minikube values are intentionally lightweight: one replica, 12-hour Prometheus retention, no persistent volume, and bounded memory. This is for local learning only; it is not durable storage.

## Install or update on Minikube

Start Minikube and make sure the active kubectl context is `minikube`. Install the chart and apply the Phase 12 resources:

```sh
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install vh-observability prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace \
  --values monitoring/helm/values-minikube.yaml
kubectl apply -k monitoring
```

If Argo CD owns the VisionHive release, configure its values to enable ServiceMonitors and add the `release: vh-observability` ServiceMonitor label, then sync the application. Do not make a second Helm release for the VisionHive application chart.

The ServiceMonitor endpoint uses `/metrics/` with a trailing slash because the application mounts `/metrics` and redirects to `/metrics/`. The worker target is absent while KEDA scales the worker to zero; that is expected. Generate queue work to bring the worker up before checking its scrape target.

## Grafana, dashboard and Loki

`monitoring/kustomization.yaml` creates a labelled dashboard ConfigMap from `monitoring/dashboards/visionhive-application-monitoring.json`, applies the PrometheusRule, and deploys the local webhook receiver. The Grafana sidecar discovers the ConfigMap. Prometheus is the default datasource; the Minikube values add Loki at `loki-gateway.monitoring.svc.cluster.local`.

Use port-forwards for local access:

```sh
kubectl -n monitoring port-forward svc/vh-observability-grafana 3000:80
kubectl -n monitoring port-forward svc/vh-observability-kube-prom-prometheus 9090:9090
kubectl -n monitoring port-forward svc/vh-observability-kube-prom-alertmanager 9093:9093
```

Open Grafana at `http://127.0.0.1:3000`. Check **Connections → Data sources** for Prometheus and Loki. In Explore, query Prometheus with `up` and Loki with `{namespace="visionhive"}`. The VisionHive dashboard includes request rate, error rate, p95 latency, worker job counters and in-progress jobs, pod restarts, node CPU, API availability and a 99% error-budget view. With no scrape samples yet, panels can initially show no data.

## Alertmanager delivery check

The Minikube values route all alerts to the in-cluster `alert-receiver` service. To send a temporary synthetic alert through Alertmanager after starting its port-forward, post an alert and inspect the receiver log:

```sh
curl -X POST http://127.0.0.1:9093/api/v2/alerts \
  -H 'Content-Type: application/json' \
  -d "[{\"labels\":{\"alertname\":\"Phase12WebhookTest\",\"severity\":\"warning\"},\"annotations\":{\"summary\":\"Webhook delivery test\"},\"startsAt\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"}]"
kubectl -n monitoring logs deploy/alert-receiver --since=2m
```

The receiver should print the alert JSON and return HTTP 200. This receiver is only a local test sink; it is not Slack. For a Slack integration, keep the incoming webhook URL in a Kubernetes Secret (or ExternalSecret on EKS), never in values committed to Git, and configure Alertmanager to read that secret.

## Alert rules

`monitoring/rules/visionhive-alerts.yaml` contains rules for API and upload availability, gateway p95 latency, gateway 5xx ratio, worker job errors, and repeated pod restarts. The supplied rules use application metric names from the services. DLQ and SQS backlog alerts are deferred until CloudWatch SQS metrics are connected; do not infer an empty queue from a worker deployment scaled to zero.

To inspect rule and target state:

```sh
kubectl -n monitoring get prometheus,alertmanager,prometheusrule,servicemonitor
kubectl -n visionhive get servicemonitor
kubectl -n monitoring get pods
```

Use Prometheus **Status → Targets** to investigate a DOWN target. Check that the ServiceMonitor selector matches the `vh-observability` release label, its namespace selector includes `visionhive`, its service selector matches the Kubernetes Service labels, and the named port and `/metrics/` path are correct.

## Alloy and Loki troubleshooting

Check the Alloy DaemonSet and its logs, then confirm the Loki gateway Service exists:

```sh
kubectl -n monitoring get daemonset,pods,svc | grep -E 'alloy|loki'
kubectl -n monitoring logs daemonset/vh-alloy --all-containers --since=10m
```

The Alloy chart may name the DaemonSet differently; use `kubectl -n monitoring get daemonset` if the example name does not match. Alloy should discover pod targets and push to `http://loki-gateway.monitoring.svc.cluster.local/loki/api/v1/push`. If logs are visible in Loki already, preserve that working configuration while resolving any config-reloader sidecar issue.

## EKS notes

Use a separate EKS values file with a small persistent volume and short retention. Keep any Slack webhook in External Secrets. The current Phase 12 verification is local; EKS availability and retention have not been claimed here. Cost depends on node size, storage and retention.

## Break-fix labs

Record each exercise and its recovery in `docs/incidents/`:

1. Restart an application pod repeatedly; confirm the restart alert reaches Alertmanager and the receiver.
2. Submit a corrupt file; confirm the worker error alert and the existing DLQ behavior.
3. Generate request load; observe p95 latency and 5xx panels and alert state.
4. Change a ServiceMonitor label; observe the affected target become DOWN, then restore it.

Do these exercises only against the local Minikube deployment and restore the original workload configuration afterward.

## Phase completion record

The working notes for this branch report that the stack, ServiceMonitors, five initial rules, Loki ingestion/querying, and local receiver are installed or validated. They also report instability in the operator, Prometheus and Grafana, an Upload Service scrape issue, Alloy reload issues, and pending Alertmanager delivery and Grafana datasource checks. This repository update supplies the receiver route, Grafana datasource/dashboard provisioning, a worker-error rule, and the node/pod/availability panels. Re-run the checks above on Minikube and update this record with the observed results before calling the live deployment complete.
