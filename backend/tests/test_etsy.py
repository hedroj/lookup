import unittest
from datetime import datetime, timedelta
from unittest.mock import patch

import httpx
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import SearchCache
from app.services import etsy as etsy_api


def _test_db(test: unittest.TestCase):
    engine = create_engine("sqlite://")
    Base.metadata.create_all(engine)
    db = sessionmaker(bind=engine)()
    test.addCleanup(engine.dispose)
    test.addCleanup(db.close)
    return db


class EtsyHelpersTest(unittest.TestCase):
    def test_money_parses_amount_and_divisor(self) -> None:
        self.assertEqual(
            etsy_api._money({"amount": 1999, "divisor": 100, "currency_code": "USD"}),
            19.99,
        )

    def test_listing_url_falls_back_to_listing_id(self) -> None:
        self.assertEqual(
            etsy_api._listing_url({"listing_id": 123456789}),
            "https://www.etsy.com/listing/123456789",
        )

    def test_listing_image_reads_batch_image_urls(self) -> None:
        listing = {
            "images": [
                {
                    "url_fullxfull": "https://i.etsystatic.com/example_full.jpg",
                    "url_570xN": "https://i.etsystatic.com/example_570.jpg",
                }
            ]
        }
        self.assertEqual(
            etsy_api._listing_image(listing),
            "https://i.etsystatic.com/example_full.jpg",
        )

    @patch("app.services.etsy.httpx.get")
    def test_search_listings_fetches_images_via_batch(self, mock_get) -> None:
        class FakeResponse:
            def __init__(self, payload: dict) -> None:
                self._payload = payload

            def raise_for_status(self) -> None:
                return None

            def json(self) -> dict:
                return self._payload

        mock_get.side_effect = [
            FakeResponse({"results": [{"listing_id": 42, "title": "Mug", "price": {"amount": 1200, "divisor": 100}}]}),
            FakeResponse(
                {
                    "results": [
                        {
                            "listing_id": 42,
                            "images": [
                                {
                                    "url_fullxfull": "https://i.etsystatic.com/mug_full.jpg",
                                    "url_570xN": "https://i.etsystatic.com/mug_570.jpg",
                                }
                            ],
                        }
                    ]
                }
            ),
        ]

        with patch.object(etsy_api, "is_configured", return_value=True):
            with patch.object(etsy_api, "_api_key_header", return_value={"x-api-key": "k:s"}):
                results = etsy_api.search_listings(_test_db(self), "mug", "US", limit=1)

        self.assertEqual(len(results), 1)
        self.assertEqual(results[0]["imageUrl"], "https://i.etsystatic.com/mug_full.jpg")
        self.assertEqual(mock_get.call_count, 2)
        batch_call = mock_get.call_args_list[1]
        self.assertIn("/listings/batch", batch_call.args[0])
        self.assertEqual(batch_call.kwargs["params"]["includes"], "Images")


class EtsyReuseTest(unittest.TestCase):
    def setUp(self) -> None:
        self.db = _test_db(self)
        self.calls: list[str] = []
        self.status = 200
        self.listings = [
            {"listing_id": 42, "title": "Mug", "price": {"amount": 1200, "divisor": 100}}
        ]
        for patcher in (
            patch.object(etsy_api, "is_configured", return_value=True),
            patch.object(etsy_api, "_api_key_header", return_value={}),
            patch.object(etsy_api, "_refresh_after", return_value=timedelta(minutes=15)),
            patch.object(etsy_api.httpx, "get", side_effect=self._get),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)

    def _get(self, url: str, **_) -> httpx.Response:
        self.calls.append(url.rsplit("/", 1)[-1])
        return httpx.Response(
            self.status, json={"results": self.listings}, request=httpx.Request("GET", url)
        )

    def _search(self, query: str = "mug", **options) -> list[dict]:
        self.calls.clear()
        return etsy_api.search_listings(self.db, query, "US", **options)

    def _age(self, minutes: int) -> None:
        for row in self.db.query(SearchCache):
            row.fetched_at = datetime.utcnow() - timedelta(minutes=minutes)
        self.db.commit()

    def test_repeat_scan_makes_no_requests(self) -> None:
        first = self._search()
        self.assertEqual(self.calls, ["active", "batch"])
        self._age(14)
        again = self._search()
        self.assertEqual(self.calls, [])
        self.assertEqual([row["url"] for row in again], [row["url"] for row in first])

    def test_searches_again_after_fifteen_minutes(self) -> None:
        self._search()
        self._age(16)
        self._search()
        self.assertEqual(self.calls, ["active", "batch"])

    def test_titles_have_no_html_codes(self) -> None:
        self.listings[0]["title"] = "Tappan Owner&#39;s Guide &amp; Manual"
        self.assertEqual(self._search()[0]["title"], "Tappan Owner's Guide & Manual")

    def test_empty_results_are_reused(self) -> None:
        self.listings = []
        self.assertEqual(self._search(), [])
        self.assertEqual(self._search(), [])
        self.assertEqual(self.calls, [])

    def test_a_changed_watcher_searches_again(self) -> None:
        self._search(max_price=20)
        self._search(max_price=30)
        self.assertEqual(self.calls, ["active", "batch"])
        self._search("teapot", max_price=30)
        self.assertEqual(self.calls, ["active", "batch"])

    def test_failed_searches_are_tried_again(self) -> None:
        self.status = 500
        with self.assertRaises(httpx.HTTPStatusError):
            self._search()
        self.status = 200
        self.assertEqual(len(self._search()), 1)
        self.assertEqual(self.calls, ["active", "batch"])


if __name__ == "__main__":
    unittest.main()
