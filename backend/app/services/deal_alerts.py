"""Alerts for deals a watcher has not reported before.

Every scan replaces the watcher's deals, so what was already reported is kept
separately, in KnownDeal.
"""

from __future__ import annotations

import re
from datetime import datetime, timedelta

from sqlalchemy.orm import Session

from app.models import AppNotification, Deal, KnownDeal, Store, Watcher, new_id

# A deal that has been gone this long counts as new when it comes back.
_FORGET_AFTER = timedelta(days=7)
_KEEP_ALERTS = timedelta(days=30)
# Smaller drops are ignored, because converted prices move a little every day.
_MIN_DROP = 0.01

_LISTING_ID = re.compile(r"/(?:itm|listing)/(?:[^/?]+/)?(\d+)")
_VARIATION = re.compile(r"[?&]var=(\d+)")


def deal_key(deal: Deal) -> str:
    """Identify the same offer across scans. Links and deal ids change every time."""
    url = deal.url or ""
    listing = _LISTING_ID.search(url)
    if listing:
        variation = _VARIATION.search(url)
        suffix = f":{variation.group(1)}" if variation and variation.group(1) != "0" else ""
        return f"{deal.store_id}:{listing.group(1)}{suffix}"
    title = " ".join(deal.title.lower().split())
    return f"{deal.store_id}:{(deal.seller_name or '').lower()}:{title}"


def update_alerts(
    db: Session,
    watcher: Watcher,
    old_deals: list[Deal],
    new_deals: list[Deal],
    stores: list[Store],
) -> int:
    """Alert once per scan if there are new or cheaper deals. Returns alerts created.

    old_deals are about to be deleted; new_deals are the matches replacing them.
    """
    now = datetime.utcnow()
    cheapest: dict[str, Deal] = {}
    for deal in new_deals:
        key = deal_key(deal)
        if key not in cheapest or deal.current_price < cheapest[key].current_price:
            cheapest[key] = deal

    old_keys = {deal.id: deal_key(deal) for deal in old_deals}
    alerts = _relink_alerts(db, watcher, old_keys, cheapest, now)

    known = {
        row.key: row for row in db.query(KnownDeal).filter(KnownDeal.watcher_id == watcher.id)
    }
    if not known:
        # Results from before Lookup kept track were already shown.
        for deal in old_deals:
            key = old_keys[deal.id]
            if key not in known:
                known[key] = KnownDeal(
                    watcher_id=watcher.id, key=key, price=deal.current_price, last_seen_at=now
                )
                db.add(known[key])
            known[key].price = min(known[key].price, deal.current_price)
    fresh: dict[str, float | None] = {}  # key -> price reported before, if any
    for key, deal in cheapest.items():
        row = known.pop(key, None)
        if row is None or now - row.last_seen_at >= _FORGET_AFTER:
            fresh[key] = None
            if row is None:
                row = KnownDeal(watcher_id=watcher.id, key=key)
                db.add(row)
            row.price = deal.current_price
        elif deal.current_price < row.price * (1 - _MIN_DROP):
            fresh[key] = row.price
            row.price = deal.current_price
        row.last_seen_at = now
    for row in known.values():
        if now - row.last_seen_at >= _FORGET_AFTER:
            db.delete(row)

    if not fresh:
        return 0
    top = max(fresh, key=lambda key: cheapest[key].score)
    # An earlier alert about the same deal is out of date now.
    for note in alerts:
        if note.deal_key == top:
            db.delete(note)
    deal = cheapest[top]
    seller = deal.seller_name or next(
        (store.name for store in stores if store.id == deal.store_id), deal.store_id
    )
    db.add(
        AppNotification(
            id=new_id(),
            user_id=watcher.user_id,
            watcher_id=watcher.id,
            deal_id=deal.id,
            deal_key=top,
            title=f"{'New deal' if fresh[top] is None else 'Price drop'}: {deal.title}",
            body=_body(deal, seller, fresh[top], len(fresh) - 1),
            read=False,
            created_at=now,
        )
    )
    return 1


def _relink_alerts(
    db: Session,
    watcher: Watcher,
    old_keys: dict[str, str],
    current: dict[str, Deal],
    now: datetime,
) -> list[AppNotification]:
    """Point earlier alerts at the new copy of their deal, and drop very old ones."""
    kept = []
    for note in db.query(AppNotification).filter(AppNotification.watcher_id == watcher.id):
        if now - note.created_at >= _KEEP_ALERTS:
            db.delete(note)
            continue
        if not note.deal_key:
            note.deal_key = old_keys.get(note.deal_id, "")
        if note.deal_key in current:
            note.deal_id = current[note.deal_key].id
        kept.append(note)
    return kept


def _body(deal: Deal, seller: str, price_before: float | None, others: int) -> str:
    if price_before is not None:
        text = f"${deal.current_price:.2f} at {seller}, down from ${price_before:.2f}"
    elif deal.discount_percent > 0:
        text = (
            f"{deal.discount_percent:.0f}% off at {seller} "
            f"— ${deal.current_price:.2f} (was ${deal.original_price:.2f})"
        )
    else:
        text = f"${deal.current_price:.2f} at {seller}"
    if others:
        text += f" · {others} more new deal{'s' if others != 1 else ''}"
    return text
