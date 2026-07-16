#!/usr/bin/env python3
"""Stage 37: Health Validation (and reused by
gitlab/rollback/emergency-rollback.yml and gitlab/deploy/dr-pipeline.yml).
Polls the live endpoint over a sustained window — a single 200 right after
cutover proves nothing about whether the new version holds up under real
traffic for more than a few seconds — and cross-checks the error-rate SLO
recording rule in Prometheus (monitoring/recording-rules/slo-recording-rules.yaml)
if reachable.

Usage:
  health-check.py --target-url <url> --prometheus-url <url> \\
      --namespace <namespace> --duration-seconds <n> [--poll-interval-seconds <n>]

Exit code 0 = healthy throughout the window. Non-zero = at least one
health check failed, or the Prometheus-reported error ratio exceeded 5%.
"""

import argparse
import sys
import time

import requests


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target-url", required=True)
    parser.add_argument("--prometheus-url", required=True)
    parser.add_argument("--namespace", required=True)
    parser.add_argument("--duration-seconds", type=int, required=True)
    parser.add_argument("--poll-interval-seconds", type=int, default=10)
    parser.add_argument("--max-error-ratio", type=float, default=0.05)
    return parser.parse_args()


def poll_http_health(target_url: str, duration_seconds: int, poll_interval_seconds: int) -> bool:
    target_url = target_url.rstrip("/")
    deadline = time.monotonic() + duration_seconds
    checks_run = 0
    checks_failed = 0

    while time.monotonic() < deadline:
        checks_run += 1
        try:
            healthz = requests.get(f"{target_url}/healthz", timeout=5)
            readyz = requests.get(f"{target_url}/readyz", timeout=5)
            if healthz.status_code != 200 or readyz.status_code != 200:
                checks_failed += 1
                print(f"  [{checks_run}] UNHEALTHY: healthz={healthz.status_code} readyz={readyz.status_code}", file=sys.stderr)
            else:
                print(f"  [{checks_run}] healthy")
        except requests.RequestException as exc:
            checks_failed += 1
            print(f"  [{checks_run}] UNHEALTHY: request failed: {exc}", file=sys.stderr)

        time.sleep(poll_interval_seconds)

    failure_ratio = checks_failed / checks_run if checks_run else 1.0
    print(f"HTTP health: {checks_run - checks_failed}/{checks_run} checks passed ({failure_ratio:.1%} failed)")
    return failure_ratio == 0


def check_prometheus_error_ratio(prometheus_url: str, namespace: str, max_error_ratio: float) -> bool:
    query = f'ecp:http_error_ratio:rate5m{{environment="{namespace}"}}'
    try:
        resp = requests.get(f"{prometheus_url}/api/v1/query", params={"query": query}, timeout=10)
        resp.raise_for_status()
        result = resp.json()["data"]["result"]
    except requests.RequestException as exc:
        print(f"WARNING: could not reach Prometheus at {prometheus_url}: {exc}. Skipping error-ratio check.", file=sys.stderr)
        return True
    except (KeyError, ValueError) as exc:
        print(f"WARNING: unexpected Prometheus response shape: {exc}. Skipping error-ratio check.", file=sys.stderr)
        return True

    if not result:
        print("No error-ratio data yet for this environment (too soon after deploy) — not treated as a failure.")
        return True

    error_ratio = float(result[0]["value"][1])
    print(f"Prometheus error ratio: {error_ratio:.2%} (threshold: {max_error_ratio:.0%})")
    return error_ratio <= max_error_ratio


def main() -> int:
    args = parse_args()

    print(f"Polling {args.target_url} every {args.poll_interval_seconds}s for {args.duration_seconds}s...")
    http_ok = poll_http_health(args.target_url, args.duration_seconds, args.poll_interval_seconds)

    print(f"Checking error ratio in Prometheus for namespace={args.namespace}...")
    prometheus_ok = check_prometheus_error_ratio(args.prometheus_url, args.namespace, args.max_error_ratio)

    if http_ok and prometheus_ok:
        print("Health validation PASSED.")
        return 0

    print("Health validation FAILED.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
