import unittest

from app.services import etsy as etsy_api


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


if __name__ == "__main__":
    unittest.main()
