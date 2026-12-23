from __future__ import annotations

import os
import re
from pathlib import Path
from typing import Any

import httpx
from dotenv import load_dotenv

_ENV_PATH = Path(__file__).resolve().parent.parent.parent / ".env"
_dotenv_mtime: float | None = None
_API_BASE = "https://api.bestbuy.com/v1"
_SHOW_FIELDS = ",".join(
    [
        "sku",
        "name",
        "salePrice",
        "regularPrice",
        "url",
        "image",
        "largeImage",
        "largeFrontImage",
        "alternateViewsImage",
        "angleImage",
        "backViewImage",
        "thumbnailImage",
        "freeShipping",
        "shippingCost",
        "condition",
    ]
)


class SearchFailed(Exception):
    """A search did not work. The message never contains the API key or URL."""


def _ensure_env() -> None:
    global _dotenv_mtime
    try:
        mtime = _ENV_PATH.stat().st_mtime
    except OSError:
        mtime = None
    if mtime == _dotenv_mtime:
        return
    load_dotenv(_ENV_PATH, override=True)
    _dotenv_mtime = mtime


_ensure_env()


def _api_key() -> str:
    _ensure_env()
    return os.getenv("BESTBUY_API_KEY", "").strip()


def is_configured() -> bool:
    return bool(_api_key())


def status() -> dict[str, Any]:
    return {
        "configured": is_configured(),
        "host": "api.bestbuy.com",
    }


def _ssl_verify() -> bool:
    _ensure_env()
    raw = os.getenv("BESTBUY_SSL_VERIFY", "true").strip().lower()
    return raw not in {"0", "false", "no"}


def _search_limit() -> int:
    _ensure_env()
    try:
        value = int(os.getenv("BESTBUY_SEARCH_LIMIT", "50"))
    except ValueError:
        value = 50
    return min(max(value, 1), 100)


def search_expression(query: str) -> str:
    """Best Buy keyword search: every word must match (`search=a&search=b`).

    Only letters and digits are kept; other characters break the path syntax.
    """
    words = re.findall(r"[A-Za-z0-9]+", query or "")
    return "&".join(f"search={word}" for word in words)


def _price(value: Any) -> float:
    try:
        return round(float(value), 2)
    except (TypeError, ValueError):
        return 0.0


def _product_image(product: dict[str, Any]) -> str:
    for key in ("largeFrontImage", "largeImage", "image", "thumbnailImage"):
        url = str(product.get(key) or "").strip()
        if url:
            return url
    return ""


def _extra_images(product: dict[str, Any], primary: str) -> list[str]:
    seen = {primary} if primary else set()
    urls: list[str] = []
    for key in ("largeImage", "image", "alternateViewsImage", "angleImage", "backViewImage"):
        url = str(product.get(key) or "").strip()
        if not url or url in seen:
            continue
        seen.add(url)
        urls.append(url)
    return urls


def _shipping_label(product: dict[str, Any], country: str) -> str:
    if country.upper() != "US":
        return "US store"
    if product.get("freeShipping"):
        return "Free shipping"
    cost = _price(product.get("shippingCost"))
    if cost > 0:
        return f"${cost:.2f} shipping"
    return ""


def _get(url: str, params: dict[str, Any]) -> httpx.Response:
    """GET whose errors are safe to log.

    Best Buy takes the API key in the URL and httpx puts the URL in its error
    messages, so those errors are replaced, not chained (`from None`).
    """
    try:
        response = httpx.get(url, params=params, timeout=20, verify=_ssl_verify())
        response.raise_for_status()
    except httpx.HTTPStatusError as exc:
        problem = f"Best Buy returned HTTP {exc.response.status_code}"
    except (httpx.HTTPError, httpx.InvalidURL) as exc:
        problem = f"Best Buy request failed ({type(exc).__name__})"
    else:
        return response
    raise SearchFailed(problem) from None


def search_listings(
    query: str,
    country: str,
    limit: int | None = None,
    match_mode: str | None = None,
    max_price: float | None = None,
    min_price: float | None = None,
) -> list[dict[str, Any]] | None:
    """Return live Best Buy US products, or None if the API key is not configured."""
    del match_mode  # Search always ANDs words; deal_engine filters full-sentence titles.
    if not is_configured():
        return None
    expression = search_expression(query)
    if not expression:
        return []
    if max_price is not None and max_price > 0:
        expression += f"&salePrice<={max_price:.2f}"
    if min_price:
        expression += f"&salePrice>={min_price:.2f}"

    response = _get(
        f"{_API_BASE}/products({expression})",
        params={
            "apiKey": _api_key(),
            "format": "json",
            "show": _SHOW_FIELDS,
            "pageSize": min(max(limit or _search_limit(), 1), 100),
        },
    )

    mapped: list[dict[str, Any]] = []
    for product in response.json().get("products") or []:
        if not isinstance(product, dict):
            continue
        current = _price(product.get("salePrice"))
        original = _price(product.get("regularPrice")) or current
        if original < current:
            original = current
        discount = 0.0 if original <= 0 else round((1 - current / original) * 100, 1)
        image = _product_image(product)
        mapped.append(
            {
                "title": str(product.get("name") or query).strip(),
                "url": str(product.get("url") or "").strip(),
                "imageUrl": image,
                "currentPrice": current,
                "originalPrice": original,
                "discountPercent": discount,
                "condition": str(product.get("condition") or "").strip(),
                "shippingLabel": _shipping_label(product, country),
                "bestOffer": False,
                "extraImageUrls": _extra_images(product, image),
            }
        )
    return mapped
