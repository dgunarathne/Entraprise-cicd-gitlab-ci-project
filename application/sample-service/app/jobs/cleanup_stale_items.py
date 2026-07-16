"""Deletes items older than a cutoff. Run by the CronJob rendered in
helm/sample-service/templates/cronjob.yaml — `python -m
app.jobs.cleanup_stale_items --older-than-days=90`. Kept in the same image
as the API server (no separate build/deploy artifact for a job this small).
"""

import argparse
import logging
from datetime import UTC, datetime, timedelta

from app.db import SessionLocal
from app.models import Item

logger = logging.getLogger(__name__)


def cleanup_stale_items(older_than_days: int) -> int:
    cutoff = datetime.now(UTC) - timedelta(days=older_than_days)

    db = SessionLocal()
    try:
        deleted = db.query(Item).filter(Item.created_at < cutoff).delete(synchronize_session=False)
        db.commit()
        return deleted
    finally:
        db.close()


def main() -> None:
    logging.basicConfig(level=logging.INFO)

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--older-than-days", type=int, required=True)
    args = parser.parse_args()

    deleted = cleanup_stale_items(args.older_than_days)
    logger.info("deleted %d item(s) older than %d day(s)", deleted, args.older_than_days)


if __name__ == "__main__":
    main()
