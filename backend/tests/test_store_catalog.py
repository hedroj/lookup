import unittest
from unittest.mock import MagicMock, patch

from app.models import Store
from app.services import store_catalog


def _store(store_id: str, countries: str = "*", scope: str = "global") -> Store:
    return Store(
        id=store_id,
        name=store_id,
        domain=f"{store_id}.com",
        category="Test",
        departments="",
        url=f"https://www.{store_id}.com",
        region="US",
        countries=countries,
        scope=scope,
    )


class CatalogForCountryTest(unittest.TestCase):
    def _db(self, stores: list[Store]) -> MagicMock:
        db = MagicMock()
        db.query.return_value.all.return_value = stores
        return db

    @patch("app.services.store_catalog.configured_live_store_ids", return_value=["ebay", "etsy"])
    def test_hides_stores_without_a_live_api(self, _live) -> None:
        db = self._db([_store("ebay"), _store("etsy"), _store("amazon-us")])
        ids = [store.id for store in store_catalog.catalog_for_country(db, "CA")]
        self.assertEqual(ids, ["ebay", "etsy"])

    @patch(
        "app.services.store_catalog.configured_live_store_ids",
        return_value=["ebay", "bestbuy-us"],
    )
    def test_live_store_still_respects_country(self, _live) -> None:
        db = self._db(
            [
                _store("ebay"),
                _store("bestbuy-us", countries="US,CA", scope="local"),
            ]
        )
        ca_ids = [store.id for store in store_catalog.catalog_for_country(db, "CA")]
        gb_ids = [store.id for store in store_catalog.catalog_for_country(db, "GB")]
        self.assertEqual(ca_ids, ["ebay", "bestbuy-us"])
        self.assertEqual(gb_ids, ["ebay"])


if __name__ == "__main__":
    unittest.main()
