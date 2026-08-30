from __future__ import annotations

import os
from pathlib import Path
from typing import Any

import httpx
from dotenv import load_dotenv

from app.services.query_match import ebay_search_query

_ENV_PATH = Path(__file__).resolve().parent.parent.parent / ".env"
_dotenv_mtime: float | None = None
_API_BASE = "https://openapi.etsy.com/v3/application"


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


def _credentials() -> tuple[str, str]:
    _ensure_env()
    key = os.getenv("ETSY_KEYSTRING", "").strip()
    secret = os.getenv("ETSY_SHARED_SECRET", "").strip()
    return key, secret


def is_configured() -> bool:
    key, secret = _credentials()
    return bool(key and secret)


def status() -> dict[str, Any]:
    return {
        "configured": is_configured(),
        "host": "openapi.etsy.com",
    }


def _api_key_header() -> dict[str, str]:
    key, secret = _credentials()
    if not key or not secret:
        raise RuntimeError("Etsy API keys are missing")
    return {"x-api-key": f"{key}:{secret}"}


def _money(price_obj: dict[str, Any] | None) -> float:
    if not price_obj:
        return 0.0
    try:
        amount = float(price_obj.get("amount") or 0)
        divisor = float(price_obj.get("divisor") or 100)
    except (TypeError, ValueError):
        return 0.0
    if divisor <= 0:
        return 0.0
    return round(amount / divisor, 2)


def _listing_image(listing: dict[str, Any]) -> str:
    for image in listing.get("images") or []:
        if not isinstance(image, dict):
            continue
        for key in ("url_fullxfull", "url_570xN", "url_170x135"):
            url = str(image.get(key) or "").strip()
            if url:
                return url
    return ""


def _listing_url(listing: dict[str, Any]) -> str:
    url = str(listing.get("url") or "").strip()
    if url:
        return url
    listing_id = listing.get("listing_id")
    if listing_id:
        return f"https://www.etsy.com/listing/{listing_id}"
    return ""


def _extra_images(listing: dict[str, Any], primary: str) -> list[str]:
    seen = {primary} if primary else set()
    urls: list[str] = []
    for image in listing.get("images") or []:
        if not isinstance(image, dict):
            continue
        url = str(image.get("url_fullxfull") or image.get("url_570xN") or "").strip()
        if not url or url in seen:
            continue
        seen.add(url)
        urls.append(url)
        if len(urls) >= 8:
            break
    return urls


def _ssl_verify() -> bool:
    _ensure_env()
    raw = os.getenv("ETSY_SSL_VERIFY", "true").strip().lower()
    return raw not in {"0", "false", "no"}


def search_listings(
    query: str,
    country: str,
    limit: int = 25,
    match_mode: str | None = None,
    max_price: float | None = None,
) -> list[dict[str, Any]] | None:
    """Return live Etsy listings, or None if keys are not configured."""
    del country  # Etsy search is worldwide; shipping varies by seller.
    if not is_configured():
        return None
    params: dict[str, str | int | float] = {
        "keywords": ebay_search_query(query, match_mode),
        "limit": min(max(limit, 1), 100),
        "sort_on": "score",
        "includes": "Images",
    }
    if max_price is not None and max_price > 0:
        params["max_price"] = max_price
    response = httpx.get(
        f"{_API_BASE}/listings/active",
        params=params,
        headers=_api_key_header(),
        timeout=20,
        verify=_ssl_verify(),
    )
    response.raise_for_status()
    mapped: list[dict[str, Any]] = []
    for listing in response.json().get("results") or []:
        if not isinstance(listing, dict):
            continue
        current = _money(listing.get("price"))
        original = _money(listing.get("original_price")) or current
        if original < current:
            original = current
        discount = 0.0 if original <= 0 else round((1 - current / original) * 100, 1)
        image = _listing_image(listing)
        mapped.append(
            {
                "title": str(listing.get("title") or query).strip(),
                "url": _listing_url(listing),
                "imageUrl": image,
                "currentPrice": current,
                "originalPrice": original,
                "discountPercent": discount,
                "condition": "",
                "shippingLabel": "",
                "bestOffer": False,
                "extraImageUrls": _extra_images(listing, image),
            }
        )
    return mapped
