import unittest
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

import httpx
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import SearchCache
from app.services import ebay


class FakeEbay:
    """Answers like eBay and records which endpoints were called."""

    def __init__(self) -> None:
        self.calls: list[str] = []
        self.item_ids = ["v1|1|0", "v1|2|0", "v1|3|0"]
        self.search_status = 200
        self.item_status = 200
        self.remaining = 0
        self.reset = datetime.now(timezone.utc) + timedelta(hours=5)

    def get(self, url: str, **_) -> httpx.Response:
        request = httpx.Request("GET", url)
        if "rate_limit" in url:
            self.calls.append("limits")
            rate = {"remaining": self.remaining, "reset": self.reset.isoformat()}
            resource = {"name": "buy.browse", "rates": [rate]}
            return httpx.Response(
                200, json={"rateLimits": [{"resources": [resource]}]}, request=request
            )
        if "item_summary" in url:
            self.calls.append("search")
            items = [
                {"itemId": item_id, "title": item_id, "price": {"value": "10"}}
                for item_id in self.item_ids
            ]
            return httpx.Response(
                self.search_status, json={"itemSummaries": items}, request=request
            )
        self.calls.append("item")
        only_us = {"regionIncluded": [{"regionId": "US", "regionType": "COUNTRY"}]}
        body = {"shipToLocations": only_us} if "|2|" in url else {}
        return httpx.Response(self.item_status, json=body, request=request)


class EbayLimitTest(unittest.TestCase):
    def setUp(self) -> None:
        engine = create_engine("sqlite://")
        Base.metadata.create_all(engine)
        self.db = sessionmaker(bind=engine)()
        self.addCleanup(engine.dispose)
        self.addCleanup(self.db.close)
        self.ebay = FakeEbay()
        for patcher in (
            patch.object(ebay, "is_configured", return_value=True),
            patch.object(ebay, "_access_token", return_value="token"),
            patch.object(ebay, "_refresh_after", return_value=timedelta(minutes=15)),
            patch.object(ebay, "_paused_until", 0.0),
            patch.object(ebay, "_pause_reason", ""),
            patch.object(ebay.httpx, "get", side_effect=self.ebay.get),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)

    def _search(self) -> list[str]:
        self.ebay.calls.clear()
        return [row["title"] for row in ebay.search_listings(self.db, "tv", "CA")]

    def _age_searches(self, age: timedelta) -> None:
        for row in self.db.query(SearchCache).filter(SearchCache.key.startswith("ebay-search:")):
            row.fetched_at = datetime.utcnow() - age
        self.db.commit()

    def test_repeat_scan_makes_no_requests(self) -> None:
        first = self._search()
        self.assertEqual(sorted(self.ebay.calls), ["item", "item", "item", "search"])
        self.assertEqual(first, ["v1|1|0", "v1|3|0"])  # 2 ships only to the US

        self.assertEqual(self._search(), first)
        self.assertEqual(self.ebay.calls, [])

    def test_refresh_only_looks_up_new_listings(self) -> None:
        self._search()
        self._age_searches(timedelta(minutes=20))
        self.ebay.item_ids.append("v1|4|0")

        self.assertEqual(self._search(), ["v1|1|0", "v1|3|0", "v1|4|0"])
        self.assertEqual(self.ebay.calls, ["search", "item"])

    def test_limit_pauses_requests_and_keeps_last_results(self) -> None:
        first = self._search()
        self._age_searches(timedelta(hours=1))
        self.ebay.search_status = 429

        self.assertEqual(self._search(), first)
        self.assertEqual(self.ebay.calls, ["search", "limits"])
        self.assertEqual(self._search(), first)
        self.assertEqual(self.ebay.calls, [])

    def test_limit_without_results_gives_the_reason(self) -> None:
        self.ebay.search_status = 429
        with self.assertRaisesRegex(ebay.SearchUnavailable, "daily request limit.*resets at"):
            self._search()
        self.assertAlmostEqual(ebay._paused_until, self.ebay.reset.timestamp(), delta=1)

    def test_short_pause_when_the_daily_limit_is_not_used_up(self) -> None:
        self.ebay.search_status = 429
        self.ebay.remaining = 100
        with self.assertRaisesRegex(ebay.SearchUnavailable, "slow down"):
            self._search()

    def test_results_older_than_two_days_are_not_shown(self) -> None:
        self._search()
        self._age_searches(timedelta(hours=49))
        self.ebay.search_status = 500
        with self.assertRaisesRegex(ebay.SearchUnavailable, "HTTP 500"):
            self._search()

    def test_failed_shipping_checks_are_tried_again(self) -> None:
        self.ebay.item_status = 500
        self._search()
        self._age_searches(timedelta(minutes=20))
        self.ebay.item_status = 200

        self.assertEqual(self._search(), ["v1|1|0", "v1|3|0"])
        self.assertEqual(self.ebay.calls.count("item"), 3)

    def test_limit_during_shipping_checks_pauses(self) -> None:
        self.ebay.item_status = 429
        self._search()
        self.assertIn("limits", self.ebay.calls)
        self.assertGreater(ebay._paused_until, 0)


if __name__ == "__main__":
    unittest.main()
