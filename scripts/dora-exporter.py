#!/usr/bin/env python3
"""DORA metrics collection. Run on a GitLab Pipeline Schedule (every 15m —
see gitlab/monitoring/dora-metrics.yml), independent of any code-change
pipeline. Queries the GitLab API for deployment and incident events in the
lookback window and pushes them to the Prometheus Pushgateway as
event-level gauges; monitoring/recording-rules/dora-recording-rules.yaml
turns those into the four DORA metrics. Full explanation of why
event-level gauges (rather than counters) is the right shape for this data:
docs/dora-metrics.md.

Pushed metrics:
  ecp_deployment_info{environment, service, deployment_id, image_tag, status} = 1
    One series per deployment, grouped (in the Pushgateway sense) by
    deployment_id so repeated runs never overwrite a prior event's series.

  ecp_deployment_lead_time_seconds{environment, service, deployment_id}
    Merge-commit-authored-at -> deployment-finished-at, in seconds.

  ecp_incident_duration_seconds{environment, severity, incident_id}
    opened_at -> closed_at, in seconds, for GitLab issues labeled "incident"
    that closed within the lookback window.

Usage:
  dora-exporter.py --gitlab-url <url> --project-id <id> \\
      --pushgateway-url <url> --lookback-hours <n>
"""

from __future__ import annotations

import argparse
import os
import sys
from datetime import datetime, timedelta, timezone

import gitlab
from prometheus_client import CollectorRegistry, Gauge, push_to_gateway

SERVICE_NAME = "sample-service"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gitlab-url", required=True)
    parser.add_argument("--project-id", required=True)
    parser.add_argument("--pushgateway-url", required=True)
    parser.add_argument("--lookback-hours", type=int, required=True)
    return parser.parse_args()


def push_deployment_event(
    pushgateway_url: str,
    environment: str,
    deployment_id: str,
    image_tag: str,
    status: str,
    lead_time_seconds: float | None,
) -> None:
    registry = CollectorRegistry()

    info_gauge = Gauge(
        "ecp_deployment_info",
        "One series per deployment event.",
        ["environment", "service", "deployment_id", "image_tag", "status"],
        registry=registry,
    )
    info_gauge.labels(environment, SERVICE_NAME, deployment_id, image_tag, status).set(1)

    if lead_time_seconds is not None:
        lead_time_gauge = Gauge(
            "ecp_deployment_lead_time_seconds",
            "Time from merge commit to deployment completion.",
            ["environment", "service", "deployment_id"],
            registry=registry,
        )
        lead_time_gauge.labels(environment, SERVICE_NAME, deployment_id).set(lead_time_seconds)

    # grouping_key includes deployment_id so the Pushgateway keeps every
    # event's series distinct rather than the newest push overwriting the
    # previous one under the same job/instance grouping.
    push_to_gateway(
        pushgateway_url,
        job="dora_exporter",
        registry=registry,
        grouping_key={"deployment_id": deployment_id},
    )


def push_incident_event(pushgateway_url: str, environment: str, severity: str, incident_id: str, duration_seconds: float) -> None:
    registry = CollectorRegistry()
    duration_gauge = Gauge(
        "ecp_incident_duration_seconds",
        "Time from incident opened to incident resolved.",
        ["environment", "severity", "incident_id"],
        registry=registry,
    )
    duration_gauge.labels(environment, severity, incident_id).set(duration_seconds)
    push_to_gateway(
        pushgateway_url,
        job="dora_exporter_incidents",
        registry=registry,
        grouping_key={"incident_id": incident_id},
    )


def export_deployments(gl: gitlab.Gitlab, project_id: str, since: datetime, pushgateway_url: str) -> int:
    project = gl.projects.get(project_id)
    count = 0

    for deployment in project.deployments.list(iterator=True, order_by="id", sort="desc"):
        finished_at = deployment.updated_at
        if finished_at is None:
            continue
        finished_dt = datetime.fromisoformat(finished_at.replace("Z", "+00:00"))
        if finished_dt < since:
            break  # deployments.list is sorted newest-first; nothing older matters

        environment = deployment.environment["name"] if deployment.environment else "unknown"
        status = "success" if deployment.status == "success" else "failed"
        deployment_id = str(deployment.id)
        image_tag = deployment.ref or "unknown"

        lead_time_seconds = None
        try:
            commit = project.commits.get(deployment.sha)
            committed_dt = datetime.fromisoformat(commit.committed_date.replace("Z", "+00:00"))
            lead_time_seconds = (finished_dt - committed_dt).total_seconds()
        except gitlab.exceptions.GitlabGetError:
            print(f"WARNING: could not fetch commit {deployment.sha} for deployment {deployment_id} — lead time omitted", file=sys.stderr)

        push_deployment_event(pushgateway_url, environment, deployment_id, image_tag, status, lead_time_seconds)
        count += 1

    return count


def export_incidents(gl: gitlab.Gitlab, project_id: str, since: datetime, pushgateway_url: str) -> int:
    project = gl.projects.get(project_id)
    count = 0

    for issue in project.issues.list(iterator=True, labels=["incident"], state="closed", updated_after=since.isoformat()):
        if issue.closed_at is None or issue.created_at is None:
            continue
        closed_dt = datetime.fromisoformat(issue.closed_at.replace("Z", "+00:00"))
        created_dt = datetime.fromisoformat(issue.created_at.replace("Z", "+00:00"))
        if closed_dt < since:
            continue

        severity = next((label.split("::", 1)[1] for label in issue.labels if label.startswith("severity::")), "unknown")
        environment = next((label.split("::", 1)[1] for label in issue.labels if label.startswith("environment::")), "prod")

        push_incident_event(pushgateway_url, environment, severity, str(issue.iid), (closed_dt - created_dt).total_seconds())
        count += 1

    return count


def main() -> int:
    args = parse_args()
    since = datetime.now(timezone.utc) - timedelta(hours=args.lookback_hours)

    api_token = os.environ.get("GITLAB_API_TOKEN")
    if not api_token:
        print(
            "GITLAB_API_TOKEN is not set. CI_JOB_TOKEN is not sufficient here — the "
            "deployments/issues list endpoints this script reads need a project or group "
            "access token with read_api scope. Configure GITLAB_API_TOKEN as a masked "
            "CI/CD variable (see .gitlab-ci.yml's variable list).",
            file=sys.stderr,
        )
        return 1
    gl = gitlab.Gitlab(args.gitlab_url, private_token=api_token)

    deployment_count = export_deployments(gl, args.project_id, since, args.pushgateway_url)
    print(f"Exported {deployment_count} deployment event(s) from the last {args.lookback_hours}h")

    incident_count = export_incidents(gl, args.project_id, since, args.pushgateway_url)
    print(f"Exported {incident_count} incident event(s) from the last {args.lookback_hours}h")

    return 0


if __name__ == "__main__":
    sys.exit(main())
