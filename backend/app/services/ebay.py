from __future__ import annotations

import base64
import os
import re
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Any

import httpx
from dotenv import load_dotenv

from app.services.query_match import ebay_search_query

_ENV_PATH = Path(__file__).resolve().parent.parent.parent / ".env"
_dotenv_mtime: float | None = None
_token: str | None = None
_token_expires_at = 0.0


def _ensure_env() -> None:
    """Re-read backend/.env so EBAY_ENV changes apply without a stale process env."""
    global _dotenv_mtime, _token, _token_expires_at
    try:
        mtime = _ENV_PATH.stat().st_mtime
    except OSError:
        mtime = None
    if mtime == _dotenv_mtime:
        return
    load_dotenv(_ENV_PATH, override=True)
    _token = None
    _token_expires_at = 0.0
    _dotenv_mtime = mtime


_ensure_env()

_MARKETPLACES = {
    "US": "EBAY_US",
    "CA": "EBAY_CA",
    "GB": "EBAY_GB",
    "AU": "EBAY_AU",
    "DE": "EBAY_DE",
    "FR": "EBAY_FR",
    "IT": "EBAY_IT",
    "ES": "EBAY_ES",
    "IN": "EBAY_IN",
    "NL": "EBAY_NL",
    "IE": "EBAY_IE",
}

def ebay_env() -> str:
    _ensure_env()
    value = os.getenv("EBAY_ENV", "sandbox").strip().lower()
    return "production" if value == "production" else "sandbox"


def ebay_host() -> str:
    return "api.ebay.com" if ebay_env() == "production" else "api.sandbox.ebay.com"


def _credentials() -> tuple[str, str]:
    env = ebay_env()
    prefix = "EBAY_PRODUCTION" if env == "production" else "EBAY_SANDBOX"
    app_id = os.getenv(f"{prefix}_APP_ID", "").strip()
    cert_id = os.getenv(f"{prefix}_CERT_ID", "").strip()
    return app_id, cert_id


def is_configured() -> bool:
    app_id, cert_id = _credentials()
    return bool(app_id and cert_id)


def status() -> dict[str, Any]:
    return {
        "env": ebay_env(),
        "host": ebay_host(),
        "configured": is_configured(),
        "usingSandbox": ebay_env() == "sandbox",
    }


def _basic_auth(app_id: str, cert_id: str) -> str:
    raw = f"{app_id}:{cert_id}".encode()
    return base64.b64encode(raw).decode()


def _access_token() -> str:
    global _token, _token_expires_at
    now = time.time()
    if _token and now < _token_expires_at - 60:
        return _token
    app_id, cert_id = _credentials()
    if not app_id or not cert_id:
        raise RuntimeError("eBay keys are missing for the selected EBAY_ENV")
    url = f"https://{ebay_host()}/identity/v1/oauth2/token"
    response = httpx.post(
        url,
        headers={
            "Content-Type": "application/x-www-form-urlencoded",
            "Authorization": f"Basic {_basic_auth(app_id, cert_id)}",
        },
        data={
            "grant_type": "client_credentials",
            "scope": "https://api.ebay.com/oauth/api_scope",
        },
        timeout=20,
        verify=_ssl_verify(),
    )
    response.raise_for_status()
    payload = response.json()
    _token = str(payload["access_token"])
    _token_expires_at = now + float(payload.get("expires_in", 7200))
    return _token


def _ssl_verify() -> bool:
    _ensure_env()
    raw = os.getenv("EBAY_SSL_VERIFY", "true").strip().lower()
    return raw not in {"0", "false", "no"}


def marketplace_id(country: str) -> str:
    return _MARKETPLACES.get((country or "US").upper(), "EBAY_US")


def _upgrade_image(url: str) -> str:
    if "/s-l225." in url:
        return url.replace("/s-l225.", "/s-l500.")
    return url


def _listing_image(item: dict[str, Any]) -> str:
    url = str((item.get("image") or {}).get("imageUrl") or "")
    if not url:
        extras = item.get("additionalImages") or item.get("thumbnailImages") or []
        if extras:
            url = str((extras[0] or {}).get("imageUrl") or "")
    return _upgrade_image(url)


def _extra_images(item: dict[str, Any], primary: str) -> list[str]:
    seen = {primary}
    urls: list[str] = []
    for key in ("additionalImages", "thumbnailImages"):
        for image in item.get(key) or []:
            url = _upgrade_image(str((image or {}).get("imageUrl") or ""))
            if not url or url in seen:
                continue
            seen.add(url)
            urls.append(url)
            if len(urls) >= 8:
                return urls
    return urls


def _search_limit(requested: int | None = None) -> int:
    _ensure_env()
    if requested is not None:
        return max(1, min(int(requested), 200))
    raw = os.getenv("EBAY_SEARCH_LIMIT", "50").strip()
    try:
        return max(1, min(int(raw), 200))
    except ValueError:
        return 50


def _search_filter(country: str) -> str:
    code = (country or "US").upper()
    return f"buyingOptions:{{FIXED_PRICE}},deliveryCountry:{code}"


_COUNTRY_NAMES = {
    "US": "United States",
    "CA": "Canada",
    "GB": "United Kingdom",
    "AU": "Australia",
    "DE": "Germany",
    "FR": "France",
    "IN": "India",
    "JP": "Japan",
    "AE": "United Arab Emirates",
    "BR": "Brazil",
    "MX": "Mexico",
}


def _country_name(country: str) -> str:
    code = (country or "US").upper()
    return _COUNTRY_NAMES.get(code, code)


def _does_not_ship_to(locations: dict[str, Any] | None, country: str) -> bool:
    """True when Browse getItem shipToLocations blocks this shopper country."""
    if not locations:
        return False
    code = (country or "US").upper()
    for region in locations.get("regionExcluded") or []:
        region_id = str(region.get("regionId") or "").upper()
        region_type = str(region.get("regionType") or "").upper()
        if region_type == "COUNTRY" and region_id == code:
            return True
    included = locations.get("regionIncluded") or []
    include_ids = {
        str(region.get("regionId") or "").upper()
        for region in included
        if str(region.get("regionType") or "").upper() == "COUNTRY"
    }
    worldwide = any(
        str(region.get("regionId") or "").upper() in {"WORLDWIDE", "WORLD"}
        for region in included
    )
    return bool(include_ids) and not worldwide and code not in include_ids


def _ship_to_by_id(token: str, item_ids: list[str], *, limit: int = 50) -> dict[str, Any]:
    """item_summary omits ship-to rules; getItem includes them. Batch getItems is 403 on this keyset."""
    ids = [item_id for item_id in item_ids if item_id][:limit]
    if not ids:
        return {}

    def load(item_id: str) -> tuple[str, Any]:
        try:
            response = httpx.get(
                f"https://{ebay_host()}/buy/browse/v1/item/{item_id}",
                headers={
                    "Authorization": f"Bearer {token}",
                    "X-EBAY-C-MARKETPLACE-ID": "EBAY_US",
                },
                timeout=20,
                verify=_ssl_verify(),
            )
            if response.status_code != 200:
                return item_id, None
            return item_id, response.json().get("shipToLocations")
        except Exception:
            return item_id, None

    found: dict[str, Any] = {}
    with ThreadPoolExecutor(max_workers=6) as pool:
        for item_id, locations in pool.map(load, ids):
            if locations:
                found[item_id] = locations
    return found


def _shipping_label(
    item: dict[str, Any],
    item_price: float = 0.0,
    *,
    country: str = "US",
    ship_to: dict[str, Any] | None = None,
) -> str:
    """Human shipping chip, matching eBay's 'does not ship to {country}' note."""
    if _does_not_ship_to(ship_to, country):
        return f"Item does not ship to {_country_name(country)}"
    options = item.get("shippingOptions") or []
    if not options:
        return ""
    option = options[0] or {}
    cost_type = str(option.get("shippingCostType") or "").upper()
    cost = option.get("shippingCost") or {}
    raw = cost.get("value")
    if cost_type == "FREE":
        return "Free shipping"
    if raw is None or raw == "":
        return "Calculated shipping" if cost_type == "CALCULATED" else ""
    try:
        amount = float(raw)
    except (TypeError, ValueError):
        return ""
    if amount <= 0:
        return "Free shipping"
    if item_price > 0 and amount >= item_price:
        return "Freight shipping"
    if amount >= 200:
        return "Freight shipping"
    currency = str(cost.get("currency") or "USD")
    prefix = "$" if currency == "USD" else f"{currency} "
    pretty = f"{amount:.0f}" if amount == int(amount) else f"{amount:.2f}"
    return f"{prefix}{pretty} shipping"


_STORED_SHIPPING_AMOUNT = re.compile(
    r"^[\$]?\s*(\d+(?:\.\d+)?)\s+shipping$",
    re.IGNORECASE,
)


def display_shipping_label(label: str, item_price: float = 0.0) -> str:
    """Rewrite stored postage chips like '$799.00 shipping' without a rescan."""
    text = (label or "").strip()
    if not text:
        return ""
    match = _STORED_SHIPPING_AMOUNT.match(text.replace(",", ""))
    if not match:
        return text
    amount = float(match.group(1))
    if item_price > 0 and amount >= item_price:
        return "Freight shipping"
    if amount >= 200:
        return "Freight shipping"
    return text


def _best_offer(item: dict[str, Any]) -> bool:
    return any(str(option).upper() == "BEST_OFFER" for option in (item.get("buyingOptions") or []))


def search_listings(
    query: str,
    country: str,
    limit: int | None = None,
    match_mode: str | None = None,
) -> list[dict[str, Any]] | None:
    """Return live eBay listings, or None if this environment is not configured."""
    if not is_configured():
        return None
    page_size = _search_limit(limit)
    token = _access_token()
    response = httpx.get(
        f"https://{ebay_host()}/buy/browse/v1/item_summary/search",
        params={
            "q": ebay_search_query(query, match_mode),
            "limit": str(page_size),
            "filter": _search_filter(country),
        },
        headers={
            "Authorization": f"Bearer {token}",
            "X-EBAY-C-MARKETPLACE-ID": "EBAY_US",
        },
        timeout=20,
        verify=_ssl_verify(),
    )
    response.raise_for_status()
    items = response.json().get("itemSummaries") or []
    locations = _ship_to_by_id(
        token,
        [str(item.get("itemId") or "") for item in items],
        limit=page_size,
    )
    mapped: list[dict[str, Any]] = []
    for item in items:
        price = item.get("price") or {}
        marketing = item.get("marketingPrice") or {}
        original = marketing.get("originalPrice") or {}
        current = float(price.get("value") or 0)
        was = float(original.get("value") or current)
        if was < current:
            was = current
        discount = 0.0 if was <= 0 else round((1 - current / was) * 100, 1)
        image = _listing_image(item)
        item_id = str(item.get("itemId") or "")
        ship_to = locations.get(item_id)
        if _does_not_ship_to(ship_to, country):
            continue
        mapped.append(
            {
                "title": item.get("title") or query,
                "url": item.get("itemWebUrl") or "",
                "imageUrl": image,
                "currentPrice": current,
                "originalPrice": was,
                "discountPercent": discount,
                "condition": str(item.get("condition") or "").strip(),
                "shippingLabel": _shipping_label(
                    item,
                    current,
                    country=country,
                    ship_to=ship_to,
                ),
                "bestOffer": _best_offer(item),
                "extraImageUrls": _extra_images(item, image),
            }
        )
    return mapped
