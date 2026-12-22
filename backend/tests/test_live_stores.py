import unittest
from unittest.mock import patch

from app.models import Store
from app.services import live_stores


def _store(store_id: str) -> Store:
    return Store(
        id=store_id,
        name=store_id,
        domain=f"{store_id}.com",
        category="Test",
        departments="",
        url=f"https://www.{store_id}.com",
        region="US",
        countries="*",
        scope="global",
    )


class LiveStoresTest(unittest.TestCase):
    def test_has_live_adapter_for_connected_stores(self) -> None:
        self.assertTrue(live_stores.has_live_adapter(_store("ebay")))
        self.assertTrue(live_stores.has_live_adapter(_store("etsy")))
        self.assertTrue(live_stores.has_live_adapter(_store("walmart-us")))
        self.assertTrue(live_stores.has_live_adapter(_store("bestbuy-us")))
        self.assertFalse(live_stores.has_live_adapter(_store("amazon-us")))

    @patch("app.services.live_stores.google_api.is_configured", return_value=False)
    @patch("app.services.live_stores.bestbuy_api.is_configured", return_value=True)
    @patch("app.services.live_stores.walmart_api.is_configured", return_value=False)
    @patch("app.services.live_stores.ebay_api.is_configured", return_value=True)
    @patch("app.services.live_stores.etsy_api.is_configured", return_value=False)
    def test_configured_live_store_ids(self, _etsy, _ebay, _walmart, _bestbuy, _google) -> None:
        self.assertEqual(live_stores.configured_live_store_ids(), ["ebay", "bestbuy-us"])


if __name__ == "__main__":
    unittest.main()
