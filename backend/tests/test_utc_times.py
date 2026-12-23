import json
import unittest
from datetime import datetime

from app.schemas import DealOut, NotificationOut, WatcherOut

STORED = datetime(2026, 12, 23, 16, 52, 56)  # UTC without a zone, as in the database
SENT = "2026-12-23T16:52:56Z"


class UtcTimesTest(unittest.TestCase):
    def test_times_are_sent_as_utc(self) -> None:
        deal = DealOut(
            id="d1", watcherId="w1", watcherQuery="lamp", storeId="etsy", storeName="Etsy",
            storeDomain="etsy.com", title="Lamp", url="", imageUrl="", currentPrice=10,
            originalPrice=20, discountPercent=50, score=1, isBest=True, foundAt=STORED,
        )
        alert = NotificationOut(
            id="n1", watcherId="w1", dealId="d1", title="", body="", read=False,
            createdAt=STORED, deal=deal,
        )
        sent = json.loads(alert.model_dump_json())
        self.assertEqual(sent["createdAt"], SENT)
        self.assertEqual(sent["deal"]["foundAt"], SENT)

    def test_watcher_times(self) -> None:
        watcher = dict(
            id="w1", query="lamp", maxPrice=None, minDiscountPercent=0, storeIds=[],
            active=True, createdAt=STORED,
        )
        sent = json.loads(WatcherOut(**watcher, lastScannedAt=STORED).model_dump_json())
        self.assertEqual((sent["createdAt"], sent["lastScannedAt"]), (SENT, SENT))
        self.assertIsNone(WatcherOut(**watcher, lastScannedAt=None).lastScannedAt)


if __name__ == "__main__":
    unittest.main()
