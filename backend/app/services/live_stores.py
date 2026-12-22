from __future__ import annotations

from app.models import Store
from app.services import bestbuy as bestbuy_api
from app.services import ebay as ebay_api
from app.services import etsy as etsy_api
from app.services import google_shopping as google_api
from app.services import walmart as walmart_api


def _is_ebay(store: Store) -> bool:
    return store.id == "ebay" or store.domain.lower().startswith("ebay.")


def _is_etsy(store: Store) -> bool:
    return store.id == "etsy" or store.domain.lower().startswith("etsy.")


def _is_walmart_us(store: Store) -> bool:
    return store.id == "walmart-us" or store.domain.lower() == "walmart.com"


def _is_bestbuy_us(store: Store) -> bool:
    return store.id == "bestbuy-us" or store.domain.lower() == "bestbuy.com"


def has_live_adapter(store: Store) -> bool:
    return (
        _is_ebay(store)
        or _is_etsy(store)
        or _is_walmart_us(store)
        or _is_bestbuy_us(store)
        or store.id == google_api.STORE_ID
    )


def configured_live_store_ids() -> list[str]:
    ids: list[str] = []
    if ebay_api.is_configured():
        ids.append("ebay")
    if etsy_api.is_configured():
        ids.append("etsy")
    if walmart_api.is_configured():
        ids.append("walmart-us")
    if bestbuy_api.is_configured():
        ids.append("bestbuy-us")
    if google_api.is_configured():
        ids.append(google_api.STORE_ID)
    return ids
