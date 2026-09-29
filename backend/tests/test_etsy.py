import unittest
from unittest.mock import patch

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

    def test_listing_image_reads_batch_image_urls(self) -> None:
        listing = {
            "images": [
                {
                    "url_fullxfull": "https://i.etsystatic.com/example_full.jpg",
                    "url_570xN": "https://i.etsystatic.com/example_570.jpg",
                }
            ]
        }
        self.assertEqual(
            etsy_api._listing_image(listing),
            "https://i.etsystatic.com/example_full.jpg",
        )

    @patch("app.services.etsy.httpx.get")
    def test_search_listings_fetches_images_via_batch(self, mock_get) -> None:
        class FakeResponse:
            def __init__(self, payload: dict) -> None:
                self._payload = payload

            def raise_for_status(self) -> None:
                return None

            def json(self) -> dict:
                return self._payload

        mock_get.side_effect = [
            FakeResponse({"results": [{"listing_id": 42, "title": "Mug", "price": {"amount": 1200, "divisor": 100}}]}),
            FakeResponse(
                {
                    "results": [
                        {
                            "listing_id": 42,
                            "images": [
                                {
                                    "url_fullxfull": "https://i.etsystatic.com/mug_full.jpg",
                                    "url_570xN": "https://i.etsystatic.com/mug_570.jpg",
                                }
                            ],
                        }
                    ]
                }
            ),
        ]

        with patch.object(etsy_api, "is_configured", return_value=True):
            with patch.object(etsy_api, "_api_key_header", return_value={"x-api-key": "k:s"}):
                results = etsy_api.search_listings("mug", "US", limit=1)

        self.assertEqual(len(results), 1)
        self.assertEqual(results[0]["imageUrl"], "https://i.etsystatic.com/mug_full.jpg")
        self.assertEqual(mock_get.call_count, 2)
        batch_call = mock_get.call_args_list[1]
        self.assertIn("/listings/batch", batch_call.args[0])
        self.assertEqual(batch_call.kwargs["params"]["includes"], "Images")


if __name__ == "__main__":
    unittest.main()
