from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.db import get_db
from app.deps import require_user_id
from app.models import AppNotification, Deal, Store, Watcher
from app.schemas import NotificationOut
from app.serializers import deal_to_out

router = APIRouter(prefix="/notifications", tags=["notifications"])


def _out(note: AppNotification, db: Session) -> dict:
    deal = db.get(Deal, note.deal_id)
    store = db.get(Store, deal.store_id) if deal else None
    watcher = db.get(Watcher, note.watcher_id)
    return {
        "id": note.id,
        "watcherId": note.watcher_id,
        "dealId": note.deal_id,
        "title": note.title,
        "body": note.body,
        "read": note.read,
        "createdAt": note.created_at,
        "deal": deal_to_out(deal, store, watcher) if deal else None,
    }


@router.get("", response_model=list[NotificationOut])
def list_notifications(
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    rows = (
        db.query(AppNotification)
        .filter(AppNotification.user_id == user_id)
        .order_by(AppNotification.created_at.desc())
        .all()
    )
    return [_out(n, db) for n in rows]


@router.post("/{notification_id}/read", response_model=NotificationOut)
def mark_read(
    notification_id: str,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    note = (
        db.query(AppNotification)
        .filter(AppNotification.id == notification_id, AppNotification.user_id == user_id)
        .first()
    )
    if note is None:
        raise HTTPException(status_code=404, detail="Notification not found")
    note.read = True
    db.commit()
    db.refresh(note)
    return _out(note, db)
