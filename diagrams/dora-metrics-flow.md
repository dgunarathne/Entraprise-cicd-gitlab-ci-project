# Diagram: DORA Metrics Flow

See [`../docs/dora-metrics.md`](../docs/dora-metrics.md) for the exact
PromQL and performance bands.

```mermaid
flowchart LR
    subgraph SOURCE["Source of truth"]
        GLAPI["GitLab API\ndeployments, issues labeled 'incident'"]
    end

    subgraph EXPORT["scripts/dora-exporter.py\n(scheduled every 15m)"]
        E1["export_deployments()\n-> ecp_deployment_info\n-> ecp_deployment_lead_time_seconds"]
        E2["export_incidents()\n-> ecp_incident_duration_seconds"]
    end

    subgraph PROM["Prometheus"]
        PG["Pushgateway\n(event-level gauges,\ngrouped by deployment_id/incident_id)"]
        RULES["Recording rules\n(dora-recording-rules.yaml)"]
    end

    subgraph METRICS["The four DORA metrics"]
        M1["Deployment Frequency\ncount_7d"]
        M2["Lead Time for Changes\np50_7d / p90_7d"]
        M3["Change Failure Rate\nratio_30d"]
        M4["Mean Time To Recovery\navg_90d"]
    end

    subgraph OUT["Visualization + Alerting"]
        DASH["Grafana:\ndora-metrics.json"]
        ALERT["Alertmanager:\ndora-alerts.yaml"]
    end

    GLAPI --> E1 --> PG
    GLAPI --> E2 --> PG
    PG -->|scraped| RULES
    RULES --> M1 & M2 & M3 & M4
    M1 & M2 & M3 & M4 --> DASH
    M1 & M2 & M3 & M4 --> ALERT

    style EXPORT fill:#5e81ac,color:#fff
    style METRICS fill:#a3be8c,color:#000
```
