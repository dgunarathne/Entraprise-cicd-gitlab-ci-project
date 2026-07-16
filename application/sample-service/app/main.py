from fastapi import FastAPI
from fastapi.responses import JSONResponse
from prometheus_fastapi_instrumentator import Instrumentator

from app.config import get_settings
from app.otel import instrument_app
from app.routers import health, items

settings = get_settings()

app = FastAPI(
    title="sample-service",
    version=settings.app_version,
    description="Reference microservice for the Enterprise EKS CI/CD Platform.",
)

app.include_router(health.router)
app.include_router(items.router, prefix="/api/v1")

# Exposes /metrics in Prometheus text format; scraped via the chart's
# ServiceMonitor (see helm/sample-service/templates/servicemonitor.yaml).
Instrumentator().instrument(app).expose(app, endpoint="/metrics", include_in_schema=False)

# Disabled under test (APP_OTEL_ENABLED=false, set in tests/conftest.py) so
# the suite never blocks on retrying against an unreachable OTel Collector.
if settings.otel_enabled:
    instrument_app(app)


@app.get("/", include_in_schema=False)
def root() -> JSONResponse:
    return JSONResponse({"service": "sample-service", "version": settings.app_version})
