from __future__ import annotations

from fastapi import APIRouter, Depends, Header, Query
from sqlalchemy.orm import Session

from app.db import get_db
from app.deps import require_user_id
from app.models import StorePreference, new_id
from app.schemas import CountryOut, MonitorStoresIn, StoreOut
from app.serializers import store_to_out
from app.services.country import country_list, resolve_country
from app.services.store_catalog import catalog_for_country

router = APIRouter(prefix="/stores", tags=["stores"])


def _country(
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    x_country: str | None = Header(default=None, alias="X-Country"),
    country: str | None = Query(default=None),
) -> str:
    return resolve_country(db, user_id, country or x_country)


@router.get("/countries", response_model=list[CountryOut])
def list_countries():
    return country_list()


@router.get("", response_model=list[StoreOut])
def list_stores(
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    country: str = Depends(_country),
):
    stores = sorted(
        catalog_for_country(db, country),
        key=lambda s: (s.id != "ebay", s.scope != "global", s.name.lower()),
    )
    prefs = {
        p.store_id: p.monitored
        for p in db.query(StorePreference).filter(StorePreference.user_id == user_id).all()
    }
    return [store_to_out(store, prefs.get(store.id, False)) for store in stores]


@router.put("/monitor", response_model=list[StoreOut])
def set_monitored(
    body: MonitorStoresIn,
    db: Session = Depends(get_db),
    user_id: str = Depends(require_user_id),
    country: str = Depends(_country),
):
    wanted = set(body.storeIds)
    existing = {
        p.store_id: p
        for p in db.query(StorePreference).filter(StorePreference.user_id == user_id).all()
    }
    stores = catalog_for_country(db, country)
    for store in stores:
        pref = existing.get(store.id)
        should = store.id in wanted
        if pref is None:
            db.add(
                StorePreference(
                    id=new_id(),
                    user_id=user_id,
                    store_id=store.id,
                    monitored=should,
                )
            )
        else:
            pref.monitored = should
    db.commit()
    return list_stores(db=db, user_id=user_id, country=country)
