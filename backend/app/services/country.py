from __future__ import annotations

from sqlalchemy.orm import Session

from app.models import UserSettings
from app.services.store_catalog import load_seed


def resolve_country(db: Session, user_id: str, header_country: str | None = None) -> str:
    header = (header_country or "").strip().upper()
    settings = db.get(UserSettings, user_id)
    if header:
        if settings is None:
            settings = UserSettings(user_id=user_id, country=header)
            db.add(settings)
            db.commit()
        elif settings.country != header:
            settings.country = header
            db.commit()
        return header
    if settings and settings.country:
        return settings.country.upper()
    return "US"


def country_list() -> list[dict]:
    return load_seed()["countries"]
