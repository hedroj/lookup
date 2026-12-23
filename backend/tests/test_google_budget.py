import unittest
from datetime import datetime, timedelta
from unittest.mock import patch

import httpx
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import SearchCall, UserSettings, Watcher
from app.services import deal_engine, google_shopping as google

START = datetime(2026, 12, 1)


class GoogleBudgetTest(unittest.TestCase):
    def setUp(self) -> None:
        engine = create_engine("sqlite://")
        Base.metadata.create_all(engine)
        self.db = sessionmaker(bind=engine, autoflush=False)()
        self.addCleanup(engine.dispose)
        self.addCleanup(self.db.close)
        self.now = START
        self.searched: list[tuple[str, datetime]] = []
        env = {"SERPAPI_KEY": "k", "SERPAPI_MONTHLY_LIMIT": "240", "SERPAPI_REFRESH_HOURS": "12"}
        clock = patch.object(google, "datetime")
        for patcher in (
            patch.dict("os.environ", env),
            patch.object(google, "_ensure_env"),
            patch.object(google.httpx, "get", side_effect=self._get),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)
        google.os.environ.pop("SERPAPI_DAILY_LIMIT", None)
        clock.start().utcnow.side_effect = lambda: self.now
        self.addCleanup(clock.stop)

    def _get(self, url: str, params: dict, **_) -> httpx.Response:
        self.searched.append((params["q"], self.now))
        item = {"title": "TV", "source": "Walmart", "extracted_price": 5.0}
        return httpx.Response(
            200, json={"shopping_results": [item]}, request=httpx.Request("GET", url)
        )

    def _search(self, query: str, in_use: int = 1) -> bool:
        try:
            return bool(google.search_listings(self.db, query, "CA", searches_in_use=in_use))
        except google.SearchUnavailable:
            return False

    def test_the_month_is_split_into_days(self) -> None:
        self.assertEqual(google.daily_limit(), 7)
        self.assertEqual([self._search(f"q{n}") for n in range(8)], [True] * 7 + [False])
        with self.assertRaisesRegex(google.SearchUnavailable, "for today are used up"):
            google.search_listings(self.db, "q8", "CA")
        self.now += timedelta(hours=25)
        self.assertTrue(self._search("q8"))

    def test_results_are_reused_longer_when_more_searches_share_the_day(self) -> None:
        hours = [google.refresh_after(n).total_seconds() / 3600 for n in (1, 3, 6, 30)]
        self.assertEqual(hours, [12, 12, 24, 120])

    def test_refreshing_leaves_one_search_for_a_new_watcher(self) -> None:
        self._search("mine")
        self.now += timedelta(hours=13)
        for n in range(5):
            self._search(f"q{n}")
        self.assertEqual(google.searches_used(self.db, timedelta(days=1)), 6)
        self.assertTrue(self._search("mine"))  # Shows the earlier results.
        self.assertEqual(len(self.searched), 6)
        self.assertTrue(self._search("new"))
        self.assertEqual(len(self.searched), 7)

    def test_thirty_watchers_share_a_month_fairly(self) -> None:
        names = [f"q{n}" for n in range(30)]
        shown_after_a_week = True
        while self.now < START + timedelta(days=31):
            for name in names:
                shown = self._search(name, in_use=30)
                if self.now >= START + timedelta(days=7):
                    shown_after_a_week &= shown
            self.now += timedelta(hours=2)
        self.assertLessEqual(self.db.query(SearchCall).count(), 240)
        self.assertTrue(shown_after_a_week)
        for name in names:
            times = [at for query, at in self.searched if query == name]
            self.assertGreaterEqual(len(times), 5)
            for last, following in zip(times, times[1:]):
                # Thirty new watchers at once take longer to get their first refresh.
                starting = last < START + timedelta(days=7)
                longest = timedelta(days=6.5 if starting else 5.5)
                self.assertLessEqual(following - last, longest)


class SearchesInUseTest(unittest.TestCase):
    def test_counts_different_searches_of_people_who_use_the_app(self) -> None:
        engine = create_engine("sqlite://")
        Base.metadata.create_all(engine)
        db = sessionmaker(bind=engine, autoflush=False)()
        self.addCleanup(engine.dispose)
        self.addCleanup(db.close)
        now = datetime.utcnow()
        for user, days in (("a", 1), ("b", 2), ("gone", 20)):
            db.add(UserSettings(
                user_id=user, country="CA", last_seen_at=now - timedelta(days=days)
            ))

        def add(name: str, user: str, query: str, **settings) -> Watcher:
            watcher = Watcher(id=name, user_id=user, query=query, **{
                "min_discount_percent": 0, "store_ids": "", "active": True, **settings,
            })
            db.add(watcher)
            return watcher

        mine = add("1", "a", "Lamp")
        add("2", "b", " lamp ")  # The same search.
        add("3", "b", "tv")
        add("4", "b", "tv", min_price=200)
        add("5", "b", "off", active=False)
        add("6", "gone", "gone")
        add("7", "b", "elsewhere", store_ids="ebay")
        db.commit()
        with patch.object(
            deal_engine, "resolve_store_ids",
            side_effect=lambda _db, _user, w: [w.store_ids or google.STORE_ID],
        ):
            self.assertEqual(deal_engine._google_searches_in_use(db, mine), 3)


if __name__ == "__main__":
    unittest.main()
