import unittest
from datetime import datetime
from unittest.mock import patch

import httpx
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import Store, Watcher
from app.routers.watchers import create_watcher, update_watcher
from app.schemas import WatcherIn
from app.services import bestbuy, deal_engine, ebay, etsy, google_shopping
from app.services.query_match import join_words, split_words, title_has_excluded


def _item(title: str, current: float, original: float) -> dict:
    return {
        "title": title, "url": "", "imageUrl": "", "currentPrice": current,
        "originalPrice": original, "discountPercent": round((1 - current / original) * 100, 1),
    }


def _database(test: unittest.TestCase):
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False})
    Base.metadata.create_all(engine)
    db = sessionmaker(bind=engine, autoflush=False)()
    test.addCleanup(engine.dispose)
    test.addCleanup(db.close)
    return db


class ExcludedWordsTest(unittest.TestCase):
    def test_whole_words_plurals_and_phrases(self) -> None:
        words = ["part", "Owner's Guide", "knob"]
        for title in ("Range Parts", "PART: stove", "Tappan Owner&#39;s Guide", "4 Knobs"):
            self.assertTrue(title_has_excluded(title, words), title)
        for title in ("Apartment Range", "Party stove", "Owner guide", "Knobless range"):
            self.assertFalse(title_has_excluded(title, words), title)
        self.assertFalse(title_has_excluded("Anything", []))

    def test_saved_text_is_tidied(self) -> None:
        self.assertEqual(
            split_words(join_words([" manual ", "Manual", "print  ad,knob", "", "!"])),
            ["manual", "print ad", "knob"],
        )


class PriceFloorTest(unittest.TestCase):
    def setUp(self) -> None:
        self.db = _database(self)
        self.db.add(Store(
            id="etsy", name="Etsy", domain="etsy.com", category="Test", departments="",
            url="https://www.etsy.com", region="US", countries="*", scope="global",
        ))
        self.db.commit()

    def _scan(self, items: list[dict], **settings):
        watcher = Watcher(
            user_id="u1", query="range", match_mode="anyKeyword", store_ids="", active=True,
            created_at=datetime.utcnow(),
            **{"min_discount_percent": 25, "max_price": 650, "match_either": True, **settings},
        )
        self.db.add(watcher)
        self.db.commit()
        with (
            patch.object(deal_engine, "resolve_store_ids", return_value=["etsy"]),
            patch.object(deal_engine, "resolve_country", return_value="US"),
            patch.object(deal_engine.etsy_api, "is_configured", return_value=True),
            patch.object(deal_engine.etsy_api, "search_listings", return_value=items) as search,
        ):
            deals, _ = deal_engine.scan_watcher(self.db, watcher)
        self.sent = search.call_args.kwargs
        return deals

    def test_the_floor_and_words_apply_even_when_either_rule_is_enough(self) -> None:
        deals = self._scan(
            [
                _item("Manual", 8, 8),
                _item("Half price knob set", 10, 20),
                _item("Range door parts", 500, 900),
                _item("Range", 500, 500),
                _item("Discounted range", 900, 1500),
            ],
            min_price=200, exclude_words="part",
        )
        self.assertEqual(sorted(d.title for d in deals), ["Discounted range", "Range"])
        self.assertEqual((self.sent["min_price"], self.sent["max_price"]), (200, None))

    def test_reasons(self) -> None:
        deals = self._scan([_item("Manual", 8, 8)], min_price=200)
        self.assertIn("none met min $200 with min 25% off or max $650", deals[0].empty_reason)
        deals = self._scan([_item("Manual", 8, 8)], exclude_words="manual")
        self.assertIn("all of them had words you exclude", deals[0].empty_reason)

    def test_saving(self) -> None:
        made = create_watcher(
            WatcherIn(query="range", minPrice=200, excludeWords=["Manual", "manual"]), self.db, "u1"
        )
        self.assertEqual((made["minPrice"], made["excludeWords"]), (200, ["Manual"]))
        kept = update_watcher(made["id"], WatcherIn(query="range"), self.db, "u1")
        self.assertEqual((kept["minPrice"], kept["excludeWords"]), (200, ["Manual"]))
        cleared = update_watcher(
            made["id"], WatcherIn(query="range", minPrice=None, excludeWords=[]), self.db, "u1"
        )
        self.assertEqual((cleared["minPrice"], cleared["excludeWords"]), (None, []))


class StoreSearchesTest(unittest.TestCase):
    def test_each_store_is_asked_for_the_minimum(self) -> None:
        sent: list[tuple[str, dict]] = []

        def get(url: str, params=None, **_) -> httpx.Response:
            sent.append((url, params or {}))
            return httpx.Response(200, json={}, request=httpx.Request("GET", url))

        db = _database(self)
        with (
            patch.object(httpx, "get", side_effect=get),
            patch.object(ebay, "is_configured", return_value=True),
            patch.object(ebay, "_access_token", return_value="t"),
            patch.object(ebay, "_paused_until", 0.0),
            patch.object(etsy, "is_configured", return_value=True),
            patch.object(etsy, "_api_key_header", return_value={}),
            patch.object(google_shopping, "_api_key", return_value="k"),
            patch.object(bestbuy, "is_configured", return_value=True),
            patch.object(bestbuy, "_api_key", return_value="k"),
        ):
            for floor in (None, 200):
                ebay.search_listings(db, "range", "CA", min_price=floor)
                etsy.search_listings(db, "range", "CA", min_price=floor)
                google_shopping.search_listings(db, "range", "CA", min_price=floor)
                bestbuy.search_listings("range", "US", min_price=floor)
        # Eight requests: a different minimum never reuses the other one's results.
        self.assertEqual(len(sent), 8)
        self.assertNotIn("price", sent[0][1]["filter"])
        self.assertNotIn("min_price", sent[1][1])
        self.assertIn("price:[200.00],priceCurrency:USD", sent[4][1]["filter"])
        self.assertEqual(sent[5][1]["min_price"], 200)
        self.assertEqual(sent[6][1]["min_price"], "200.00")
        self.assertIn("salePrice>=200.00", sent[7][0])


if __name__ == "__main__":
    unittest.main()
