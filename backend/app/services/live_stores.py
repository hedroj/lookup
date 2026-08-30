from __future__ import annotations

from app.models import Store
from app.services import ebay as ebay_api
from app.services import etsy as etsy_api


def _is_ebay(store: Store) -> bool:
    return store.id == "ebay" or store.domain.lower().startswith("ebay.")


def _is_etsy(store: Store) -> bool:
    return store.id == "etsy" or store.domain.lower().startswith("etsy.")


def has_live_adapter(store: Store) -> bool:
    return _is_ebay(store) or _is_etsy(store)


def configured_live_store_ids() -> list[str]:
    ids: list[str] = []
    if ebay_api.is_configured():
        ids.append("ebay")
    if etsy_api.is_configured():
        ids.append("etsy")
    return ids
