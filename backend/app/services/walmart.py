from __future__ import annotations

import base64
import os
import time
import uuid
from pathlib import Path
from typing import Any

import httpx
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding
from dotenv import load_dotenv

from app.services.query_match import ebay_search_query

_ENV_PATH = Path(__file__).resolve().parent.parent.parent / ".env"
_dotenv_mtime: float | None = None
_SEARCH_URL = "https://developer.api.walmart.com/api-proxy/service/affil/product/v2/search"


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


def _consumer_id() -> str:
    _ensure_env()
    return os.getenv("WALMART_CONSUMER_ID", "").strip()


def _publisher_id() -> str:
    _ensure_env()
    return os.getenv("WALMART_PUBLISHER_ID", "").strip()


def _key_version() -> str:
    _ensure_env()
    return os.getenv("WALMART_KEY_VERSION", "1").strip() or "1"


def _private_key_passphrase() -> str:
    _ensure_env()
    return os.getenv("WALMART_PRIVATE_KEY_PASSPHRASE", "").strip()


def _private_key_pem() -> str:
    _ensure_env()
    inline = os.getenv("WALMART_PRIVATE_KEY", "").strip()
    if inline:
        return inline.replace("\\n", "\n")
    key_path = os.getenv("WALMART_PRIVATE_KEY_PATH", "").strip()
    if key_path:
        return Path(key_path).read_text(encoding="utf-8")
    return ""


def is_configured() -> bool:
    return bool(_consumer_id() and _private_key_pem())


def status() -> dict[str, Any]:
    return {
        "configured": is_configured(),
        "host": "developer.api.walmart.com",
        "publisherIdSet": bool(_publisher_id()),
    }


def _ssl_verify() -> bool:
    _ensure_env()
    raw = os.getenv("WALMART_SSL_VERIFY", "true").strip().lower()
    return raw not in {"0", "false", "no"}


def _auth_headers() -> dict[str, str]:
    consumer_id = _consumer_id()
    private_key_pem = _private_key_pem()
    if not consumer_id or not private_key_pem:
        raise RuntimeError("Walmart API credentials are missing")

    timestamp = str(int(time.time() * 1000))
    key_version = _key_version()
    canonical = f"{consumer_id}\n{timestamp}\n{key_version}\n"
    passphrase = _private_key_passphrase()
    private_key = serialization.load_pem_private_key(
        private_key_pem.encode(),
        password=passphrase.encode() if passphrase else None,
    )
    signature = private_key.sign(
        canonical.encode(),
        padding.PKCS1v15(),
        hashes.SHA256(),
    )
    return {
        "WM_CONSUMER.ID": consumer_id,
        "WM_CONSUMER.INTIMESTAMP": timestamp,
        "WM_SEC.KEY_VERSION": key_version,
        "WM_SEC.AUTH_SIGNATURE": base64.b64encode(signature).decode(),
        "WM_QOS.CORRELATION_ID": str(uuid.uuid4()),
        "Accept": "application/json",
    }


def _price(value: Any) -> float:
    try:
        return round(float(value), 2)
    except (TypeError, ValueError):
        return 0.0


def _item_image(item: dict[str, Any]) -> str:
    for key in ("largeImage", "mediumImage", "thumbnailImage"):
        url = str(item.get(key) or "").strip()
        if url:
            return url
    for entity in item.get("imageEntities") or []:
        if not isinstance(entity, dict):
            continue
        for key in ("largeImage", "mediumImage", "thumbnailImage"):
            url = str(entity.get(key) or "").strip()
            if url:
                return url
    return ""


def _extra_images(item: dict[str, Any], primary: str) -> list[str]:
    seen = {primary} if primary else set()
    urls: list[str] = []
    for entity in item.get("imageEntities") or []:
        if not isinstance(entity, dict):
            continue
        url = str(entity.get("largeImage") or entity.get("mediumImage") or "").strip()
        if not url or url in seen:
            continue
        seen.add(url)
        urls.append(url)
        if len(urls) >= 8:
            break
    return urls


def _item_url(item: dict[str, Any]) -> str:
    tracking = str(item.get("productTrackingUrl") or "").strip()
    publisher_id = _publisher_id()
    if tracking and publisher_id:
        return tracking.replace("|PUBID|", publisher_id)
    item_id = item.get("itemId")
    if item_id:
        return f"https://www.walmart.com/ip/{item_id}"
    return ""


def _shipping_label(item: dict[str, Any], country: str) -> str:
    if country.upper() != "US":
        return "US store"
    if item.get("freeShippingOver35Dollars"):
        return "Free shipping $35+"
    rate = _price(item.get("standardShipRate"))
    if rate <= 0:
        return "Shipping varies"
    return f"${rate:.2f} shipping"


def search_listings(
    query: str,
    country: str,
    limit: int = 25,
    match_mode: str | None = None,
    max_price: float | None = None,
) -> list[dict[str, Any]] | None:
    """Return live Walmart US listings, or None if keys are not configured."""
    del max_price  # deal_engine applies watcher max price after search.
    if not is_configured():
        return None

    params: dict[str, str | int] = {
        "query": ebay_search_query(query, match_mode),
        "numItems": min(max(limit, 1), 25),
        "responseGroup": "full",
    }
    publisher_id = _publisher_id()
    if publisher_id:
        params["publisherId"] = publisher_id

    response = httpx.get(
        _SEARCH_URL,
        params=params,
        headers=_auth_headers(),
        timeout=20,
        verify=_ssl_verify(),
    )
    response.raise_for_status()

    mapped: list[dict[str, Any]] = []
    for item in response.json().get("items") or []:
        if not isinstance(item, dict):
            continue
        current = _price(item.get("salePrice"))
        original = _price(item.get("msrp")) or current
        if original < current:
            original = current
        discount = 0.0 if original <= 0 else round((1 - current / original) * 100, 1)
        image = _item_image(item)
        mapped.append(
            {
                "title": str(item.get("name") or query).strip(),
                "url": _item_url(item),
                "imageUrl": image,
                "currentPrice": current,
                "originalPrice": original,
                "discountPercent": discount,
                "condition": "New",
                "shippingLabel": _shipping_label(item, country),
                "bestOffer": False,
                "extraImageUrls": _extra_images(item, image),
            }
        )
    return mapped
