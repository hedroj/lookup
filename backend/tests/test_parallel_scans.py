import tempfile
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta
from pathlib import Path
from unittest.mock import patch

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import AppNotification, Deal, Store, Watcher
from app.routers.watchers import _watcher_out
from app.services import deal_engine


def _slow_search(db, query, country, **_):
    time.sleep(0.2)
    return [
        {
            "title": f"{query} {n}", "url": f"https://etsy.com/{n}", "imageUrl": "",
            "currentPrice": 10, "originalPrice": 20, "discountPercent": 50,
        }
        for n in range(3)
    ]


class ParallelScansTest(unittest.TestCase):
    def test_overlapping_scans_do_not_duplicate_deals(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        engine = create_engine(
            f"sqlite:///{Path(folder.name) / 'test.db'}",
            connect_args={"check_same_thread": False},
        )
        self.addCleanup(engine.dispose)
        Base.metadata.create_all(engine)
        session = sessionmaker(bind=engine)
        with session() as db:
            db.add(Store(
                id="etsy", name="Etsy", domain="etsy.com", category="Test", departments="",
                url="https://www.etsy.com", region="US", countries="*", scope="global",
            ))
            db.add(Watcher(
                id="w1", user_id="u1", query="lamp", match_mode="anyKeyword", max_price=None,
                min_discount_percent=0, store_ids="", active=True, created_at=datetime.utcnow(),
            ))
            db.commit()

        def scan(_) -> int:
            with session() as db:
                return len(deal_engine.scan_watcher(db, db.get(Watcher, "w1"))[0])

        with (
            patch.object(deal_engine, "resolve_store_ids", return_value=["etsy"]),
            patch.object(deal_engine, "resolve_country", return_value="US"),
            patch.object(deal_engine.etsy_api, "is_configured", return_value=True),
            patch.object(deal_engine.etsy_api, "search_listings", side_effect=_slow_search),
            ThreadPoolExecutor(max_workers=3) as pool,
        ):
            self.assertEqual(list(pool.map(scan, range(3))), [3, 3, 3])

        with session() as db:
            self.assertEqual(db.query(Deal).count(), 3)
            self.assertEqual(db.query(AppNotification).count(), 1)
            watcher = db.get(Watcher, "w1")
            self.assertLess(datetime.utcnow() - watcher.last_scanned_at, timedelta(minutes=1))
            self.assertEqual(_watcher_out(db, watcher)["lastScannedAt"].utcoffset(), timedelta(0))


if __name__ == "__main__":
    unittest.main()
