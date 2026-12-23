import os
import unittest
from datetime import datetime, timedelta
from unittest.mock import patch

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import UserSettings, Watcher
from app.services import background_scans as scans


class BackgroundScansTest(unittest.TestCase):
    def setUp(self) -> None:
        engine = create_engine("sqlite://")
        Base.metadata.create_all(engine)
        self.db = sessionmaker(bind=engine, autoflush=False)()
        self.addCleanup(engine.dispose)
        self.addCleanup(self.db.close)
        self.now = datetime.utcnow()
        self.scanned: list[str] = []
        self.result = ([], 0)
        for patcher in (
            patch.dict(scans._retry_at, clear=True),
            patch.dict(os.environ, {"SCAN_INTERVAL_MINUTES": "120"}),
            patch.object(scans, "scan_watcher", side_effect=self._scan),
            patch.object(scans, "print", create=True),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)
        self._user("here", timedelta(days=1))

    def _user(self, user_id: str, away: timedelta | None) -> None:
        seen = None if away is None else self.now - away
        self.db.add(UserSettings(user_id=user_id, country="CA", last_seen_at=seen))
        self.db.commit()

    def _watcher(self, name: str, minutes: int | None, user: str = "here", active: bool = True):
        self.db.add(Watcher(
            id=name, user_id=user, query=name, min_discount_percent=0, store_ids="", active=active,
            created_at=self.now,
            last_scanned_at=None if minutes is None else self.now - timedelta(minutes=minutes),
        ))
        self.db.commit()

    def _scan(self, db, watcher):
        self.scanned.append(watcher.id)
        if isinstance(self.result, Exception):
            raise self.result
        watcher.last_scanned_at = datetime.utcnow()
        db.commit()
        return self.result

    def _run_all(self) -> list[str]:
        self.scanned.clear()
        for _ in range(10):
            if not scans.run_once(self.db):
                return list(self.scanned)
        self.fail("It never runs out of watchers to scan")

    def test_scans_due_watchers_longest_waiting_first(self) -> None:
        self._watcher("recent", 119)
        self._watcher("due", 121)
        self._watcher("overdue", 500)
        self._watcher("never", None)
        self._watcher("off", None, active=False)
        self.assertEqual(self._run_all(), ["never", "overdue", "due"])
        self.assertEqual(self._run_all(), [])

    def test_only_for_people_who_opened_the_app_lately(self) -> None:
        self._user("away", timedelta(days=15))
        self._user("unseen", None)
        for user in ("away", "unseen", "no-settings", "here"):
            self._watcher(user, 500, user=user)
        self.assertEqual(self._run_all(), ["here"])

        scans.mark_seen(self.db, "away")
        self.assertEqual(self._run_all(), ["away"])

    def test_failed_scans_wait_before_trying_again(self) -> None:
        self._watcher("broken", 500)
        self.result = RuntimeError("down")
        self.assertEqual(self._run_all(), ["broken"])
        self.assertEqual(self._run_all(), [])
        scans._retry_at["broken"] = datetime.utcnow() - timedelta(seconds=1)
        self.assertEqual(self._run_all(), ["broken"])

    def test_opening_the_app_keeps_the_country(self) -> None:
        scans.mark_seen(self.db, "new", "gb")
        scans.mark_seen(self.db, "here", "US")
        self.assertEqual(self.db.get(UserSettings, "new").country, "GB")
        self.assertEqual(self.db.get(UserSettings, "here").country, "CA")
        self.assertGreaterEqual(self.db.get(UserSettings, "here").last_seen_at, self.now)

    def test_can_be_turned_off(self) -> None:
        with patch.dict(os.environ, {"BACKGROUND_SCANS": "false"}):
            scans.start()
        self.assertFalse(scans.status()["running"])


if __name__ == "__main__":
    unittest.main()
