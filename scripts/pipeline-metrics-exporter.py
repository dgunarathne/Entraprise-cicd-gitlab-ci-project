#!/usr/bin/env python3
"""Records one pipeline's outcome to the Prometheus Pushgateway. Called as
the very last job of every pipeline (gitlab/monitoring/dora-metrics.yml's
pipeline-metrics-export, `rules: - when: always`), so it runs whether the
pipeline succeeded or failed. Feeds
monitoring/dashboards/pipeline-metrics.json's success-rate/duration panels
— a separate concern from the DORA metrics scripts/dora-exporter.py
collects, which are about *deployments* specifically, not every pipeline
(a linting-only MR pipeline has no deployment to measure).

Usage:
  pipeline-metrics-exporter.py --pushgateway-url <url> --pipeline-id <id> \\
      --pipeline-source <source> --ref <ref> --status <status>
"""

from __future__ import annotations

import argparse
import sys

from prometheus_client import CollectorRegistry, Gauge, push_to_gateway


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pushgateway-url", required=True)
    parser.add_argument("--pipeline-id", required=True)
    parser.add_argument("--pipeline-source", required=True)
    parser.add_argument("--ref", required=True)
    parser.add_argument("--status", required=True, choices=["success", "failed", "canceled", "skipped"])
    return parser.parse_args()


def main() -> int:
    args = parse_args()

    registry = CollectorRegistry()
    info_gauge = Gauge(
        "ecp_pipeline_info",
        "One series per pipeline completion.",
        ["pipeline_id", "pipeline_source", "ref", "status"],
        registry=registry,
    )
    info_gauge.labels(args.pipeline_id, args.pipeline_source, args.ref, args.status).set(1)

    push_to_gateway(
        args.pushgateway_url,
        job="pipeline_metrics_exporter",
        registry=registry,
        grouping_key={"pipeline_id": args.pipeline_id},
    )

    print(f"Recorded pipeline {args.pipeline_id} ({args.pipeline_source}, ref={args.ref}): {args.status}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
