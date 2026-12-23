from __future__ import annotations

import uuid
from datetime import datetime

from sqlalchemy import Boolean, DateTime, Float, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db import Base


def new_id() -> str:
    return str(uuid.uuid4())


class Store(Base):
    __tablename__ = "stores"

    id: Mapped[str] = mapped_column(String, primary_key=True)
    name: Mapped[str] = mapped_column(String, nullable=False)
    domain: Mapped[str] = mapped_column(String, nullable=False)
    category: Mapped[str] = mapped_column(String, nullable=False)
    departments: Mapped[str] = mapped_column(Text, nullable=False, default="")
    url: Mapped[str] = mapped_column(String, nullable=False)
    region: Mapped[str] = mapped_column(String, nullable=False, default="US")
    countries: Mapped[str] = mapped_column(String, nullable=False, default="*")
    scope: Mapped[str] = mapped_column(String, nullable=False, default="local")


class StorePreference(Base):
    __tablename__ = "store_preferences"

    id: Mapped[str] = mapped_column(String, primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(String, index=True, nullable=False)
    store_id: Mapped[str] = mapped_column(ForeignKey("stores.id"), nullable=False)
    monitored: Mapped[bool] = mapped_column(Boolean, default=True)


class Watcher(Base):
    __tablename__ = "watchers"

    id: Mapped[str] = mapped_column(String, primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(String, index=True, nullable=False)
    query: Mapped[str] = mapped_column(String, nullable=False)
    match_mode: Mapped[str] = mapped_column(String, nullable=False, default="anyKeyword")
    max_price: Mapped[float | None] = mapped_column(Float, nullable=True)
    min_price: Mapped[float | None] = mapped_column(Float, nullable=True)
    # Comma-separated. Listings with any of these in the title are skipped.
    exclude_words: Mapped[str] = mapped_column(Text, nullable=False, default="")
    min_discount_percent: Mapped[float] = mapped_column(Float, default=0)
    # True: a deal needs the max price or the discount. False: it needs both.
    match_either: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    store_ids: Mapped[str] = mapped_column(Text, nullable=False, default="")
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.utcnow)
    last_scanned_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)

    deals: Mapped[list["Deal"]] = relationship(back_populates="watcher")


class Deal(Base):
    __tablename__ = "deals"

    id: Mapped[str] = mapped_column(String, primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(String, index=True, nullable=False)
    watcher_id: Mapped[str] = mapped_column(ForeignKey("watchers.id"), nullable=False)
    store_id: Mapped[str] = mapped_column(ForeignKey("stores.id"), nullable=False)
    title: Mapped[str] = mapped_column(String, nullable=False)
    url: Mapped[str] = mapped_column(String, nullable=False)
    image_url: Mapped[str] = mapped_column(String, nullable=False, default="")
    current_price: Mapped[float] = mapped_column(Float, nullable=False)
    original_price: Mapped[float] = mapped_column(Float, nullable=False)
    discount_percent: Mapped[float] = mapped_column(Float, nullable=False)
    score: Mapped[float] = mapped_column(Float, nullable=False)
    is_best: Mapped[bool] = mapped_column(Boolean, default=False)
    is_empty: Mapped[bool] = mapped_column(Boolean, default=False)
    empty_reason: Mapped[str] = mapped_column(Text, nullable=False, default="")
    extra_image_urls: Mapped[str] = mapped_column(Text, nullable=False, default="[]")
    condition: Mapped[str] = mapped_column(String, nullable=False, default="")
    shipping_label: Mapped[str] = mapped_column(String, nullable=False, default="")
    best_offer: Mapped[bool] = mapped_column(Boolean, default=False)
    # Set when one source returns many retailers (Google Shopping).
    seller_name: Mapped[str] = mapped_column(String, nullable=False, default="")
    source_token: Mapped[str] = mapped_column(Text, nullable=False, default="")
    found_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.utcnow)

    watcher: Mapped["Watcher"] = relationship(back_populates="deals")
    store: Mapped["Store"] = relationship()


class AppNotification(Base):
    __tablename__ = "notifications"

    id: Mapped[str] = mapped_column(String, primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(String, index=True, nullable=False)
    watcher_id: Mapped[str] = mapped_column(ForeignKey("watchers.id"), nullable=False)
    deal_id: Mapped[str] = mapped_column(ForeignKey("deals.id"), nullable=False)
    # Finds the deal again after a scan has replaced it.
    deal_key: Mapped[str] = mapped_column(String, nullable=False, default="")
    title: Mapped[str] = mapped_column(String, nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    read: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=datetime.utcnow)

    deal: Mapped["Deal"] = relationship()


class KnownDeal(Base):
    """A deal the watcher's owner has already been told about."""

    __tablename__ = "known_deals"

    watcher_id: Mapped[str] = mapped_column(ForeignKey("watchers.id"), primary_key=True)
    key: Mapped[str] = mapped_column(String, primary_key=True)
    price: Mapped[float] = mapped_column(Float, nullable=False)
    last_seen_at: Mapped[datetime] = mapped_column(DateTime, nullable=False)


class SearchCache(Base):
    """Last response for one metered search."""

    __tablename__ = "search_cache"

    key: Mapped[str] = mapped_column(String, primary_key=True)
    items: Mapped[str] = mapped_column(Text, nullable=False, default="[]")
    fetched_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    failed_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    failure: Mapped[str] = mapped_column(Text, nullable=False, default="")


class SearchCall(Base):
    """One metered search, kept to enforce the monthly limit."""

    __tablename__ = "search_calls"

    id: Mapped[str] = mapped_column(String, primary_key=True, default=new_id)
    called_at: Mapped[datetime] = mapped_column(DateTime, index=True, nullable=False)


class UserSettings(Base):
    __tablename__ = "user_settings"

    user_id: Mapped[str] = mapped_column(String, primary_key=True)
    country: Mapped[str] = mapped_column(String, nullable=False, default="US")
    last_seen_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)


class Invite(Base):
    """One person's private link. Only a hash of its key is kept."""

    __tablename__ = "invites"

    id: Mapped[str] = mapped_column(String, primary_key=True, default=new_id)
    name: Mapped[str] = mapped_column(String, nullable=False)
    user_id: Mapped[str] = mapped_column(String, unique=True, nullable=False)
    key_hash: Mapped[str] = mapped_column(String, unique=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, nullable=False)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
