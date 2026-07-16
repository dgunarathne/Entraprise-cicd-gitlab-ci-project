# DORA Metrics

The four metrics from Google's DevOps Research and Assessment program,
implemented end to end: collection, storage, visualization, and alerting.

## Why event-level gauges, not counters, in a Pushgateway

Prometheus's Pushgateway is designed for short-lived batch jobs whose
metrics wouldn't otherwise survive to be scraped — exactly
`scripts/dora-exporter.py`'s situation, since it runs on a schedule and
exits. The natural instinct is to push *counters* (deployments so far),
but a counter pushed from a stateless script that queries "what happened
in the last N hours" would double-count on every run unless the script
tracked its own high-water mark somewhere durable. Instead,
`scripts/dora-exporter.py` pushes one **gauge sample per event**
(`ecp_deployment_info`, valued `1`, with `deployment_id` in the
Pushgateway grouping key), so Prometheus's own `count_over_time()` /
`quantile_over_time()` functions do the aggregation over whatever window a
query asks for, using each event's own labels rather than a manually
maintained running total. Re-running the exporter with overlapping
lookback windows is idempotent — the same `deployment_id` just gets pushed
again to the same grouping key.

## The four metrics

### Deployment Frequency

**Definition**: how often code successfully reaches Production.
**Recording rule**: `ecp:dora_deployment_frequency:count_7d` in
`monitoring/recording-rules/dora-recording-rules.yaml` —
`count(count_over_time(ecp_deployment_info{status="success"}[7d])) by (environment, service)`.
**Bands**: Elite = on-demand (multiple/day); High = weekly-monthly;
Medium = monthly-6 months; Low = fewer than every 6 months.
**Alert**: `DeploymentFrequencyDropped` (`monitoring/alerts/dora-alerts.yaml`)
fires if the 7-day count reaches zero, `for: 6h` — long enough to not page
over an intentional freeze, short enough to catch a broken `release/*`
pipeline within the same business day.

### Lead Time for Changes

**Definition**: time from a commit landing (merge to the deploying branch)
to that commit reaching Production.
**Source metric**: `ecp_deployment_lead_time_seconds`, computed by
`scripts/dora-exporter.py` as `deployment.finished_at - merge_commit.committed_date`,
read from the GitLab API per deployment.
**Recording rules**: p50 and p90 over a 7-day window
(`ecp:dora_lead_time_seconds:p50_7d` / `p90_7d`).
**Bands**: Elite = less than 1 day; High = 1 day-1 week; Medium = 1
week-1 month; Low = more than 1 month.
**Alert**: `LeadTimeRegressed` fires if p90 exceeds 7 days for 6 hours —
signals a stuck `release/*` branch, a broken pipeline stage, or an
approval-gate bottleneck.

### Change Failure Rate

**Definition**: the fraction of Production deployments that either failed
outright or required a rollback within 1 hour of shipping.
**Recording rule**: `ecp:dora_change_failure_rate:ratio_30d` —
`sum(count_over_time(ecp_deployment_info{environment="prod", status="failed"}[30d])) / sum(count_over_time(ecp_deployment_info{environment="prod"}[30d]))`.
`scripts/dora-exporter.py` marks a deployment `status="failed"` for both
cases — a deploy that shipped and then needed
`docs/rollback-strategy.md`'s Automatic Rollback is, from a DORA
standpoint, exactly as much "a change that failed" as one that never went
live at all.
**Bands**: Elite/High = 0-15%; Medium = 16-30%; Low = more than 30%.
**Alerts**: `ChangeFailureRateHigh` (warning, >15%) and
`ChangeFailureRateCritical` (critical, >30%), both `for: 1h`.

### Mean Time To Recovery (MTTR)

**Definition**: average time from a Production incident opening to its
resolution.
**Source metric**: `ecp_incident_duration_seconds`, computed from GitLab
Issues labeled `incident` (opened_at → closed_at), read by
`scripts/dora-exporter.py`'s `export_incidents()`.
**Recording rule**: `ecp:dora_mttr_seconds:avg_90d` — a 90-day average
window specifically, since Production incidents are rare enough that a
30-day window can have zero or one data point and swing wildly.
**Bands**: Elite = less than 1 hour; High = less than 1 day; Medium = 1
day-1 week; Low = more than 1 week.
**Alert**: `MTTRRegressed` fires if the 90-day average exceeds 1 hour.

## Data flow

```
GitLab API (deployments, issues)
  → scripts/dora-exporter.py (scheduled every 15m via a GitLab Pipeline
    Schedule, see gitlab/monitoring/dora-metrics.yml)
  → Prometheus Pushgateway (monitoring/prometheus/pushgateway-values.yaml)
  → Prometheus (scraped via additionalScrapeConfigs, kube-prometheus-stack-values.yaml)
  → Recording rules (monitoring/recording-rules/dora-recording-rules.yaml)
  → Grafana dashboard (monitoring/dashboards/dora-metrics.json)
  → Alertmanager (monitoring/alerts/dora-alerts.yaml, monitoring/alerts/alertmanager-config.yaml)
```

## Implementation

The exporter needs a `GITLAB_API_TOKEN` CI/CD variable (project or group
access token, `read_api` scope — `CI_JOB_TOKEN` cannot list deployments or
issues broadly enough for this). See the root
[`.gitlab-ci.yml`](../.gitlab-ci.yml)'s documented variable list and
`scripts/dora-exporter.py`'s own header comment for the full argument
contract.
