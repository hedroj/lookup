from __future__ import annotations

from fastapi import APIRouter, Depends, Header
from sqlalchemy.orm import Session

from app.db import get_db
from app.deps import require_user_id
from app.models import UserSettings
from app.schemas import SettingsIn, SettingsOut
from app.services.country import resolve_country

router = APIRouter(prefix="/settings", tags=["settings"])


@router.get("", response_model=SettingsOut)
def get_settings(
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    x_country: str | None = Header(default=None, alias="X-Country"),
):
    return {"country": resolve_country(db, user_id, x_country)}


@router.put("", response_model=SettingsOut)
def put_settings(
    body: SettingsIn,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
):
    code = body.country.strip().upper() or "US"
    settings = db.get(UserSettings, user_id)
    if settings is None:
        settings = UserSettings(user_id=user_id, country=code)
        db.add(settings)
    else:
        settings.country = code
    db.commit()
    return {"country": settings.country}
