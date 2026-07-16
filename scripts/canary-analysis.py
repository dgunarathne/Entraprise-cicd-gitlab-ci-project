#!/usr/bin/env python3
"""Automated canary analysis, run at each ramp step in
gitlab/deploy/deploy-staging.yml (canary-analysis-1 at 10% weight,
canary-analysis-2 at 50%). Queries the canary track's error rate and p99
latency directly — filtered by the `track="canary"` label
helm/sample-service/templates/servicemonitor.yaml's relabeling config
promotes onto every metric sample — and fails (non-zero exit) if either
crosses its threshold, which is what
gitlab/rollback/automatic-rollback.yml's canary-abort-staging job is
`rules: when: on_failure` against.

Usage:
  canary-analysis.py --prometheus-url <url> --namespace <namespace> \\
      --max-error-rate <ratio> --max-p99-latency-ms <ms>
"""

from __future__ import annotations

import argparse
import sys

import requests


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prometheus-url", required=True)
    parser.add_argument("--namespace", required=True)
    parser.add_argument("--max-error-rate", type=float, required=True)
    parser.add_argument("--max-p99-latency-ms", type=float, required=True)
    return parser.parse_args()


def query_prometheus(prometheus_url: str, query: str) -> float | None:
    resp = requests.get(f"{prometheus_url}/api/v1/query", params={"query": query}, timeout=10)
    resp.raise_for_status()
    result = resp.json()["data"]["result"]
    if not result:
        return None
    return float(result[0]["value"][1])


def main() -> int:
    args = parse_args()

    error_rate_query = (
        f'sum(rate(http_requests_total{{job="sample-service", environment="{args.namespace}", '
        f'track="canary", status_code=~"5.."}}[5m])) '
        f"/ "
        f'sum(rate(http_requests_total{{job="sample-service", environment="{args.namespace}", track="canary"}}[5m]))'
    )
    p99_latency_query = (
        f'histogram_quantile(0.99, sum(rate(http_request_duration_seconds_bucket{{'
        f'job="sample-service", environment="{args.namespace}", track="canary"}}[5m])) by (le))'
    )

    try:
        error_rate = query_prometheus(args.prometheus_url, error_rate_query)
        p99_latency_seconds = query_prometheus(args.prometheus_url, p99_latency_query)
    except requests.RequestException as exc:
        print(f"FAIL: could not reach Prometheus at {args.prometheus_url}: {exc}", file=sys.stderr)
        return 1

    if error_rate is None or p99_latency_seconds is None:
        print(
            "FAIL: no canary-track metrics returned yet — either the canary track has no traffic "
            "yet (too soon after deploy/ramp) or the ServiceMonitor relabeling isn't promoting the "
            "'track' label. Treating as a failure rather than a pass: an analysis that can't see any "
            "data is not evidence the canary is healthy.",
            file=sys.stderr,
        )
        return 1

    p99_latency_ms = p99_latency_seconds * 1000
    print(f"Canary error rate: {error_rate:.2%} (threshold: {args.max_error_rate:.2%})")
    print(f"Canary p99 latency: {p99_latency_ms:.0f}ms (threshold: {args.max_p99_latency_ms:.0f}ms)")

    if error_rate > args.max_error_rate:
        print("FAIL: canary error rate exceeds threshold.", file=sys.stderr)
        return 1
    if p99_latency_ms > args.max_p99_latency_ms:
        print("FAIL: canary p99 latency exceeds threshold.", file=sys.stderr)
        return 1

    print("PASS: canary analysis within thresholds.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
