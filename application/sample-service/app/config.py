from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Runtime configuration, sourced from environment variables.

    In-cluster, these env vars are populated by the ConfigMap (non-sensitive)
    and ExternalSecret-backed Secret (sensitive, e.g. database_url) rendered
    by the Helm chart per environment.
    """

    model_config = SettingsConfigDict(env_prefix="APP_", env_file=".env", extra="ignore")

    app_version: str = "0.1.0"
    environment: str = "development"
    database_url: str = "sqlite:///./sample_service.db"
    otel_enabled: bool = True
    otel_exporter_otlp_endpoint: str = "http://otel-collector.observability.svc.cluster.local:4317"
    log_level: str = "INFO"


@lru_cache
def get_settings() -> Settings:
    return Settings()
