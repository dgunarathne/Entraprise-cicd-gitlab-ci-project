# sample-service

Reference microservice deployed by this platform. A minimal FastAPI CRUD
service, chosen to exercise every stage of the CI/CD pipeline (unit tests,
coverage, SBOM, container scan, tracing, metrics, DB migration) without
being a distraction from the platform itself.

## Endpoints

| Method | Path | Purpose |
|---|---|---|
| `GET` | `/` | Service identity (name + version). |
| `GET` | `/healthz` | Liveness probe — process is up. No dependency checks. Used by the Kubernetes `livenessProbe`. |
| `GET` | `/readyz` | Readiness probe — checks the database is reachable. Used by the Kubernetes `readinessProbe` and by `scripts/smoke-test.sh`. |
| `GET` | `/metrics` | Prometheus text-format metrics, scraped via the Helm chart's `ServiceMonitor`. |
| `GET` | `/api/v1/items` | List items. |
| `POST` | `/api/v1/items` | Create an item. |
| `GET` | `/api/v1/items/{id}` | Fetch one item. |
| `DELETE` | `/api/v1/items/{id}` | Delete one item. |

## Local development

```bash
python3.12 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt

# run the app against local SQLite (default APP_DATABASE_URL)
uvicorn app.main:app --reload

# run the test suite with coverage (same command Stage 14/15 run in CI)
pytest --cov=app --cov-report=xml --cov-report=term-missing --junitxml=junit.xml

# lint / type-check / security-lint (same commands Stage 5/11 run in CI)
ruff check app tests
mypy app
bandit -r app

# apply database migrations locally
alembic upgrade head
```

## Configuration

All configuration is via environment variables prefixed `APP_` (see
`app/config.py`). In-cluster, non-sensitive values come from the chart's
`ConfigMap` and sensitive values (`APP_DATABASE_URL`) come from the
`ExternalSecret`-backed `Secret` — see
`helm/sample-service/templates/configmap.yaml` and
`helm/sample-service/templates/externalsecret.yaml`.

| Variable | Default | Purpose |
|---|---|---|
| `APP_APP_VERSION` | `0.1.0` | Reported by `GET /` and attached as the `deployment.environment`-adjacent OTel resource attribute. |
| `APP_ENVIRONMENT` | `development` | One of `development`, `qa`, `uat`, `staging`, `production`. |
| `APP_DATABASE_URL` | `sqlite:///./sample_service.db` | SQLAlchemy connection string. Postgres in every real environment. |
| `APP_OTEL_EXPORTER_OTLP_ENDPOINT` | in-cluster collector | Where trace spans are exported. |
| `APP_LOG_LEVEL` | `INFO` | Application log verbosity. |

## Database migrations

Managed with Alembic (`migrations/`). `migrations/versions/0001_create_items_table.py`
is the initial schema. New migrations are generated with
`alembic revision --autogenerate -m "<description>"` and are applied by the
Database Migration Pipeline (`gitlab/deploy/db-migration-pipeline.yml`) as a
distinct step before the application Deployment is rolled — never
automatically on pod start, so a migration failure never leaves a partially
migrated schema behind an already-rolling deployment. The `downgrade()`
function in every migration is what the Database Rollback path
(`docs/rollback-strategy.md`) invokes.

## Container image

Built via the multi-stage `Dockerfile`: a `builder` stage compiles/installs
Python dependencies with build tools present, and the `runtime` stage is
`python:3.12-slim` with only runtime libraries, a non-root `appuser`
(UID 10001), and no build toolchain — minimizing the attack surface Trivy
and Docker Scout (Stage 18) have to scan.
