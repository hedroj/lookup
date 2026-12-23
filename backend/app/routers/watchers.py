from __future__ import annotations

from datetime import datetime

from fastapi import APIRouter, Depends, Header, HTTPException
from sqlalchemy.orm import Session

from app.db import get_db
from app.deps import require_user_id
from app.models import AppNotification, Deal, KnownDeal, Watcher, new_id
from app.schemas import ScanResult, WatcherIn, WatcherOut
from app.serializers import deal_to_out
from app.services.background_scans import mark_seen
from app.services.country import resolve_country
from app.services.deal_engine import scan_watcher
from app.services.query_match import join_words, normalize_match_mode, split_words

router = APIRouter(prefix="/watchers", tags=["watchers"])


def _watcher_out(db: Session, watcher: Watcher) -> dict:
    store_ids = [s for s in watcher.store_ids.split(",") if s]
    count = db.query(Deal).filter(Deal.watcher_id == watcher.id).count()
    return {
        "id": watcher.id,
        "query": watcher.query,
        "matchMode": normalize_match_mode(getattr(watcher, "match_mode", None)),
        "maxPrice": watcher.max_price,
        "minDiscountPercent": watcher.min_discount_percent,
        "matchEither": watcher.match_either,
        "minPrice": watcher.min_price,
        "excludeWords": split_words(watcher.exclude_words),
        "storeIds": store_ids,
        "active": watcher.active,
        "createdAt": watcher.created_at,
        "lastScannedAt": watcher.last_scanned_at,
        "dealCount": count,
    }


@router.get("", response_model=list[WatcherOut])
def list_watchers(
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    x_country: str | None = Header(default=None, alias="X-Country"),
):
    # The app asks for this whenever it is opened.
    mark_seen(db, user_id, x_country)
    rows = (
        db.query(Watcher)
        .filter(Watcher.user_id == user_id)
        .order_by(Watcher.created_at.desc())
        .all()
    )
    return [_watcher_out(db, w) for w in rows]


@router.post("", response_model=WatcherOut)
def create_watcher(
    body: WatcherIn,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    query = body.query.strip()
    if not query:
        raise HTTPException(status_code=400, detail="Query is required")
    watcher = Watcher(
        id=new_id(),
        user_id=user_id,
        query=query,
        match_mode=normalize_match_mode(body.matchMode),
        max_price=body.maxPrice,
        min_discount_percent=body.minDiscountPercent,
        match_either=bool(body.matchEither),
        min_price=body.minPrice or None,
        exclude_words=join_words(body.excludeWords),
        store_ids=",".join(body.storeIds),
        active=body.active,
        created_at=datetime.utcnow(),
    )
    db.add(watcher)
    db.commit()
    db.refresh(watcher)
    return _watcher_out(db, watcher)


@router.patch("/{watcher_id}", response_model=WatcherOut)
def update_watcher(
    watcher_id: str,
    body: WatcherIn,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    watcher = (
        db.query(Watcher)
        .filter(Watcher.id == watcher_id, Watcher.user_id == user_id)
        .first()
    )
    if watcher is None:
        raise HTTPException(status_code=404, detail="Watcher not found")
    query = body.query.strip()
    if not query:
        raise HTTPException(status_code=400, detail="Query is required")
    watcher.query = query
    watcher.match_mode = normalize_match_mode(body.matchMode)
    watcher.max_price = body.maxPrice
    watcher.min_discount_percent = body.minDiscountPercent
    if body.matchEither is not None:
        watcher.match_either = body.matchEither
    if "minPrice" in body.model_fields_set:
        watcher.min_price = body.minPrice or None
    if "excludeWords" in body.model_fields_set:
        watcher.exclude_words = join_words(body.excludeWords)
    watcher.store_ids = ",".join(body.storeIds)
    watcher.active = body.active
    db.commit()
    db.refresh(watcher)
    return _watcher_out(db, watcher)


@router.delete("/{watcher_id}")
def delete_watcher(
    watcher_id: str,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    watcher = (
        db.query(Watcher)
        .filter(Watcher.id == watcher_id, Watcher.user_id == user_id)
        .first()
    )
    if watcher is None:
        raise HTTPException(status_code=404, detail="Watcher not found")
    for model in (AppNotification, KnownDeal, Deal):
        db.query(model).filter(model.watcher_id == watcher.id).delete(synchronize_session=False)
    db.delete(watcher)
    db.commit()
    return {"ok": True}


def _country(
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    x_country: str | None = Header(default=None, alias="X-Country"),
) -> str:
    return resolve_country(db, user_id, x_country)


@router.post("/{watcher_id}/scan", response_model=ScanResult)
def scan(
    watcher_id: str,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    _: str = Depends(_country),
):
    watcher = (
        db.query(Watcher)
        .filter(Watcher.id == watcher_id, Watcher.user_id == user_id)
        .first()
    )
    if watcher is None:
        raise HTTPException(status_code=404, detail="Watcher not found")
    deals, notes = scan_watcher(db, watcher)
    from app.models import Store

    stores = {s.id: s for s in db.query(Store).all()}
    out = [
        deal_to_out(d, stores.get(d.store_id), watcher)
        for d in sorted(deals, key=lambda x: (x.is_empty, -x.score))
    ]
    return {
        "watcherId": watcher.id,
        "dealsFound": sum(1 for d in deals if not d.is_empty),
        "notificationsCreated": notes,
        "deals": out,
    }


@router.post("/scan-all")
def scan_all(
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    _: str = Depends(_country),
):
    watchers = (
        db.query(Watcher)
        .filter(Watcher.user_id == user_id, Watcher.active.is_(True))
        .all()
    )
    total_deals = 0
    total_notes = 0
    for watcher in watchers:
        deals, notes = scan_watcher(db, watcher)
        total_deals += len(deals)
        total_notes += notes
    return {"watchers": len(watchers), "dealsFound": total_deals, "notificationsCreated": total_notes}
