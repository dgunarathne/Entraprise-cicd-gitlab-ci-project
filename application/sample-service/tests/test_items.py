from fastapi.testclient import TestClient


def test_create_and_list_items(client: TestClient) -> None:
    create_response = client.post(
        "/api/v1/items", json={"name": "widget", "description": "a widget"}
    )
    assert create_response.status_code == 201
    created = create_response.json()
    assert created["name"] == "widget"
    assert created["description"] == "a widget"

    list_response = client.get("/api/v1/items")
    assert list_response.status_code == 200
    assert len(list_response.json()) == 1


def test_get_item(client: TestClient) -> None:
    created = client.post("/api/v1/items", json={"name": "gadget"}).json()

    response = client.get(f"/api/v1/items/{created['id']}")
    assert response.status_code == 200
    assert response.json()["name"] == "gadget"


def test_get_item_not_found(client: TestClient) -> None:
    response = client.get("/api/v1/items/999")
    assert response.status_code == 404


def test_delete_item(client: TestClient) -> None:
    created = client.post("/api/v1/items", json={"name": "gadget"}).json()

    delete_response = client.delete(f"/api/v1/items/{created['id']}")
    assert delete_response.status_code == 204
    assert client.get(f"/api/v1/items/{created['id']}").status_code == 404


def test_delete_item_not_found(client: TestClient) -> None:
    response = client.delete("/api/v1/items/999")
    assert response.status_code == 404
