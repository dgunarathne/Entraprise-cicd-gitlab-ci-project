from datetime import UTC, datetime, timedelta

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

import app.jobs.cleanup_stale_items as cleanup_module
from app.db import Base
from app.models import Item


def test_cleanup_stale_items_deletes_only_old_rows(monkeypatch) -> None:
    engine = create_engine(
        "sqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    testing_session_local = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    Base.metadata.create_all(bind=engine)

    now = datetime.now(UTC)
    with testing_session_local() as db:
        db.add(Item(name="old", created_at=now - timedelta(days=100)))
        db.add(Item(name="recent", created_at=now - timedelta(days=1)))
        db.commit()

    monkeypatch.setattr(cleanup_module, "SessionLocal", testing_session_local)

    deleted = cleanup_module.cleanup_stale_items(older_than_days=90)

    assert deleted == 1
    with testing_session_local() as db:
        remaining = [item.name for item in db.query(Item).all()]
    assert remaining == ["recent"]
