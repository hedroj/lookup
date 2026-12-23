import unittest
from datetime import datetime, timedelta
from unittest.mock import patch

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.db import Base
from app.models import AppNotification, Deal, KnownDeal, Store, Watcher
from app.routers.watchers import delete_watcher
from app.services import deal_engine
from app.services.deal_alerts import deal_key


def _item(number: int, price: float, original: float = 200) -> dict:
    return {
        "title": f"Lamp {number}",
        # The part after "?" is different in every search.
        "url": f"https://www.etsy.com/listing/{number}/lamp?ref={datetime.utcnow().timestamp()}",
        "imageUrl": "", "currentPrice": price, "originalPrice": original,
        "discountPercent": round((1 - price / original) * 100, 1),
    }


class DealAlertsTest(unittest.TestCase):
    def setUp(self) -> None:
        engine = create_engine("sqlite://")
        Base.metadata.create_all(engine)
        # Same settings as the real app.
        self.db = sessionmaker(bind=engine, autoflush=False)()
        self.addCleanup(engine.dispose)
        self.addCleanup(self.db.close)
        self.db.add(Store(
            id="etsy", name="Etsy", domain="etsy.com", category="Test", departments="",
            url="https://www.etsy.com", region="US", countries="*", scope="global",
        ))
        self.watcher = Watcher(
            id="w1", user_id="u1", query="lamp", match_mode="anyKeyword", max_price=None,
            min_discount_percent=10, store_ids="", active=True, created_at=datetime.utcnow(),
        )
        self.db.add(self.watcher)
        self.db.commit()

    def _scan(self, *items: dict, fails: bool = False) -> int:
        search = {"side_effect": RuntimeError("down")} if fails else {"return_value": list(items)}
        with (
            patch.object(deal_engine, "resolve_store_ids", return_value=["etsy"]),
            patch.object(deal_engine, "resolve_country", return_value="US"),
            patch.object(deal_engine.etsy_api, "is_configured", return_value=True),
            patch.object(deal_engine.etsy_api, "search_listings", **search),
        ):
            return deal_engine.scan_watcher(self.db, self.watcher)[1]

    def _alerts(self) -> list[AppNotification]:
        return self.db.query(AppNotification).order_by(AppNotification.created_at).all()

    def test_same_deals_alert_once_and_the_alert_still_opens(self) -> None:
        self.assertEqual(self._scan(_item(1, 100), _item(2, 150)), 1)
        alert = self._alerts()[0]
        self.assertEqual(alert.title, "New deal: Lamp 1")
        self.assertEqual(alert.body, "50% off at Etsy — $100.00 (was $200.00) · 1 more new deal")
        alert.read = True
        self.db.commit()

        self.assertEqual(self._scan(_item(1, 100), _item(2, 150)), 0)
        self.assertEqual(self._scan(_item(2, 150), _item(1, 100)), 0)
        alert = self._alerts()[0]
        self.assertTrue(alert.read)
        self.assertEqual(self.db.get(Deal, alert.deal_id).title, "Lamp 1")
        self.assertEqual(self.db.query(Deal).count(), 2)

    def test_a_worse_but_new_deal_alerts(self) -> None:
        self._scan(_item(1, 100))
        self.assertEqual(self._scan(_item(1, 100), _item(2, 170)), 1)
        self.assertEqual([a.title for a in self._alerts()], ["New deal: Lamp 1", "New deal: Lamp 2"])

    def test_price_drop_replaces_the_earlier_alert(self) -> None:
        self._scan(_item(1, 100))
        self.assertEqual(self._scan(_item(1, 99.5)), 0)  # Under 1%.
        self.assertEqual(self._scan(_item(1, 120)), 0)
        self.assertEqual(self._scan(_item(1, 90)), 1)
        alert = self._alerts()
        self.assertEqual([a.title for a in alert], ["Price drop: Lamp 1"])
        self.assertEqual(alert[0].body, "$90.00 at Etsy, down from $100.00")
        self.assertEqual(self._scan(_item(1, 90)), 0)

    def test_small_drops_add_up(self) -> None:
        self._scan(_item(1, 100))
        self.assertEqual(self._scan(_item(1, 99.4)), 0)
        self.assertEqual(self._scan(_item(1, 98.8)), 1)

    def test_a_store_outage_keeps_alerts_and_does_not_repeat_them(self) -> None:
        self._scan(_item(1, 100))
        self.assertEqual(self._scan(fails=True), 0)
        self.assertEqual(len(self._alerts()), 1)
        self.assertEqual(self._scan(_item(1, 100)), 0)
        self.assertIsNotNone(self.db.get(Deal, self._alerts()[0].deal_id))

    def test_a_deal_back_after_a_week_is_new_again(self) -> None:
        self._scan(_item(1, 100))
        self.db.query(KnownDeal).update({"last_seen_at": datetime.utcnow() - timedelta(days=8)})
        self.db.commit()
        self.assertEqual(self._scan(_item(1, 100)), 1)
        self.assertEqual(len(self._alerts()), 1)

    def test_results_from_before_the_update_do_not_alert(self) -> None:
        self._scan(_item(1, 100))
        self.db.query(KnownDeal).delete()
        self.db.query(AppNotification).update({"deal_key": ""})
        self.db.commit()
        self.assertEqual(self._scan(_item(1, 100)), 0)
        self.assertIsNotNone(self.db.get(Deal, self._alerts()[0].deal_id))

    def test_month_old_alerts_are_removed(self) -> None:
        self._scan(_item(1, 100))
        self._alerts()[0].created_at = datetime.utcnow() - timedelta(days=31)
        self.db.commit()
        self._scan(_item(1, 100))
        self.assertEqual(self._alerts(), [])

    def test_deleting_a_watcher_removes_everything(self) -> None:
        self._scan(_item(1, 100))
        self._scan()
        delete_watcher("w1", self.db, "u1")
        for model in (AppNotification, KnownDeal, Deal, Watcher):
            self.assertEqual(self.db.query(model).count(), 0)

    def test_keys(self) -> None:
        def key(url: str, store: str = "ebay", title: str = "TV", seller: str = "") -> str:
            return deal_key(Deal(store_id=store, url=url, title=title, seller_name=seller))

        self.assertEqual(key("https://www.ebay.com/itm/12?hash=a"), key("https://www.ebay.com/itm/12?hash=b"))
        self.assertNotEqual(key("https://www.ebay.com/itm/12?var=5"), key("https://www.ebay.com/itm/12?var=6"))
        google = "https://www.google.com/search?ibp=oshop&prds="
        self.assertEqual(
            key(google + "1", "google-shopping", "TV", "Best Buy"),
            key(google + "2", "google-shopping", "TV ", "Best Buy"),
        )
        self.assertNotEqual(
            key(google, "google-shopping", "TV", "Best Buy"),
            key(google, "google-shopping", "TV", "Walmart"),
        )


if __name__ == "__main__":
    unittest.main()
