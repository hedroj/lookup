import unittest

from app.services.ebay import _does_not_ship_to, _search_filter, _search_limit, _shipping_label


def _item(cost: str | None, cost_type: str = "FIXED") -> dict:
    option: dict = {"shippingCostType": cost_type}
    if cost is not None:
        option["shippingCost"] = {"value": cost, "currency": "USD"}
    return {"shippingOptions": [option]}


_RANGE_SHIP_TO = {
    "regionIncluded": [{"regionName": "United States", "regionType": "COUNTRY", "regionId": "US"}],
    "regionExcluded": [{"regionName": "Canada", "regionType": "COUNTRY", "regionId": "CA"}],
}


class EbayShippingTests(unittest.TestCase):
    def test_free_and_small_paid(self) -> None:
        self.assertEqual(_shipping_label(_item("0", "FREE"), 297), "Free shipping")
        self.assertEqual(_shipping_label(_item("9.99"), 297), "$9.99 shipping")
        self.assertEqual(_shipping_label(_item("40"), 297), "$40 shipping")

    def test_range_freight_is_not_shown_as_799(self) -> None:
        label = _shipping_label(_item("799.00"), 297)
        self.assertEqual(label, "Freight shipping")
        self.assertNotIn("799", label)

    def test_stored_799_chip_is_rewritten(self) -> None:
        from app.services.ebay import display_shipping_label

        self.assertEqual(display_shipping_label("$799.00 shipping", 297), "Freight shipping")

    def test_calculated_without_amount(self) -> None:
        self.assertEqual(_shipping_label(_item(None, "CALCULATED"), 50), "Calculated shipping")

    def test_item_does_not_ship_to_canada(self) -> None:
        self.assertTrue(_does_not_ship_to(_RANGE_SHIP_TO, "CA"))
        self.assertFalse(_does_not_ship_to(_RANGE_SHIP_TO, "US"))
        label = _shipping_label(_item("799.00"), 297, country="CA", ship_to=_RANGE_SHIP_TO)
        self.assertEqual(label, "Item does not ship to Canada")

    def test_search_asks_ebay_for_buyer_country(self) -> None:
        self.assertIn("deliveryCountry:CA", _search_filter("CA"))
        self.assertIn("buyingOptions:{FIXED_PRICE}", _search_filter("CA"))

    def test_search_limit_defaults_and_caps(self) -> None:
        self.assertEqual(_search_limit(10), 10)
        self.assertEqual(_search_limit(500), 200)
        self.assertGreaterEqual(_search_limit(), 50)


if __name__ == "__main__":
    unittest.main()
