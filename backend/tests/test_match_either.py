import unittest
from datetime import datetime
from unittest.mock import patch

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import Store, Watcher
from app.routers.watchers import create_watcher, update_watcher
from app.schemas import WatcherIn
from app.services import deal_engine


def _item(title: str, current: float, original: float) -> dict:
    return {
        "title": title, "url": f"https://etsy.com/{title}", "imageUrl": "",
        "currentPrice": current, "originalPrice": original,
        "discountPercent": round((1 - current / original) * 100, 1),
    }


ITEMS = [
    _item("both", 100, 200),
    _item("cheap", 100, 100),
    _item("discounted", 300, 600),
    _item("neither", 300, 300),
]


class MatchEitherTest(unittest.TestCase):
    def setUp(self) -> None:
        engine = create_engine("sqlite://")
        Base.metadata.create_all(engine)
        self.db = sessionmaker(bind=engine)()
        self.addCleanup(engine.dispose)
        self.addCleanup(self.db.close)
        self.db.add(Store(
            id="etsy", name="Etsy", domain="etsy.com", category="Test", departments="",
            url="https://www.etsy.com", region="US", countries="*", scope="global",
        ))

    def _scan(self, *, either: bool, max_price: float | None = 150, min_off: float = 25):
        """Returns the matching titles and the price cap sent to the store."""
        watcher = Watcher(
            user_id="u1", query="lamp", match_mode="anyKeyword", max_price=max_price,
            min_discount_percent=min_off, match_either=either, store_ids="", active=True,
            created_at=datetime.utcnow(),
        )
        self.db.add(watcher)
        self.db.commit()
        with (
            patch.object(deal_engine, "resolve_store_ids", return_value=["etsy"]),
            patch.object(deal_engine, "resolve_country", return_value="US"),
            patch.object(deal_engine.etsy_api, "is_configured", return_value=True),
            patch.object(deal_engine.etsy_api, "search_listings", return_value=ITEMS) as search,
        ):
            deals, _ = deal_engine.scan_watcher(self.db, watcher)
        self.deals = deals
        titles = sorted(deal.title for deal in deals if not deal.is_empty)
        return titles, search.call_args.kwargs["max_price"]

    def test_both_needed(self) -> None:
        self.assertEqual(self._scan(either=False), (["both"], 150))

    def test_either_is_enough_and_stores_are_not_capped(self) -> None:
        self.assertEqual(self._scan(either=True), (["both", "cheap", "discounted"], None))

    def test_a_limit_that_is_not_set_does_not_match_everything(self) -> None:
        self.assertEqual(self._scan(either=True, max_price=None), (["both", "discounted"], None))
        self.assertEqual(self._scan(either=True, min_off=0), (["both", "cheap"], 150))

    def test_reason_when_nothing_matches(self) -> None:
        self._scan(either=True, max_price=50, min_off=70)
        self.assertIn("none met min 70% off or max $50", self.deals[0].empty_reason)

    def test_saving_keeps_the_choice_when_it_is_not_sent(self) -> None:
        made = create_watcher(WatcherIn(query="lamp", matchEither=True), self.db, "u1")
        self.assertTrue(made["matchEither"])
        kept = update_watcher(made["id"], WatcherIn(query="desk lamp"), self.db, "u1")
        self.assertTrue(kept["matchEither"])
        off = update_watcher(made["id"], WatcherIn(query="lamp", matchEither=False), self.db, "u1")
        self.assertFalse(off["matchEither"])


if __name__ == "__main__":
    unittest.main()
