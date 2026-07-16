# Diagram: Monitoring Architecture

See [`../docs/monitoring.md`](../docs/monitoring.md) and
[`../monitoring/README.md`](../monitoring/README.md).

```mermaid
flowchart TB
    subgraph APP["Application pods (every namespace)"]
        A1["sample-service\n/metrics endpoint"]
        A2["OTLP trace export"]
        A3["stdout/stderr logs"]
    end

    subgraph COLLECT["Collection layer"]
        PROM["Prometheus\n(ServiceMonitor auto-discovery)"]
        OTEL["OpenTelemetry Collector"]
        PROMTAIL["Promtail\n(DaemonSet)"]
        PUSHGW["Pushgateway"]
    end

    subgraph EXPORT["Scheduled exporters"]
        DORA["scripts/dora-exporter.py\n(GitLab API -> DORA events)"]
        PIPE["scripts/pipeline-metrics-exporter.py"]
    end

    subgraph STORE["Storage"]
        TSDB["Prometheus TSDB"]
        LOKI["Loki"]
        TEMPO["Tempo"]
    end

    subgraph OUTPUT["Output"]
        GRAFANA["Grafana\n(dashboards, log/trace correlation)"]
        ALERTMGR["Alertmanager"]
        SLACK["Slack / Teams / Email / PagerDuty"]
    end

    A1 -->|scrape| PROM
    A2 -->|OTLP gRPC:4317| OTEL
    A3 --> PROMTAIL

    DORA --> PUSHGW
    PIPE --> PUSHGW
    PUSHGW -->|scraped| PROM

    OTEL -->|traces| TEMPO
    OTEL -->|span metrics, remote_write| PROM
    PROMTAIL --> LOKI
    PROM --> TSDB

    TSDB --> GRAFANA
    LOKI --> GRAFANA
    TEMPO --> GRAFANA
    TSDB --> ALERTMGR
    ALERTMGR --> SLACK

    style COLLECT fill:#5e81ac,color:#fff
    style STORE fill:#4c566a,color:#fff
    style OUTPUT fill:#8fbcbb,color:#000
```
