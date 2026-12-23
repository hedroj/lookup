from __future__ import annotations

import json
import threading
from collections import defaultdict
from datetime import datetime, timedelta
from urllib.parse import quote_plus

from sqlalchemy.orm import Session

from app.models import Deal, Store, StorePreference, UserSettings, Watcher, new_id
from app.services.country import resolve_country
from app.services import bestbuy as bestbuy_api
from app.services import ebay as ebay_api
from app.services import etsy as etsy_api
from app.services import google_shopping as google_api
from app.services import walmart as walmart_api
from app.services.deal_alerts import update_alerts
from app.services.query_match import (
    MATCH_FULL_SENTENCE,
    normalize_match_mode,
    split_words,
    title_has_excluded,
    title_matches_query,
)
from app.services.store_catalog import catalog_for_country


def _search_url(store: Store, query: str) -> str:
    q = quote_plus(query)
    domain = store.domain.lower()
    if store.id == google_api.STORE_ID:
        return f"https://www.google.com/search?tbm=shop&q={q}"
    if domain.startswith("amazon."):
        return f"https://www.{store.domain}/s?k={q}"
    if "walmart." in domain:
        return f"https://www.{store.domain}/search?q={q}"
    if "ebay." in domain:
        return f"https://www.{store.domain}/sch/i.html?_nkw={q}"
    if "etsy." in domain:
        return f"https://www.etsy.com/search?q={q}"
    if "aliexpress." in domain:
        return f"https://www.aliexpress.com/wholesale?SearchText={q}"
    if "flipkart." in domain:
        return f"https://www.flipkart.com/search?q={q}"
    return f"{store.url.rstrip('/')}/search?q={q}"


_IMAGE_COLORS = [
    "1B2A4A",
    "0E7C66",
    "C45C26",
    "3D5A80",
    "6B4C9A",
    "B23A48",
]


def _placeholder_image(title: str) -> str:
    color = _IMAGE_COLORS[sum(ord(c) for c in title) % len(_IMAGE_COLORS)]
    label = quote_plus(title[:28])
    return f"https://placehold.co/640x480/{color}/F4E7C3/png?text={label}"


def _not_connected_reason(store: Store) -> str:
    return f"{store.name} is not connected yet."


def monitored_store_ids(db: Session, user_id: str) -> list[str]:
    rows = (
        db.query(StorePreference)
        .filter(StorePreference.user_id == user_id, StorePreference.monitored.is_(True))
        .all()
    )
    return [row.store_id for row in rows]


def resolve_store_ids(db: Session, user_id: str, watcher: Watcher) -> list[str]:
    country = resolve_country(db, user_id)
    catalog_ids = [store.id for store in catalog_for_country(db, country)]
    catalog_set = set(catalog_ids)
    if watcher.store_ids.strip():
        wanted = [sid for sid in watcher.store_ids.split(",") if sid in catalog_set]
    else:
        wanted = list(catalog_ids)
    if not wanted:
        wanted = list(catalog_ids)
    monitored = set(monitored_store_ids(db, user_id)) & catalog_set
    if monitored:
        masked = [sid for sid in wanted if sid in monitored]
        return masked or [sid for sid in catalog_ids if sid in monitored]
    return wanted


def score_deal(
    *,
    discount: float,
    current: float,
    max_price: float | None,
    min_discount: float,
) -> float:
    score = discount * 1.4
    if max_price is not None and current <= max_price:
        # Reward how far under the cap the price sits.
        score += max(0.0, (max_price - current) / max(max_price, 1) * 40)
    elif max_price is not None:
        score -= 25
    if discount >= min_discount:
        score += 12
    return round(score, 2)


def _either_is_enough(watcher: Watcher) -> bool:
    """Whether a deal needs only the price or the discount. Takes both being set."""
    return (
        bool(watcher.match_either)
        and watcher.max_price is not None
        and watcher.min_discount_percent > 0
    )


def _search_max_price(watcher: Watcher) -> float | None:
    """Price cap to send to stores: none if a big discount alone is enough."""
    return None if _either_is_enough(watcher) else watcher.max_price


def _matches_criteria(watcher: Watcher, current: float, discount: float) -> bool:
    if watcher.min_price and current < watcher.min_price:
        return False
    under_cap = watcher.max_price is None or current <= watcher.max_price
    enough_off = discount >= watcher.min_discount_percent
    if _either_is_enough(watcher):
        return under_cap or enough_off
    return under_cap and enough_off


def criteria_summary(watcher: Watcher) -> str:
    mode = normalize_match_mode(getattr(watcher, "match_mode", None))
    match_label = "Full sentence" if mode == MATCH_FULL_SENTENCE else "Any keyword"
    parts = [f'Item: "{watcher.query}"', match_label]
    if watcher.max_price is not None:
        parts.append(f"Max ${watcher.max_price:.0f}")
    else:
        parts.append("No max price")
    parts.append(f"Min {watcher.min_discount_percent:.0f}% off")
    return " · ".join(parts)


def _empty_deal(watcher: Watcher, store: Store, reason: str) -> Deal:
    return Deal(
        id=new_id(),
        user_id=watcher.user_id,
        watcher_id=watcher.id,
        store_id=store.id,
        title=f"No listings from {store.name}",
        url=_search_url(store, watcher.query),
        image_url="",
        current_price=0,
        original_price=0,
        discount_percent=0,
        score=-100,
        is_best=False,
        is_empty=True,
        empty_reason=reason,
        found_at=datetime.utcnow(),
    )


def _deals_from_live_items(
    watcher: Watcher,
    store: Store,
    query: str,
    match_mode: str,
    items: list[dict],
) -> tuple[list[Deal], int, int, int]:
    added = 0
    title_hits = 0
    deals: list[Deal] = []
    mode = normalize_match_mode(match_mode)
    excluded = split_words(watcher.exclude_words)
    for item in items:
        current = item["currentPrice"] or 0
        original = item["originalPrice"] or current
        discount = item["discountPercent"]
        if mode == MATCH_FULL_SENTENCE and not title_matches_query(
            item["title"], query, match_mode
        ):
            continue
        if title_has_excluded(item["title"], excluded):
            continue
        title_hits += 1
        if not _matches_criteria(watcher, current, discount):
            continue
        deals.append(
            Deal(
                id=new_id(),
                user_id=watcher.user_id,
                watcher_id=watcher.id,
                store_id=store.id,
                title=item["title"],
                url=item["url"] or _search_url(store, query),
                image_url=item["imageUrl"] or _placeholder_image(item["title"]),
                current_price=current,
                original_price=original,
                discount_percent=discount,
                score=score_deal(
                    discount=discount,
                    current=current,
                    max_price=watcher.max_price,
                    min_discount=watcher.min_discount_percent,
                ),
                is_best=False,
                is_empty=False,
                empty_reason="",
                condition=item.get("condition") or "",
                shipping_label=item.get("shippingLabel") or "",
                best_offer=bool(item.get("bestOffer")),
                extra_image_urls=json.dumps(item.get("extraImageUrls") or []),
                seller_name=item.get("sellerName") or "",
                source_token=item.get("sourceToken") or "",
                found_at=item.get("foundAt") or datetime.utcnow(),
            )
        )
        added += 1
    return deals, added, title_hits, added


def _live_listings_no_match_reason(
    store: Store,
    watcher: Watcher,
    match_mode: str,
    *,
    title_hits: int,
    criteria_hits: int,
) -> str:
    if (
        title_hits == 0
        and normalize_match_mode(match_mode) == MATCH_FULL_SENTENCE
    ):
        without = ", or they had words you exclude" if watcher.exclude_words else ""
        return f"{store.name} had listings, but none used your full sentence{without}."
    if title_hits == 0 and watcher.exclude_words:
        return f"{store.name} had listings, but all of them had words you exclude."
    if title_hits > 0 and criteria_hits == 0:
        parts: list[str] = []
        if watcher.min_discount_percent > 0:
            parts.append(f"min {watcher.min_discount_percent:.0f}% off")
        if watcher.max_price is not None:
            parts.append(f"max ${watcher.max_price:.0f}")
        joiner = " or " if _either_is_enough(watcher) else " and "
        criteria = joiner.join(parts)
        if watcher.min_price:
            floor = f"min ${watcher.min_price:.0f}"
            criteria = f"{floor} with {criteria}" if criteria else floor
        criteria = criteria or "your price criteria"
        return (
            f"{store.name} found {title_hits} listing{'s' if title_hits != 1 else ''}, "
            f"but none met {criteria}. Listings with no sale price count as 0% off."
        )
    return f"{store.name} had listings, but none matched this watcher."


def _append_live_store_results(
    generated: list[Deal],
    watcher: Watcher,
    store: Store,
    query: str,
    match_mode: str,
    items: list[dict] | None,
    *,
    configured: bool,
    not_configured_reason: str,
    search_failed_reason: str,
    empty_catalog_reason: str,
) -> None:
    if not configured:
        generated.append(_empty_deal(watcher, store, not_configured_reason))
        return
    if items is None:
        generated.append(_empty_deal(watcher, store, search_failed_reason))
        return
    if not items:
        generated.append(_empty_deal(watcher, store, empty_catalog_reason))
        return
    deals, added, title_hits, criteria_hits = _deals_from_live_items(
        watcher, store, query, match_mode, items
    )
    generated.extend(deals)
    if added == 0:
        generated.append(
            _empty_deal(
                watcher,
                store,
                _live_listings_no_match_reason(
                    store,
                    watcher,
                    match_mode,
                    title_hits=title_hits,
                    criteria_hits=criteria_hits,
                ),
            )
        )


# Watchers pause when their owner has not opened the app for this long.
AWAY_AFTER = timedelta(days=14)


def _google_searches_in_use(db: Session, scanning: Watcher) -> int:
    """How many different Google searches the scanned watchers need, this one included."""

    def search(watcher: Watcher) -> tuple:
        return (
            " ".join(watcher.query.lower().split()),
            resolve_country(db, watcher.user_id),
            watcher.min_price,
            _search_max_price(watcher),
        )

    watchers = (
        db.query(Watcher)
        .join(UserSettings, UserSettings.user_id == Watcher.user_id)
        .filter(
            Watcher.active.is_(True),
            Watcher.id != scanning.id,
            UserSettings.last_seen_at > datetime.utcnow() - AWAY_AFTER,
        )
    )
    others = {
        search(watcher)
        for watcher in watchers
        if google_api.STORE_ID in resolve_store_ids(db, watcher.user_id, watcher)
    }
    return len(others | {search(scanning)})


def _directly_searched_sellers() -> tuple[str, ...]:
    """Retailers to leave out of Google results because their own API is live."""
    sellers = []
    if ebay_api.is_configured():
        sellers.append("ebay")
    if etsy_api.is_configured():
        sellers.append("etsy")
    return tuple(sellers)


# Overlapping scans of one watcher would each save their own copy of the deals.
_scan_locks: defaultdict[str, threading.Lock] = defaultdict(threading.Lock)


def scan_watcher(db: Session, watcher: Watcher) -> tuple[list[Deal], int]:
    """Run a store scan for this watcher and persist matches.

    Scans of the same watcher take turns. Returns (deals, notifications_created).
    """
    with _scan_locks[watcher.id]:
        # It may have been edited or deleted while this scan waited.
        current = db.get(Watcher, watcher.id, populate_existing=True)
        if current is None:
            return [], 0
        return _scan(db, current)


def _scan(db: Session, watcher: Watcher) -> tuple[list[Deal], int]:
    store_ids = resolve_store_ids(db, watcher.user_id, watcher)
    stores = db.query(Store).filter(Store.id.in_(store_ids)).all() if store_ids else []
    if not stores:
        return [], 0

    query = watcher.query.strip()
    match_mode = normalize_match_mode(getattr(watcher, "match_mode", None))
    country = resolve_country(db, watcher.user_id)
    generated: list[Deal] = []

    for store in stores:
        if store.id == "ebay" or store.domain.lower().startswith("ebay."):
            live: list[dict] | None = []
            ebay_problem = f"No listings from {store.name} this time."
            if not ebay_api.is_configured():
                live = None
            else:
                try:
                    live = (
                        ebay_api.search_listings(
                            db,
                            query,
                            country,
                            match_mode=match_mode,
                            min_price=watcher.min_price,
                        )
                        or []
                    )
                except ebay_api.SearchUnavailable as exc:
                    ebay_problem = str(exc)
                    live = None
                except Exception as exc:
                    print(f"eBay {ebay_api.ebay_env()} search failed: {exc}")
                    live = None
            if live is None:
                _append_live_store_results(
                    generated,
                    watcher,
                    store,
                    query,
                    match_mode,
                    None,
                    configured=ebay_api.is_configured(),
                    not_configured_reason=(
                        f"{store.name} API keys are not configured for {ebay_api.ebay_env()}."
                    ),
                    search_failed_reason=ebay_problem,
                    empty_catalog_reason=(
                        f"{store.name} has no listings that ship to {ebay_api._country_name(country)}."
                    ),
                )
            else:
                _append_live_store_results(
                    generated,
                    watcher,
                    store,
                    query,
                    match_mode,
                    live,
                    configured=True,
                    not_configured_reason="",
                    search_failed_reason="",
                    empty_catalog_reason=(
                        f"{store.name} has no listings that ship to {ebay_api._country_name(country)}."
                    ),
                )
            continue
        if store.id == "etsy" or store.domain.lower().startswith("etsy."):
            live_etsy: list[dict] | None = []
            if not etsy_api.is_configured():
                live_etsy = None
            else:
                try:
                    live_etsy = (
                        etsy_api.search_listings(
                            db,
                            query,
                            country,
                            match_mode=match_mode,
                            max_price=_search_max_price(watcher),
                            min_price=watcher.min_price,
                        )
                        or []
                    )
                except Exception as exc:
                    print(f"Etsy search failed: {exc}")
                    live_etsy = None
            if live_etsy is None:
                _append_live_store_results(
                    generated,
                    watcher,
                    store,
                    query,
                    match_mode,
                    None,
                    configured=etsy_api.is_configured(),
                    not_configured_reason=f"{store.name} API keys are not configured.",
                    search_failed_reason=f"No listings from {store.name} this time.",
                    empty_catalog_reason=f"{store.name} has no active listings for this search.",
                )
            else:
                _append_live_store_results(
                    generated,
                    watcher,
                    store,
                    query,
                    match_mode,
                    live_etsy,
                    configured=True,
                    not_configured_reason="",
                    search_failed_reason="",
                    empty_catalog_reason=f"{store.name} has no active listings for this search.",
                )
            continue
        if store.id == "walmart-us" or store.domain.lower() == "walmart.com":
            live_walmart: list[dict] | None = []
            if not walmart_api.is_configured():
                live_walmart = None
            else:
                try:
                    live_walmart = (
                        walmart_api.search_listings(
                            query,
                            country,
                            match_mode=match_mode,
                            max_price=_search_max_price(watcher),
                        )
                        or []
                    )
                except Exception as exc:
                    print(f"Walmart search failed: {exc}")
                    live_walmart = None
            if live_walmart is None:
                _append_live_store_results(
                    generated,
                    watcher,
                    store,
                    query,
                    match_mode,
                    None,
                    configured=walmart_api.is_configured(),
                    not_configured_reason=f"{store.name} API keys are not configured.",
                    search_failed_reason=f"No listings from {store.name} this time.",
                    empty_catalog_reason=f"{store.name} has no active listings for this search.",
                )
            else:
                _append_live_store_results(
                    generated,
                    watcher,
                    store,
                    query,
                    match_mode,
                    live_walmart,
                    configured=True,
                    not_configured_reason="",
                    search_failed_reason="",
                    empty_catalog_reason=f"{store.name} has no active listings for this search.",
                )
            continue
        if store.id == "bestbuy-us" or store.domain.lower() == "bestbuy.com":
            live_bestbuy: list[dict] | None = []
            if not bestbuy_api.is_configured():
                live_bestbuy = None
            else:
                try:
                    live_bestbuy = (
                        bestbuy_api.search_listings(
                            query,
                            country,
                            match_mode=match_mode,
                            max_price=_search_max_price(watcher),
                            min_price=watcher.min_price,
                        )
                        or []
                    )
                except Exception as exc:
                    print(f"Best Buy search failed: {exc}")
                    live_bestbuy = None
            _append_live_store_results(
                generated,
                watcher,
                store,
                query,
                match_mode,
                live_bestbuy,
                configured=bestbuy_api.is_configured(),
                not_configured_reason=f"{store.name} API key is not configured.",
                search_failed_reason=f"No listings from {store.name} this time.",
                empty_catalog_reason=f"{store.name} has no products for this search.",
            )
            continue
        if store.id == google_api.STORE_ID:
            live_google: list[dict] | None = None
            google_problem = f"No listings from {store.name} this time."
            if google_api.is_configured():
                try:
                    live_google = google_api.search_listings(
                        db,
                        query,
                        country,
                        max_price=_search_max_price(watcher),
                        min_price=watcher.min_price,
                        skip_sellers=_directly_searched_sellers(),
                        searches_in_use=_google_searches_in_use(db, watcher),
                    )
                except google_api.SearchUnavailable as exc:
                    google_problem = str(exc)
            _append_live_store_results(
                generated,
                watcher,
                store,
                query,
                match_mode,
                live_google,
                configured=google_api.is_configured(),
                not_configured_reason=f"{store.name} API key is not configured.",
                search_failed_reason=google_problem,
                empty_catalog_reason=f"{store.name} has no products for this search.",
            )
            continue
        generated.append(_empty_deal(watcher, store, _not_connected_reason(store)))

    if not generated:
        return [], 0

    # Replace the previous results only now, so no write lock is held while
    # stores are searched.
    old_deals = db.query(Deal).filter(Deal.watcher_id == watcher.id).all()

    real = [deal for deal in generated if not deal.is_empty]
    ranked = sorted(real, key=lambda d: d.score, reverse=True)
    if ranked:
        ranked[0].is_best = True

    for deal in generated:
        db.add(deal)
    notifications = update_alerts(
        db, watcher, [deal for deal in old_deals if not deal.is_empty], real, stores
    )
    for deal in old_deals:
        db.delete(deal)

    watcher.last_scanned_at = datetime.utcnow()
    db.commit()
    for deal in generated:
        db.refresh(deal)
    return generated, notifications
