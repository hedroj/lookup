from __future__ import annotations

from datetime import datetime, timezone
from typing import Annotated

from pydantic import AfterValidator, BaseModel, Field


def _as_utc(value: datetime) -> datetime:
    return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value


# Times are stored as UTC without a zone. Marking them lets the app show local time.
UtcDatetime = Annotated[datetime, AfterValidator(_as_utc)]


class StoreOut(BaseModel):
    id: str
    name: str
    domain: str
    category: str
    departments: list[str]
    url: str
    region: str
    countries: list[str]
    scope: str
    monitored: bool = False
    initials: str

    model_config = {"from_attributes": True}


class MonitorStoresIn(BaseModel):
    storeIds: list[str] = Field(default_factory=list)


class WatcherIn(BaseModel):
    query: str
    matchMode: str = "fullSentence"
    maxPrice: float | None = None
    minDiscountPercent: float = 0
    # An app that does not send these keeps the current setting.
    matchEither: bool | None = None
    minPrice: float | None = Field(default=None, ge=0)
    excludeWords: list[str] = Field(default_factory=list)
    storeIds: list[str] = Field(default_factory=list)
    active: bool = True


class WatcherOut(BaseModel):
    id: str
    query: str
    matchMode: str = "anyKeyword"
    maxPrice: float | None
    minDiscountPercent: float
    matchEither: bool = False
    minPrice: float | None = None
    excludeWords: list[str] = Field(default_factory=list)
    storeIds: list[str]
    active: bool
    createdAt: UtcDatetime
    lastScannedAt: UtcDatetime | None = None
    dealCount: int = 0


class DealOut(BaseModel):
    id: str
    watcherId: str
    watcherQuery: str
    storeId: str
    storeName: str
    storeDomain: str
    title: str
    url: str
    imageUrl: str
    currentPrice: float
    originalPrice: float
    discountPercent: float
    score: float
    isBest: bool
    isEmpty: bool = False
    emptyReason: str = ""
    maxPrice: float | None = None
    minDiscountPercent: float = 0
    matchEither: bool = False
    minPrice: float | None = None
    foundAt: UtcDatetime
    ebayEnv: str | None = None
    condition: str = ""
    shippingLabel: str = ""
    bestOffer: bool = False
    extraImageUrls: list[str] = Field(default_factory=list)


class StoreLinkOut(BaseModel):
    url: str


class ScanResult(BaseModel):
    watcherId: str
    dealsFound: int
    notificationsCreated: int
    deals: list[DealOut]


class NotificationOut(BaseModel):
    id: str
    watcherId: str
    dealId: str
    title: str
    body: str
    read: bool
    createdAt: UtcDatetime
    deal: DealOut | None = None


class CountryOut(BaseModel):
    code: str
    name: str


class SettingsIn(BaseModel):
    country: str


class SettingsOut(BaseModel):
    country: str
