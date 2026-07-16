from fastapi import APIRouter, Depends, status
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.db import get_db

router = APIRouter(tags=["health"])


@router.get("/healthz", status_code=status.HTTP_200_OK)
def liveness() -> dict:
    """Liveness probe: process is up and can serve requests. No dependency checks."""
    return {"status": "ok"}


@router.get("/readyz", status_code=status.HTTP_200_OK)
def readiness(db: Session = Depends(get_db)) -> dict:
    """Readiness probe: verifies the database dependency is reachable."""
    db.execute(text("SELECT 1"))
    return {"status": "ready"}
