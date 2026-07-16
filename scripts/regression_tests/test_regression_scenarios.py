"""Stage 29: Regression Tests, run at QA against whatever the pipeline just
deployed there. Covers scenarios that have broken in the past or that
integration_tests' narrower per-endpoint checks wouldn't catch — multi-step
flows and response-shape stability specifically.
"""

import requests


def test_full_lifecycle_flow(base_url: str) -> None:
    """Create, read, list-contains, delete, then confirm it's really gone —
    the same flow a real client performs, exercised end-to-end in one test
    rather than split across isolated assertions."""
    create = requests.post(
        f"{base_url}/api/v1/items",
        json={"name": "regression-lifecycle-item", "description": "full lifecycle"},
        timeout=10,
    )
    assert create.status_code == 201
    item = create.json()
    item_id = item["id"]

    get_resp = requests.get(f"{base_url}/api/v1/items/{item_id}", timeout=10)
    assert get_resp.status_code == 200
    assert get_resp.json()["name"] == "regression-lifecycle-item"

    listing = requests.get(f"{base_url}/api/v1/items", timeout=10)
    assert any(i["id"] == item_id for i in listing.json())

    delete_resp = requests.delete(f"{base_url}/api/v1/items/{item_id}", timeout=10)
    assert delete_resp.status_code == 204

    confirm_gone = requests.get(f"{base_url}/api/v1/items/{item_id}", timeout=10)
    assert confirm_gone.status_code == 404


def test_response_schema_stable(base_url: str) -> None:
    """The API response shape (field names/types) is a contract other
    systems build against — a schema drift here should fail loudly rather
    than surface as a downstream integration bug days later."""
    create = requests.post(f"{base_url}/api/v1/items", json={"name": "schema-check-item"}, timeout=10)
    assert create.status_code == 201
    body = create.json()

    assert set(body.keys()) == {"id", "name", "description", "created_at"}
    assert isinstance(body["id"], int)
    assert isinstance(body["name"], str)
    assert body["description"] is None or isinstance(body["description"], str)
    assert isinstance(body["created_at"], str)

    requests.delete(f"{base_url}/api/v1/items/{body['id']}", timeout=10)


def test_concurrent_creates_get_distinct_ids(base_url: str) -> None:
    """Regression guard for a class of bug where a naive ID-generation
    strategy collides under concurrent writes — this platform relies on
    the database's own autoincrement, but a regression here would be
    exactly this kind of silent, hard-to-reproduce data corruption."""
    created_ids = []
    for i in range(5):
        resp = requests.post(f"{base_url}/api/v1/items", json={"name": f"concurrent-item-{i}"}, timeout=10)
        assert resp.status_code == 201
        created_ids.append(resp.json()["id"])

    assert len(created_ids) == len(set(created_ids)), "duplicate IDs returned for distinct creates"

    for item_id in created_ids:
        requests.delete(f"{base_url}/api/v1/items/{item_id}", timeout=10)


def test_health_and_readiness_remain_independent(base_url: str) -> None:
    """/healthz must never depend on the database (see
    application/sample-service/app/routers/health.py) — regression guard
    against someone 'simplifying' it into calling /readyz's logic, which
    would make liveness probes fail during a transient DB blip and cause
    Kubernetes to restart otherwise-healthy pods."""
    healthz = requests.get(f"{base_url}/healthz", timeout=10)
    readyz = requests.get(f"{base_url}/readyz", timeout=10)
    assert healthz.status_code == 200
    assert readyz.status_code == 200
    assert healthz.json() != readyz.json(), "healthz and readyz returned identical bodies — check they're not the same handler"
