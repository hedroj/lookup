from __future__ import annotations

import hashlib
import html
import json
import os
import threading
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any

import httpx
from dotenv import load_dotenv
from sqlalchemy.orm import Session

from app.models import SearchCache
from app.services.query_match import ebay_search_query

_ENV_PATH = Path(__file__).resolve().parent.parent.parent / ".env"
_dotenv_mtime: float | None = None
_API_BASE = "https://openapi.etsy.com/v3/application"

# Etsy allows 5,000 requests a day, so searches are cached in the database.
# One search at a time, so parallel scans cannot repeat the same requests.
_search_lock = threading.Lock()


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


def _fetch_listing_images(listing_ids: list[Any]) -> dict[str, list[dict[str, Any]]]:
    """Etsy search results omit images; batch-fetch them by listing id."""
    ids = [str(listing_id) for listing_id in listing_ids if listing_id]
    if not ids:
        return {}

    headers = _api_key_header()
    images_by_id: dict[str, list[dict[str, Any]]] = {}
    for start in range(0, len(ids), 100):
        chunk = ids[start : start + 100]
        response = httpx.get(
            f"{_API_BASE}/listings/batch",
            params={"listing_ids": ",".join(chunk), "includes": "Images"},
            headers=headers,
            timeout=20,
            verify=_ssl_verify(),
        )
        response.raise_for_status()
        for listing in response.json().get("results") or []:
            if not isinstance(listing, dict):
                continue
            listing_id = str(listing.get("listing_id") or "")
            if listing_id:
                images_by_id[listing_id] = [
                    image for image in (listing.get("images") or []) if isinstance(image, dict)
                ]
    return images_by_id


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


def _refresh_after() -> timedelta:
    _ensure_env()
    try:
        minutes = int(os.getenv("ETSY_REFRESH_MINUTES", "15"))
    except ValueError:
        minutes = 15
    return timedelta(minutes=max(minutes, 1))


def search_listings(
    db: Session,
    query: str,
    country: str,
    limit: int = 25,
    match_mode: str | None = None,
    max_price: float | None = None,
    min_price: float | None = None,
) -> list[dict[str, Any]] | None:
    """Return live Etsy listings, or None if keys are not configured.

    Results are reused for ETSY_REFRESH_MINUTES. Failed searches are not cached.
    """
    del country  # Etsy search is worldwide; shipping varies by seller.
    if not is_configured():
        return None
    params: dict[str, str | int | float] = {
        "keywords": ebay_search_query(query, match_mode),
        "limit": min(max(limit, 1), 100),
        "sort_on": "score",
    }
    if max_price is not None and max_price > 0:
        params["max_price"] = max_price
    if min_price:
        params["min_price"] = min_price
    raw_key = json.dumps(params, sort_keys=True)
    key = "etsy-search:" + hashlib.sha256(raw_key.encode("utf-8")).hexdigest()

    with _search_lock:
        now = datetime.utcnow()
        cached = db.get(SearchCache, key, populate_existing=True)
        if (
            cached is None
            or cached.fetched_at is None
            or now - cached.fetched_at >= _refresh_after()
        ):
            rows = _fetch_listings(query, params)
            if cached is None:
                cached = SearchCache(key=key, failure="")
                db.add(cached)
            cached.items = json.dumps(rows)
            cached.fetched_at = now
            db.commit()
        found_at = cached.fetched_at
        return [{**row, "foundAt": found_at} for row in json.loads(cached.items)]


def _fetch_listings(query: str, params: dict[str, str | int | float]) -> list[dict[str, Any]]:
    response = httpx.get(
        f"{_API_BASE}/listings/active",
        params=params,
        headers=_api_key_header(),
        timeout=20,
        verify=_ssl_verify(),
    )
    response.raise_for_status()
    raw_listings = [
        listing for listing in (response.json().get("results") or []) if isinstance(listing, dict)
    ]
    images_by_id = _fetch_listing_images(
        [listing.get("listing_id") for listing in raw_listings],
    )
    mapped: list[dict[str, Any]] = []
    for listing in raw_listings:
        listing_id = str(listing.get("listing_id") or "")
        listing_with_images = {**listing, "images": images_by_id.get(listing_id, [])}
        current = _money(listing.get("price"))
        original = _money(listing.get("original_price")) or current
        if original < current:
            original = current
        discount = 0.0 if original <= 0 else round((1 - current / original) * 100, 1)
        image = _listing_image(listing_with_images)
        mapped.append(
            {
                # Etsy sends titles with HTML codes, such as &#39; for an apostrophe.
                "title": html.unescape(str(listing.get("title") or query)).strip(),
                "url": _listing_url(listing),
                "imageUrl": image,
                "currentPrice": current,
                "originalPrice": original,
                "discountPercent": discount,
                "condition": "",
                "shippingLabel": "",
                "bestOffer": False,
                "extraImageUrls": _extra_images(listing_with_images, image),
            }
        )
    return mapped
