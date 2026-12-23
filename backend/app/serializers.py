from __future__ import annotations

import json

from app.models import Deal, Store
from app.services.google_shopping import STORE_ID as GOOGLE_STORE_ID
from app.services.ebay import display_shipping_label, ebay_env


def _is_ebay(deal: Deal, store: Store | None) -> bool:
    if deal.store_id == "ebay":
        return True
    domain = (store.domain if store else "").lower()
    return domain.startswith("ebay.")


def _extra_image_urls(deal: Deal) -> list[str]:
    raw = getattr(deal, "extra_image_urls", "") or ""
    if not raw:
        return []
    if raw.startswith("["):
        try:
            values = json.loads(raw)
        except json.JSONDecodeError:
            return []
        return [url for url in values if isinstance(url, str) and url.strip()]
    return [part for part in raw.split("|") if part.strip()]


def store_to_out(store: Store, monitored: bool) -> dict:
    initials = "".join(part[0] for part in store.name.split()[:2]).upper()
    departments = [d for d in store.departments.split(",") if d]
    countries = [c for c in store.countries.split(",") if c]
    return {
        "id": store.id,
        "name": store.name,
        "domain": store.domain,
        "category": store.category,
        "departments": departments,
        "url": store.url,
        "region": store.region,
        "countries": countries,
        "scope": store.scope,
        "monitored": monitored,
        "initials": initials,
    }


def deal_to_out(deal: Deal, store: Store | None = None, watcher=None, watcher_query: str = "") -> dict:
    store_name = store.name if store else deal.store_id
    store_domain = store.domain if store else ""
    if deal.store_id == GOOGLE_STORE_ID and deal.seller_name:
        store_name = deal.seller_name
        store_domain = "via Google Shopping"
    query = watcher_query
    max_price = None
    min_off = 0.0
    match_either = False
    min_price = None
    if watcher is not None:
        query = watcher.query
        max_price = watcher.max_price
        min_off = watcher.min_discount_percent
        match_either = watcher.match_either
        min_price = watcher.min_price
    elif not query and getattr(deal, "watcher", None) is not None:
        query = deal.watcher.query
        max_price = deal.watcher.max_price
        min_off = deal.watcher.min_discount_percent
        match_either = deal.watcher.match_either
        min_price = deal.watcher.min_price
    return {
        "id": deal.id,
        "watcherId": deal.watcher_id,
        "watcherQuery": query,
        "storeId": deal.store_id,
        "storeName": store_name,
        "storeDomain": store_domain,
        "title": deal.title,
        "url": deal.url,
        "imageUrl": deal.image_url,
        "currentPrice": deal.current_price,
        "originalPrice": deal.original_price,
        "discountPercent": deal.discount_percent,
        "score": deal.score,
        "isBest": deal.is_best,
        "isEmpty": bool(deal.is_empty),
        "emptyReason": deal.empty_reason or "",
        "maxPrice": max_price,
        "minDiscountPercent": min_off,
        "matchEither": match_either,
        "minPrice": min_price,
        "foundAt": deal.found_at,
        "ebayEnv": ebay_env() if _is_ebay(deal, store) else None,
        "condition": getattr(deal, "condition", "") or "",
        "shippingLabel": display_shipping_label(
            getattr(deal, "shipping_label", "") or "",
            float(deal.current_price or 0),
        ),
        "bestOffer": bool(getattr(deal, "best_offer", False)),
        "extraImageUrls": _extra_image_urls(deal),
    }
