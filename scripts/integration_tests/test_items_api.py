"""Stage 25: Integration Tests. Broader than scripts/smoke-test.py's
happy-path round-trip — covers error responses and multi-item behavior
against a real deployed instance, run after the smoke test has already
confirmed the instance is minimally alive (see
gitlab/deploy/deploy-dev.yml's job ordering).
"""

import requests


def test_list_items_returns_array(base_url: str) -> None:
    response = requests.get(f"{base_url}/api/v1/items", timeout=10)
    assert response.status_code == 200
    assert isinstance(response.json(), list)


def test_create_then_appears_in_list(base_url: str) -> None:
    create = requests.post(
        f"{base_url}/api/v1/items",
        json={"name": "integration-test-item", "description": "scripts/integration_tests"},
        timeout=10,
    )
    assert create.status_code == 201
    item_id = create.json()["id"]

    listing = requests.get(f"{base_url}/api/v1/items", timeout=10)
    assert any(item["id"] == item_id for item in listing.json())

    requests.delete(f"{base_url}/api/v1/items/{item_id}", timeout=10)


def test_get_nonexistent_item_returns_404(base_url: str) -> None:
    response = requests.get(f"{base_url}/api/v1/items/999999999", timeout=10)
    assert response.status_code == 404


def test_delete_nonexistent_item_returns_404(base_url: str) -> None:
    response = requests.delete(f"{base_url}/api/v1/items/999999999", timeout=10)
    assert response.status_code == 404


def test_create_item_without_name_returns_422(base_url: str) -> None:
    response = requests.post(f"{base_url}/api/v1/items", json={"description": "missing name"}, timeout=10)
    assert response.status_code == 422


def test_create_item_optional_description(base_url: str) -> None:
    create = requests.post(f"{base_url}/api/v1/items", json={"name": "no-description-item"}, timeout=10)
    assert create.status_code == 201
    assert create.json()["description"] is None

    requests.delete(f"{base_url}/api/v1/items/{create.json()['id']}", timeout=10)
