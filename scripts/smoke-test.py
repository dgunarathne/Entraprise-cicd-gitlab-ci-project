#!/usr/bin/env python3
"""Stage 24 (and every other environment's post-deploy sanity check):
confirms a freshly-deployed sample-service instance is actually serving
correct responses, not just that its pods reached Ready. Deliberately
narrow — smoke tests exist to fail fast and obviously, not to replace
scripts/integration_tests/.

Usage: smoke-test.py <base-url>
Exit code 0 = every check passed. Non-zero = at least one failed (printed
to stderr with which check and why).
"""

import sys

import requests

TIMEOUT_SECONDS = 10


def check(description: str, fn) -> bool:
    try:
        fn()
        print(f"PASS: {description}")
        return True
    except AssertionError as exc:
        print(f"FAIL: {description}: {exc}", file=sys.stderr)
        return False
    except requests.RequestException as exc:
        print(f"FAIL: {description}: request error: {exc}", file=sys.stderr)
        return False


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} <base-url>", file=sys.stderr)
        return 2

    base_url = sys.argv[1].rstrip("/")
    results = []

    def root_ok() -> None:
        resp = requests.get(f"{base_url}/", timeout=TIMEOUT_SECONDS)
        assert resp.status_code == 200, f"expected 200, got {resp.status_code}"
        assert resp.json().get("service") == "sample-service", f"unexpected body: {resp.text}"

    def healthz_ok() -> None:
        resp = requests.get(f"{base_url}/healthz", timeout=TIMEOUT_SECONDS)
        assert resp.status_code == 200, f"expected 200, got {resp.status_code}"

    def readyz_ok() -> None:
        resp = requests.get(f"{base_url}/readyz", timeout=TIMEOUT_SECONDS)
        assert resp.status_code == 200, f"expected 200, got {resp.status_code} — database dependency may be unreachable"

    def crud_roundtrip_ok() -> None:
        create = requests.post(
            f"{base_url}/api/v1/items",
            json={"name": "smoke-test-item", "description": "created by scripts/smoke-test.py"},
            timeout=TIMEOUT_SECONDS,
        )
        assert create.status_code == 201, f"create expected 201, got {create.status_code}: {create.text}"
        item_id = create.json()["id"]

        get_resp = requests.get(f"{base_url}/api/v1/items/{item_id}", timeout=TIMEOUT_SECONDS)
        assert get_resp.status_code == 200, f"get expected 200, got {get_resp.status_code}"

        delete_resp = requests.delete(f"{base_url}/api/v1/items/{item_id}", timeout=TIMEOUT_SECONDS)
        assert delete_resp.status_code == 204, f"delete expected 204, got {delete_resp.status_code}"

    def metrics_exposed_ok() -> None:
        resp = requests.get(f"{base_url}/metrics", timeout=TIMEOUT_SECONDS)
        assert resp.status_code == 200, f"expected 200, got {resp.status_code}"
        assert b"# HELP" in resp.content, "metrics endpoint did not return Prometheus text format"

    results.append(check("GET / returns service identity", root_ok))
    results.append(check("GET /healthz returns 200", healthz_ok))
    results.append(check("GET /readyz returns 200 (database reachable)", readyz_ok))
    results.append(check("POST/GET/DELETE /api/v1/items round-trip", crud_roundtrip_ok))
    results.append(check("GET /metrics exposes Prometheus format", metrics_exposed_ok))

    if not all(results):
        print(f"\n{results.count(False)}/{len(results)} smoke test(s) failed against {base_url}", file=sys.stderr)
        return 1

    print(f"\nAll {len(results)} smoke tests passed against {base_url}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
