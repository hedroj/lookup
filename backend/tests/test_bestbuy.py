import traceback
import unittest
from unittest.mock import patch

import httpx

from app.services import bestbuy as bestbuy_api


class BestBuyHelpersTest(unittest.TestCase):
    def test_search_expression_ands_words_and_drops_symbols(self) -> None:
        self.assertEqual(
            bestbuy_api.search_expression('GE 30" electric range!'),
            "search=GE&search=30&search=electric&search=range",
        )

    def test_search_expression_empty_for_symbols_only(self) -> None:
        self.assertEqual(bestbuy_api.search_expression("!!"), "")

    def test_shipping_label_marks_us_store_outside_us(self) -> None:
        self.assertEqual(bestbuy_api._shipping_label({"freeShipping": True}, "CA"), "US store")
        self.assertEqual(bestbuy_api._shipping_label({"freeShipping": True}, "US"), "Free shipping")

    @patch("app.services.bestbuy.httpx.get")
    def test_search_listings_maps_sale_and_regular_price(self, mock_get) -> None:
        class FakeResponse:
            def raise_for_status(self) -> None:
                return None

            def json(self) -> dict:
                return {
                    "products": [
                        {
                            "sku": 6501234,
                            "name": "Samsung Electric Range",
                            "salePrice": 899.99,
                            "regularPrice": 1199.99,
                            "url": "https://www.bestbuy.com/site/6501234.p",
                            "largeFrontImage": "https://pisces.bbystatic.com/front.jpg",
                            "largeImage": "https://pisces.bbystatic.com/large.jpg",
                            "condition": "New",
                            "freeShipping": True,
                        }
                    ]
                }

        mock_get.return_value = FakeResponse()

        with patch.object(bestbuy_api, "_api_key", return_value="key"):
            results = bestbuy_api.search_listings("electric range", "US", max_price=1000)

        self.assertEqual(len(results), 1)
        item = results[0]
        self.assertEqual(item["currentPrice"], 899.99)
        self.assertEqual(item["originalPrice"], 1199.99)
        self.assertEqual(item["discountPercent"], 25.0)
        self.assertEqual(item["imageUrl"], "https://pisces.bbystatic.com/front.jpg")
        self.assertEqual(item["extraImageUrls"], ["https://pisces.bbystatic.com/large.jpg"])
        self.assertEqual(item["shippingLabel"], "Free shipping")
        called_url = mock_get.call_args.args[0]
        self.assertIn("products(search=electric&search=range&salePrice<=1000.00)", called_url)

    def test_search_listings_returns_none_without_key(self) -> None:
        with patch.object(bestbuy_api, "_api_key", return_value=""):
            self.assertIsNone(bestbuy_api.search_listings("tv", "US"))

    def _failure_text(self, **mock_get) -> str:
        """Everything a log could show for a failed search, traceback included."""
        with (
            patch.object(bestbuy_api, "_api_key", return_value="secret-key"),
            patch("app.services.bestbuy.httpx.get", **mock_get),
            self.assertRaises(bestbuy_api.SearchFailed) as caught,
        ):
            bestbuy_api.search_listings("tv", "US")
        exc = caught.exception
        self.assertIsNone(exc.__context__)
        return "".join(traceback.format_exception(exc)) + repr(exc)

    def test_http_error_does_not_reveal_the_key(self) -> None:
        request = httpx.Request("GET", "https://api.bestbuy.com/v1/products?apiKey=secret-key")
        response = httpx.Response(403, request=request)
        with self.assertRaisesRegex(httpx.HTTPStatusError, "secret-key"):
            response.raise_for_status()  # httpx itself does reveal it

        text = self._failure_text(return_value=response)

        self.assertIn("HTTP 403", text)
        self.assertNotIn("secret-key", text)

    def test_connection_error_does_not_reveal_the_key(self) -> None:
        error = httpx.ConnectError("failed: https://api.bestbuy.com/?apiKey=secret-key")

        text = self._failure_text(side_effect=error)

        self.assertIn("ConnectError", text)
        self.assertNotIn("secret-key", text)


if __name__ == "__main__":
    unittest.main()
