from __future__ import annotations

import hashlib
import json
import random
from datetime import datetime
from urllib.parse import quote_plus

from sqlalchemy.orm import Session

from app.models import AppNotification, Deal, Store, StorePreference, Watcher, new_id
from app.services.country import resolve_country
from app.services import ebay as ebay_api
from app.services.query_match import (
    MATCH_FULL_SENTENCE,
    normalize_match_mode,
    title_matches_query,
)
from app.services.store_catalog import catalog_for_country

# Demo product templates mixed with the user's query so results look like
# a real catalog scan rather than a single identical listing per store.
_VARIANTS = [
    "{query}",
    "{query} — Refurb Certified",
    "{query} (Latest Generation)",
    "Open-Box {query}",
    "{query} Bundle",
    "Premium {query}",
    "{query} with 2-Year Protection",
]

_IMAGE_COLORS = [
    "1B2A4A",
    "0E7C66",
    "C45C26",
    "3D5A80",
    "6B4C9A",
    "B23A48",
]


def _rng(seed: str) -> random.Random:
    digest = hashlib.sha256(seed.encode("utf-8")).hexdigest()
    return random.Random(int(digest[:16], 16))


def _search_url(store: Store, query: str) -> str:
    q = quote_plus(query)
    domain = store.domain.lower()
    if domain.startswith("amazon."):
        return f"https://www.{store.domain}/s?k={q}"
    if "walmart." in domain:
        return f"https://www.{store.domain}/search?q={q}"
    if "ebay." in domain:
        return f"https://www.{store.domain}/sch/i.html?_nkw={q}"
    if "aliexpress." in domain:
        return f"https://www.aliexpress.com/wholesale?SearchText={q}"
    if "flipkart." in domain:
        return f"https://www.flipkart.com/search?q={q}"
    return f"{store.url.rstrip('/')}/search?q={q}"


def _placeholder_image(title: str) -> str:
    color = _IMAGE_COLORS[sum(ord(c) for c in title) % len(_IMAGE_COLORS)]
    label = quote_plus(title[:28])
    return f"https://placehold.co/640x480/{color}/F4E7C3/png?text={label}"


def _base_price(query: str) -> float:
    rng = _rng(f"base|{query.lower()}")
    length_boost = min(len(query), 40) * 2.5
    return round(rng.uniform(29, 280) + length_boost, 2)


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
    monitored = set(monitored_store_ids(db, user_id))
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


def _matches_criteria(watcher: Watcher, current: float, discount: float) -> bool:
    under_cap = watcher.max_price is None or current <= watcher.max_price
    enough_off = discount >= watcher.min_discount_percent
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


def scan_watcher(db: Session, watcher: Watcher) -> tuple[list[Deal], int]:
    """Run a store scan for this watcher and persist matches.

    Returns (deals, notifications_created).
    """
    store_ids = resolve_store_ids(db, watcher.user_id, watcher)
    stores = db.query(Store).filter(Store.id.in_(store_ids)).all() if store_ids else []
    if not stores:
        return [], 0

    # Drop previous scan results for this watcher so the feed stays current.
    old_deals = db.query(Deal).filter(Deal.watcher_id == watcher.id).all()
    old_ids = [d.id for d in old_deals]
    if old_ids:
        db.query(AppNotification).filter(AppNotification.deal_id.in_(old_ids)).delete(
            synchronize_session=False
        )
        db.query(Deal).filter(Deal.id.in_(old_ids)).delete(synchronize_session=False)
        db.flush()

    query = watcher.query.strip()
    match_mode = normalize_match_mode(getattr(watcher, "match_mode", None))
    country = resolve_country(db, watcher.user_id)
    base = _base_price(query)
    generated: list[Deal] = []

    for store in stores:
        added_for_store = 0
        if store.id == "ebay" or store.domain.lower().startswith("ebay."):
            if not ebay_api.is_configured():
                generated.append(
                    _empty_deal(
                        watcher,
                        store,
                        f"{store.name} API keys are not configured for {ebay_api.ebay_env()}.",
                    )
                )
                continue
            try:
                live = ebay_api.search_listings(query, country, match_mode=match_mode) or []
            except Exception as exc:
                print(f"eBay {ebay_api.ebay_env()} search failed: {exc}")
                generated.append(
                    _empty_deal(
                        watcher,
                        store,
                        f"{store.name} search failed in {ebay_api.ebay_env()}.",
                    )
                )
                continue
            if not live:
                generated.append(
                    _empty_deal(
                        watcher,
                        store,
                        f"{store.name} has no listings that ship to {ebay_api._country_name(country)}.",
                    )
                )
                continue
            for item in live:
                current = item["currentPrice"] or 0
                original = item["originalPrice"] or current
                discount = item["discountPercent"]
                if match_mode == MATCH_FULL_SENTENCE and not title_matches_query(
                    item["title"], query, match_mode
                ):
                    continue
                if not _matches_criteria(watcher, current, discount):
                    continue
                generated.append(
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
                        found_at=datetime.utcnow(),
                    )
                )
                added_for_store += 1
            if added_for_store == 0:
                reason = (
                    f"{store.name} had listings, but none used your full sentence."
                    if match_mode == MATCH_FULL_SENTENCE
                    else f"{store.name} had listings, but none matched this watcher."
                )
                generated.append(_empty_deal(watcher, store, reason))
            continue
        rng = _rng(f"{watcher.id}|{store.id}|{query.lower()}|{datetime.utcnow().date().isoformat()}")
        listings = rng.randint(1, 3)
        for i in range(listings):
            variant = _VARIANTS[rng.randint(0, len(_VARIANTS) - 1)].format(query=query)
            if i > 0:
                variant = f"{variant} — {store.name} Exclusive"
            store_bias = 1.0
            if store.id.startswith("amazon") or "ebay" in store.id or "aliexpress" in store.id:
                store_bias = 0.9
            elif any(key in store.id for key in ("costco", "walmart", "tesco", "lidl")):
                store_bias = 0.86
            elif any(key in store.id for key in ("apple", "nike", "nordstrom", "johnlewis")):
                store_bias = 1.16
            else:
                store_bias = {
                    "target": 0.95,
                    "bestbuy-us": 1.02,
                    "bestbuy-ca": 1.02,
                    "newegg": 0.97,
                    "flipkart": 0.88,
                    "noon": 0.92,
                }.get(store.id, 1.0)
            original = round(base * store_bias * rng.uniform(0.95, 1.35), 2)
            discount = round(rng.uniform(4, 48), 1)
            if rng.random() < 0.22:
                discount = round(rng.uniform(28, 62), 1)
            current = round(original * (1 - discount / 100), 2)
            if current < 5:
                current = 5.0
            if not _matches_criteria(watcher, current, discount):
                continue
            generated.append(
                Deal(
                    id=new_id(),
                    user_id=watcher.user_id,
                    watcher_id=watcher.id,
                    store_id=store.id,
                    title=variant,
                    url=_search_url(store, query),
                    image_url=_placeholder_image(variant),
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
                    found_at=datetime.utcnow(),
                )
            )
            added_for_store += 1
        if added_for_store == 0:
            generated.append(
                _empty_deal(
                    watcher,
                    store,
                    f"{store.name} had no listings that matched this watcher.",
                )
            )

    if not generated:
        return [], 0

    real = [deal for deal in generated if not deal.is_empty]
    ranked = sorted(real, key=lambda d: d.score, reverse=True)
    if ranked:
        ranked[0].is_best = True

    notifications = 0
    for deal in generated:
        db.add(deal)

    db.flush()

    best = next((d for d in generated if d.is_best), None)
    if best is not None:
        db.add(
            AppNotification(
                id=new_id(),
                user_id=watcher.user_id,
                watcher_id=watcher.id,
                deal_id=best.id,
                title=f"Best deal: {best.title}",
                body=(
                    f"{best.discount_percent:.0f}% off at "
                    f"{next((s.name for s in stores if s.id == best.store_id), best.store_id)} "
                    f"— ${best.current_price:.2f} (was ${best.original_price:.2f})"
                ),
                read=False,
                created_at=datetime.utcnow(),
            )
        )
        notifications = 1

    db.commit()
    for deal in generated:
        db.refresh(deal)
    return generated, notifications
