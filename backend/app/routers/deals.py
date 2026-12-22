from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.db import get_db
from app.deps import require_user_id
from app.models import Deal, Store, Watcher
from app.schemas import DealOut, StoreLinkOut
from app.serializers import deal_to_out
from app.services.google_shopping import find_store_link

router = APIRouter(prefix="/deals", tags=["deals"])


@router.get("", response_model=list[DealOut])
def list_deals(
    watcherId: str | None = Query(default=None),
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    q = db.query(Deal).filter(Deal.user_id == user_id)
    if watcherId:
        q = q.filter(Deal.watcher_id == watcherId)
    deals = q.order_by(Deal.is_empty.asc(), Deal.score.desc(), Deal.found_at.desc()).all()
    stores = {s.id: s for s in db.query(Store).all()}
    watchers = {w.id: w for w in db.query(Watcher).filter(Watcher.user_id == user_id).all()}
    return [
        deal_to_out(
            d,
            stores.get(d.store_id),
            watchers.get(d.watcher_id),
        )
        for d in deals
    ]


@router.post("/{deal_id}/store-link", response_model=StoreLinkOut)
def store_link(
    deal_id: str,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    """Resolve a Google Shopping deal to the retailer's own page.

    Falls back to the saved Google page. May use one metered search.
    """
    deal = db.query(Deal).filter(Deal.id == deal_id, Deal.user_id == user_id).first()
    if deal is None:
        raise HTTPException(status_code=404, detail="Deal not found")
    fallback = deal.url
    link = find_store_link(db, deal.source_token or "", deal.seller_name or "")
    return {"url": link or fallback}
