"""Google Shopping results through SerpApi: many retailers from one search.

Searches are metered, so every response is cached in the database and reused by
later scans. The monthly limit is split into days, and each day is shared by all
watchers: the more different searches there are, the longer each one is reused.
"""

from __future__ import annotations

import hashlib
import json
import os
import ssl
import threading
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any

import httpx
from dotenv import load_dotenv
from sqlalchemy.orm import Session

from app.models import SearchCache, SearchCall, new_id

STORE_ID = "google-shopping"

_ENV_PATH = Path(__file__).resolve().parent.parent.parent / ".env"
_dotenv_mtime: float | None = None
_API_URL = "https://serpapi.com/search.json"
_NO_RESULTS = "hasn't returned any results"

# Any billing month fits inside 31 days, whatever day the plan renews.
_USAGE_WINDOW = timedelta(days=31)
_DAY = timedelta(days=1)
_RETRY_AFTER_FAILURE = timedelta(hours=1)
_MAX_STALE = timedelta(hours=48)
_STORE_LINK_TTL = timedelta(days=7)

# One search at a time, so parallel scans cannot pay for the same query twice.
_search_lock = threading.Lock()


class SearchUnavailable(Exception):
    """No results can be shown right now. The message is safe to show and log."""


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
    return os.getenv("SERPAPI_KEY", "").strip()


def is_configured() -> bool:
    return bool(_api_key())


def _env_int(name: str, default: int, minimum: int) -> int:
    _ensure_env()
    try:
        value = int(os.getenv(name, str(default)))
    except ValueError:
        value = default
    return max(value, minimum)


def monthly_limit() -> int:
    return _env_int("SERPAPI_MONTHLY_LIMIT", 240, 0)


def daily_limit() -> int:
    """An even share of the month, so busy days cannot use it all up early."""
    month = monthly_limit()
    return min(month, _env_int("SERPAPI_DAILY_LIMIT", max(month // _USAGE_WINDOW.days, 1), 0))


def refresh_hours() -> int:
    return _env_int("SERPAPI_REFRESH_HOURS", 12, 1)


def _refresh_limit() -> int:
    """Searches a day for refreshing results. One is kept for new watchers."""
    return max(daily_limit() - 1, 1)


def refresh_after(searches_in_use: int) -> timedelta:
    """How long to reuse results so that every search in use gets its turn."""
    return max(timedelta(hours=refresh_hours()), _DAY * searches_in_use / _refresh_limit())


def _ssl_verify() -> ssl.SSLContext | bool:
    _ensure_env()
    raw = os.getenv("SERPAPI_SSL_VERIFY", "true").strip().lower()
    if raw in {"0", "false", "no"}:
        return False
    # Uses the operating system's trusted certificates.
    return ssl.create_default_context()


def searches_used(db: Session, window: timedelta = _USAGE_WINDOW) -> int:
    since = datetime.utcnow() - window
    return db.query(SearchCall).filter(SearchCall.called_at >= since).count()


def status(db: Session) -> dict[str, Any]:
    return {
        "configured": is_configured(),
        "host": "serpapi.com",
        "searchesUsed": searches_used(db),
        "searchLimit": monthly_limit(),
        "searchesUsedToday": searches_used(db, _DAY),
        "dailyLimit": daily_limit(),
        "refreshHours": refresh_hours(),
    }


def _request(params: dict[str, Any]) -> dict[str, Any]:
    """Call SerpApi. Errors never include the URL, because it holds the key."""
    try:
        response = httpx.get(
            _API_URL,
            params={**params, "api_key": _api_key()},
            timeout=40,
            verify=_ssl_verify(),
        )
    except httpx.HTTPError as exc:
        raise SearchUnavailable(
            f"Google Shopping could not be reached ({type(exc).__name__})."
        ) from None
    if response.status_code == 401:
        raise SearchUnavailable("SerpApi rejected the API key. Check SERPAPI_KEY.")
    if response.status_code == 429:
        raise SearchUnavailable("SerpApi says its search limit is used up.")
    try:
        payload = response.json()
    except ValueError:
        payload = None
    if not isinstance(payload, dict):
        raise SearchUnavailable("Google Shopping sent an unreadable response.")
    error = str(payload.get("error") or "")
    if error and _NO_RESULTS in error:
        return {}
    if error or response.status_code >= 400:
        raise SearchUnavailable("Google Shopping search failed.")
    return payload


def _cached_search(
    db: Session,
    params: dict[str, Any],
    ttl: timedelta,
    extract,
    *,
    keep_one_for_new: bool = False,
) -> tuple[list[dict[str, Any]], datetime]:
    """Return (rows, fetched_at), searching only when the cache is too old."""
    raw_key = json.dumps(params, sort_keys=True)
    key = hashlib.sha256(raw_key.encode("utf-8")).hexdigest()

    with _search_lock:
        now = datetime.utcnow()
        cached = db.get(SearchCache, key, populate_existing=True)
        if cached and cached.fetched_at and now - cached.fetched_at < ttl:
            return json.loads(cached.items), cached.fetched_at

        problem = ""
        if cached and cached.failed_at and now - cached.failed_at < _RETRY_AFTER_FAILURE:
            problem = cached.failure
        elif searches_used(db) >= monthly_limit():
            problem = (
                f"Google Shopping paused: all {monthly_limit()} searches "
                "for the last 31 days are used."
            )
        elif searches_used(db, _DAY) >= (
            _refresh_limit()
            if keep_one_for_new and cached and cached.fetched_at
            else daily_limit()
        ):
            problem = (
                "Google Shopping's searches for today are used up. "
                "Lookup will try again when more are available."
            )
        else:
            # Counted before the request, so a crash or timeout cannot undercount.
            call = SearchCall(id=new_id(), called_at=now)
            db.add(call)
            if cached is None:
                cached = SearchCache(key=key, items="[]", failure="")
                db.add(cached)
            db.commit()
            try:
                rows = extract(_request(params))
            except SearchUnavailable as exc:
                problem = str(exc)
                print(f"Google Shopping search failed: {problem}")
                cached.failed_at = now
                cached.failure = problem
                db.commit()
            else:
                cached.items = json.dumps(rows)
                cached.fetched_at = now
                cached.failed_at = None
                cached.failure = ""
                db.commit()
                return rows, now

        if cached and cached.fetched_at and now - cached.fetched_at < ttl + _MAX_STALE:
            return json.loads(cached.items), cached.fetched_at
        raise SearchUnavailable(problem)


def _price(value: Any) -> float:
    try:
        return round(float(value), 2)
    except (TypeError, ValueError):
        return 0.0


def seller_name(source: Any) -> str:
    """'Walmart - Some Seller' is a marketplace listing on Walmart."""
    return str(source or "").split(" - ")[0].strip()


def _same_seller(a: str, b: str) -> bool:
    def fold(text: str) -> str:
        return "".join(ch for ch in seller_name(text).lower() if ch.isalnum())

    return bool(fold(a)) and fold(a) == fold(b)


def _map_results(payload: dict[str, Any]) -> list[dict[str, Any]]:
    mapped: list[dict[str, Any]] = []
    for item in payload.get("shopping_results") or []:
        if not isinstance(item, dict):
            continue
        current = _price(item.get("extracted_price"))
        seller = seller_name(item.get("source"))
        title = str(item.get("title") or "").strip()
        # With an installment plan the price is only the down payment.
        if current <= 0 or not seller or not title or item.get("installment"):
            continue
        original = max(_price(item.get("extracted_old_price")), current)
        mapped.append(
            {
                "title": title,
                "url": str(item.get("product_link") or "").strip(),
                "imageUrl": str(item.get("thumbnail") or "").strip(),
                "currentPrice": current,
                "originalPrice": original,
                "discountPercent": round((1 - current / original) * 100, 1),
                "condition": str(item.get("second_hand_condition") or "").strip().capitalize(),
                "shippingLabel": str(item.get("delivery") or "").strip(),
                "bestOffer": False,
                "extraImageUrls": [],
                "sellerName": seller,
                "sourceToken": str(item.get("immersive_product_page_token") or ""),
            }
        )
    return mapped


def search_listings(
    db: Session,
    query: str,
    country: str,
    max_price: float | None = None,
    min_price: float | None = None,
    skip_sellers: tuple[str, ...] = (),
    searches_in_use: int = 1,
) -> list[dict[str, Any]]:
    """Return products from many retailers, or raise SearchUnavailable.

    skip_sellers drops stores that Lookup already searches directly.
    searches_in_use is how many different searches share the daily limit.
    """
    code = (country or "US").strip().lower()
    params: dict[str, Any] = {
        "engine": "google_shopping",
        "q": " ".join(query.split()).lower(),
        "gl": "uk" if code == "gb" else code,
        "hl": "en",
    }
    if max_price is not None and max_price > 0:
        params["max_price"] = f"{max_price:.2f}"
    if min_price:
        params["min_price"] = f"{min_price:.2f}"
    rows, fetched_at = _cached_search(
        db, params, refresh_after(searches_in_use), _map_results, keep_one_for_new=True
    )
    skipped = {name.lower() for name in skip_sellers}
    return [
        {**row, "foundAt": fetched_at}
        for row in rows
        if row["sellerName"].lower().split(".")[0] not in skipped
    ]


def _map_stores(payload: dict[str, Any]) -> list[dict[str, Any]]:
    product = payload.get("product_results") or {}
    return [
        {"name": str(store.get("name") or ""), "link": str(store.get("link") or "")}
        for store in product.get("stores") or []
        if isinstance(store, dict)
    ]


def find_store_link(db: Session, token: str, seller: str) -> str | None:
    """The retailer's own product page, or None. May use one search."""
    if not token or not is_configured():
        return None
    try:
        stores, _ = _cached_search(
            db,
            {"engine": "google_immersive_product", "page_token": token, "more_stores": "true"},
            _STORE_LINK_TTL,
            _map_stores,
        )
    except SearchUnavailable:
        return None
    for store in stores:
        if _same_seller(store["name"], seller) and store["link"].startswith("https://"):
            return store["link"]
    return None
