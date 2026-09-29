import unittest
from unittest.mock import patch

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa

from app.services import walmart as walmart_api


class WalmartHelpersTest(unittest.TestCase):
    def test_item_image_prefers_large_image(self) -> None:
        item = {
            "thumbnailImage": "https://example.com/thumb.jpg",
            "largeImage": "https://example.com/large.jpg",
        }
        self.assertEqual(walmart_api._item_image(item), "https://example.com/large.jpg")

    def test_item_url_builds_walmart_product_link(self) -> None:
        self.assertEqual(
            walmart_api._item_url({"itemId": 123456}),
            "https://www.walmart.com/ip/123456",
        )

    @patch("app.services.walmart.httpx.get")
    def test_search_listings_maps_sale_price_and_discount(self, mock_get) -> None:
        class FakeResponse:
            def raise_for_status(self) -> None:
                return None

            def json(self) -> dict:
                return {
                    "items": [
                        {
                            "itemId": 99,
                            "name": "Coffee Maker",
                            "salePrice": 80.0,
                            "msrp": 100.0,
                            "largeImage": "https://example.com/coffee.jpg",
                        }
                    ]
                }

        mock_get.return_value = FakeResponse()

        private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        pem = private_key.private_bytes(
            encoding=serialization.Encoding.PEM,
            format=serialization.PrivateFormat.PKCS8,
            encryption_algorithm=serialization.NoEncryption(),
        ).decode()

        with patch.object(walmart_api, "_consumer_id", return_value="consumer-1"):
            with patch.object(walmart_api, "_private_key_pem", return_value=pem):
                with patch.object(walmart_api, "is_configured", return_value=True):
                    results = walmart_api.search_listings("coffee maker", "US", limit=1)

        self.assertEqual(len(results), 1)
        self.assertEqual(results[0]["currentPrice"], 80.0)
        self.assertEqual(results[0]["originalPrice"], 100.0)
        self.assertEqual(results[0]["discountPercent"], 20.0)
        self.assertEqual(results[0]["imageUrl"], "https://example.com/coffee.jpg")


if __name__ == "__main__":
    unittest.main()
