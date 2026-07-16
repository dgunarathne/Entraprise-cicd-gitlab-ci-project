# monitoring/

Every observability component this platform runs, as Helm values and
Kubernetes-native resources — installed via `helm upgrade --install` from
`gitlab/ci/platform-bootstrap.yml`, never via a GitOps controller, same as
everything else in this repository.

## Layout

| Folder | Contains |
|---|---|
| `prometheus/` | `kube-prometheus-stack` values (bundles Prometheus, Alertmanager, and Grafana) + Pushgateway values (landing point for DORA/pipeline metrics) |
| `grafana/` | *(dashboard provisioning config lives inline in `prometheus/kube-prometheus-stack-values.yaml`'s `grafana:` block — this folder is reserved for any Grafana config that outgrows that, e.g. custom plugins)* |
| `loki/` | Loki (log storage) + Promtail (log shipper DaemonSet) values |
| `tempo/` | Tempo (trace storage) values |
| `otel/` | OpenTelemetry Collector values — the funnel every application's traces pass through before reaching Tempo |
| `dashboards/` | Grafana dashboard JSON: DORA metrics, application overview, pipeline metrics |
| `alerts/` | PrometheusRule (alerting) resources + Alertmanager routing config |
| `recording-rules/` | PrometheusRule (recording) resources — precompute the DORA metrics and SLO ratios the dashboards/alerts above read |

## Data flow

```
application pods --OTLP--> otel-collector --> Tempo (traces)
                                          \--> Prometheus remote-write (metrics)
application pods --/metrics scrape--> Prometheus (via each namespace's ServiceMonitor)
node/pod logs --> Promtail --> Loki
scripts/dora-exporter.py --> Prometheus Pushgateway --> Prometheus (scraped)
scripts/pipeline-metrics-exporter.py --> Prometheus Pushgateway --> Prometheus (scraped)
Prometheus --> Alertmanager (alerts) --> Slack / Teams / Email / PagerDuty
Prometheus + Loki + Tempo --> Grafana (dashboards, log/trace correlation)
```

## DORA metrics

Full metric definitions, the exact PromQL, and what each recording rule
means are in `recording-rules/dora-recording-rules.yaml`'s comments and
[`docs/dora-metrics.md`](../docs/dora-metrics.md) (delivered with `docs/`).
Short version: `scripts/dora-exporter.py` runs on a GitLab Pipeline
Schedule, queries the GitLab API for deployment and incident events, and
pushes them to the Pushgateway as event-level gauges
(`ecp_deployment_info`, `ecp_deployment_lead_time_seconds`,
`ecp_incident_duration_seconds`); the recording rules in this folder turn
those raw events into the four DORA metrics (Deployment Frequency, Lead
Time for Changes, Change Failure Rate, Mean Time To Recovery);
`dashboards/dora-metrics.json` visualizes them; `alerts/dora-alerts.yaml`
pages the platform team when a trend crosses out of its DORA performance
band.

## Verification

Every YAML file in this folder was checked with `yamllint`; every
dashboard JSON with `python3 -m json.tool` (valid JSON) plus a manual
schema check against Grafana's dashboard JSON model (`panels[].gridPos`,
`targets[].datasource`, `templating.list[]`). None of it has been applied
to a live cluster in this session — there is no AWS account connected —
so "verified" here means syntactically and structurally correct, not
"observed rendering real data." See the root README's Verification
section for the same caveat applied platform-wide.
