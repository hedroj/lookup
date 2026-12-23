import json
import unittest
from datetime import timedelta
from unittest.mock import patch

import httpx
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import Deal, SearchCache, SearchCall, Store, Watcher
from app.serializers import deal_to_out
from app.services import deal_engine, google_shopping as google

PAYLOAD = {
    "shopping_results": [
        {
            "title": "GE Electric Range",
            "source": "Walmart - Some Seller",
            "product_link": "https://www.google.com/shopping/product/1",
            "extracted_price": 600.0,
            "extracted_old_price": 800.0,
            "thumbnail": "https://img/1.jpg",
            "delivery": "Free delivery",
            "immersive_product_page_token": "tok",
        },
        {"title": "Electric Range", "source": "Best Buy", "extracted_price": 500.0},
        {"title": "Electric Range", "source": "eBay - joe", "extracted_price": 10.0},
        {
            "title": "Electric Range",
            "source": "Phone Co",
            "extracted_price": 1.0,
            "installment": {"extracted_price": 30},
        },
        {"title": "No price", "source": "Target"},
    ]
}


def _response(status: int, body: dict) -> httpx.Response:
    return httpx.Response(status, json=body, request=httpx.Request("GET", "https://serpapi.com"))


class GoogleShoppingTest(unittest.TestCase):
    def setUp(self) -> None:
        engine = create_engine("sqlite://")
        Base.metadata.create_all(engine)
        self.db = sessionmaker(bind=engine, autoflush=False)()
        self.addCleanup(engine.dispose)
        self.addCleanup(self.db.close)
        env = {
            "SERPAPI_KEY": "secret-key",
            "SERPAPI_MONTHLY_LIMIT": "3",
            "SERPAPI_DAILY_LIMIT": "3",
            "SERPAPI_REFRESH_HOURS": "12",
        }
        for patcher in (
            patch.dict("os.environ", env),
            patch.object(google, "_ensure_env"),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)
        get = patch.object(google.httpx, "get", return_value=_response(200, PAYLOAD))
        self.get = get.start()
        self.addCleanup(get.stop)

    def _search(self, query: str = "electric range", **kwargs) -> list[dict]:
        return google.search_listings(self.db, query, "CA", **kwargs)

    def test_maps_retailers_and_skips_unusable_items(self) -> None:
        rows = self._search(skip_sellers=("ebay",))
        self.assertEqual([r["sellerName"] for r in rows], ["Walmart", "Best Buy"])
        self.assertEqual(rows[0]["discountPercent"], 25.0)
        self.assertEqual(rows[1]["discountPercent"], 0.0)
        self.assertEqual(self.get.call_args.kwargs["params"]["gl"], "ca")

    def test_reuses_results_until_they_expire(self) -> None:
        self._search()
        self._search(" Electric  RANGE ")
        self.assertEqual(self.get.call_count, 1)
        self.db.query(SearchCache).one().fetched_at -= timedelta(hours=13)
        self.db.commit()
        self._search()
        self.assertEqual(self.get.call_count, 2)

    def test_stops_at_the_limit_and_old_calls_expire(self) -> None:
        for query in ("a", "b", "c"):
            self._search(query)
        with self.assertRaisesRegex(google.SearchUnavailable, "paused"):
            self._search("d")
        self.assertEqual(self.get.call_count, 3)
        for call in self.db.query(SearchCall):
            call.called_at -= timedelta(days=32)
        self.db.commit()
        self._search("d")
        self.assertEqual(self.get.call_count, 4)

    def test_limit_still_shows_recent_results(self) -> None:
        self._search("a")
        self.db.query(SearchCache).one().fetched_at -= timedelta(hours=13)
        self.db.commit()
        with patch.object(google, "monthly_limit", return_value=1):
            self.assertTrue(self._search("a"))
        self.assertEqual(self.get.call_count, 1)

    def test_failure_waits_before_retrying_and_hides_the_key(self) -> None:
        self.get.side_effect = httpx.ConnectError("https://serpapi.com?api_key=secret-key")
        for _ in range(2):
            with self.assertRaises(google.SearchUnavailable) as caught:
                self._search()
            self.assertNotIn("secret-key", str(caught.exception))
        self.assertEqual(self.get.call_count, 1)

    def test_no_results_is_not_a_failure(self) -> None:
        self.get.return_value = _response(
            200, {"error": "Google hasn't returned any results for this query."}
        )
        self.assertEqual(self._search(), [])

    def test_bad_key_is_explained(self) -> None:
        self.get.return_value = _response(401, {"error": "Invalid API key."})
        with self.assertRaisesRegex(google.SearchUnavailable, "SERPAPI_KEY"):
            self._search()

    def test_store_link_matches_the_retailer(self) -> None:
        self.get.return_value = _response(
            200,
            {
                "product_results": {
                    "stores": [
                        {"name": "Best Buy", "link": "https://bestbuy.com/x"},
                        {"name": "Walmart", "link": "https://walmart.com/x"},
                    ]
                }
            },
        )
        find = google.find_store_link
        self.assertEqual(find(self.db, "tok", "Walmart"), "https://walmart.com/x")
        self.assertIsNone(find(self.db, "tok", "Target"))
        self.assertEqual(self.get.call_count, 1)

    def test_scan_saves_deals_under_retailer_names(self) -> None:
        store = Store(
            id=google.STORE_ID,
            name="Google Shopping",
            domain="google.com",
            category="Many stores",
            url="https://shopping.google.com",
            scope="global",
        )
        watcher = Watcher(
            id="w", user_id="u", query="electric range", match_mode="anyKeyword",
            min_discount_percent=0, store_ids="", active=True,
        )
        self.db.add_all([store, watcher])
        self.db.commit()
        with (
            patch.object(deal_engine, "resolve_store_ids", return_value=[store.id]),
            patch.object(deal_engine, "_directly_searched_sellers", return_value=("ebay",)),
        ):
            _, first_notes = deal_engine.scan_watcher(self.db, watcher)
            deals, notes = deal_engine.scan_watcher(self.db, watcher)
        self.assertEqual((first_notes, notes), (1, 0))
        self.assertEqual(self.db.query(Deal).count(), 2)
        self.assertEqual(self.get.call_count, 1)
        out = [deal_to_out(d, store, watcher) for d in deals]
        self.assertEqual([d["storeName"] for d in out], ["Walmart", "Best Buy"])
        self.assertNotIn("tok", json.dumps(out, default=str))


if __name__ == "__main__":
    unittest.main()
