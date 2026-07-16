# Monitoring

The full observability stack, end to end. Component-level configuration
lives in [`../monitoring/`](../monitoring/) (see that folder's
[`README.md`](../monitoring/README.md) for the data-flow diagram and
file-by-file breakdown) — this document is the narrative of how the
pieces compose and why each exists.

## The four pillars

**Metrics** — Prometheus (`kube-prometheus-stack`), scraping every
application namespace via the `ServiceMonitor`
`helm/sample-service/templates/servicemonitor.yaml` renders, plus
node/cluster metrics via `node-exporter`/`kube-state-metrics` (bundled in
the same chart). Application metrics come from
`prometheus-fastapi-instrumentator` (see
`application/sample-service/app/main.py`) — request rate, error rate,
latency histograms, all labeled by `environment` and (during a canary
rollout) `track`.

**Logs** — Loki + Promtail. Promtail runs as a DaemonSet, tailing every
node's container logs and shipping them to Loki with full Kubernetes
metadata attached (namespace, pod, and — since Promtail picks up pod
labels — every label the Helm chart sets, including `environment` and
`app.kubernetes.io/instance`).

**Traces** — OpenTelemetry Collector → Tempo. Every application pod's
`APP_OTEL_EXPORTER_OTLP_ENDPOINT` points at the in-cluster Collector (see
`application/sample-service/app/otel.py`); the Collector fans out to Tempo
for storage and to Prometheus (via `prometheusremotewrite`) for
span-derived metrics. Grafana's Tempo datasource is configured with
`tracesToLogsV2`/`tracesToMetrics` so a trace can be correlated back to
the logs and metrics from the same request.

**Alerting** — Alertmanager, receiving from Prometheus, routing to
Slack/Teams/Email/PagerDuty by severity and environment
(`monitoring/alerts/alertmanager-config.yaml`).

## What's actually being watched

| Layer | Config | Examples |
|---|---|---|
| Application | `monitoring/alerts/application-alerts.yaml` | Error rate, p99 latency, pod crash-looping, HPA maxed out, PDB at risk |
| Infrastructure | `monitoring/alerts/infrastructure-alerts.yaml` | Unschedulable pods, ExternalSecret sync failures, certificate expiry, Vault sealed, OTel Collector dropping spans |
| DORA (engineering process) | `monitoring/alerts/dora-alerts.yaml` | Deployment frequency dropped, change failure rate high/critical, lead time regressed, MTTR regressed — see [`dora-metrics.md`](dora-metrics.md) |
| Kubernetes cluster | `kube-prometheus-stack`'s bundled `defaultRules` | Node not ready, disk pressure, API server latency — the standard rule set, not reinvented here |

## Dashboards

Three, provisioned via Grafana's sidecar (any ConfigMap labeled
`grafana_dashboard=1` is auto-loaded — see
`monitoring/prometheus/kube-prometheus-stack-values.yaml`'s
`grafana.sidecar.dashboards` block):

- **`application-overview.json`** — request rate, error ratio, latency
  percentiles, pod count/restarts, HPA state, and a Tempo trace-search
  panel, all filterable by environment.
- **`dora-metrics.json`** — the four DORA metrics, current value plus
  30/90-day trend, thresholds colored to the Elite/High/Medium/Low bands.
- **`pipeline-metrics.json`** — pipeline success rate, duration
  percentiles, and a breakdown of failures by ref — fed by
  `scripts/pipeline-metrics-exporter.py`, a separate concern from DORA
  metrics specifically (a lint-only MR pipeline has no deployment to
  measure, but it's still a pipeline worth tracking).

## What Terraform does not provision here

None of this — Prometheus, Grafana, Loki, Tempo, the OTel Collector — is a
Terraform resource. All of it is installed via `helm upgrade --install`
from `gitlab/ci/platform-bootstrap.yml`, using the values files in this
folder. See `terraform/README.md`'s "What Terraform does not manage"
section for the full reasoning: Terraform's job stops at "a working, empty
EKS cluster with the IAM plumbing Helm-deployed workloads need," so that
`terraform apply` never needs cluster credentials and `helm upgrade` never
needs AWS IAM permissions beyond what IRSA already grants.
