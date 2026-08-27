from __future__ import annotations

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.db import get_db
from app.deps import require_user_id
from app.models import Deal, Store, Watcher
from app.schemas import DealOut
from app.serializers import deal_to_out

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
