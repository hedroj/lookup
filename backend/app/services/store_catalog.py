from __future__ import annotations

import json
from pathlib import Path

from sqlalchemy import inspect, text
from sqlalchemy.orm import Session

from app.db import engine
from app.models import AppNotification, Deal, Store, StorePreference
from app.services.live_stores import configured_live_store_ids

SEED_PATH = Path(__file__).resolve().parent.parent.parent / "data" / "seed_stores.json"


def load_seed() -> dict:
    return json.loads(SEED_PATH.read_text(encoding="utf-8"))


def migrate_store_columns() -> None:
    inspector = inspect(engine)
    if "stores" not in inspector.get_table_names():
        return
    cols = {column["name"] for column in inspector.get_columns("stores")}
    with engine.begin() as conn:
        if "countries" not in cols:
            conn.execute(text("ALTER TABLE stores ADD COLUMN countries VARCHAR DEFAULT '*'"))
        if "scope" not in cols:
            conn.execute(text("ALTER TABLE stores ADD COLUMN scope VARCHAR DEFAULT 'local'"))
    if "deals" in inspector.get_table_names():
        deal_cols = {column["name"] for column in inspector.get_columns("deals")}
        with engine.begin() as conn:
            if "is_empty" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN is_empty BOOLEAN DEFAULT 0"))
            if "empty_reason" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN empty_reason TEXT DEFAULT ''"))
            if "condition" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN condition VARCHAR DEFAULT ''"))
            if "shipping_label" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN shipping_label VARCHAR DEFAULT ''"))
            if "best_offer" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN best_offer BOOLEAN DEFAULT 0"))
            if "extra_image_urls" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN extra_image_urls TEXT DEFAULT '[]'"))
            if "seller_name" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN seller_name VARCHAR DEFAULT ''"))
            if "source_token" not in deal_cols:
                conn.execute(text("ALTER TABLE deals ADD COLUMN source_token TEXT DEFAULT ''"))
    if "user_settings" in inspector.get_table_names():
        settings_cols = {column["name"] for column in inspector.get_columns("user_settings")}
        with engine.begin() as conn:
            if "last_seen_at" not in settings_cols:
                conn.execute(text("ALTER TABLE user_settings ADD COLUMN last_seen_at DATETIME"))
    if "notifications" in inspector.get_table_names():
        note_cols = {column["name"] for column in inspector.get_columns("notifications")}
        with engine.begin() as conn:
            if "deal_key" not in note_cols:
                conn.execute(
                    text("ALTER TABLE notifications ADD COLUMN deal_key VARCHAR NOT NULL DEFAULT ''")
                )
    if "watchers" in inspector.get_table_names():
        watcher_cols = {column["name"] for column in inspector.get_columns("watchers")}
        with engine.begin() as conn:
            if "match_mode" not in watcher_cols:
                conn.execute(
                    text("ALTER TABLE watchers ADD COLUMN match_mode VARCHAR DEFAULT 'anyKeyword'")
                )
            if "last_scanned_at" not in watcher_cols:
                conn.execute(text("ALTER TABLE watchers ADD COLUMN last_scanned_at DATETIME"))
            if "min_price" not in watcher_cols:
                conn.execute(text("ALTER TABLE watchers ADD COLUMN min_price FLOAT"))
            if "exclude_words" not in watcher_cols:
                conn.execute(
                    text("ALTER TABLE watchers ADD COLUMN exclude_words TEXT NOT NULL DEFAULT ''")
                )
            if "match_either" not in watcher_cols:
                conn.execute(
                    text("ALTER TABLE watchers ADD COLUMN match_either BOOLEAN NOT NULL DEFAULT 0")
                )


def store_matches_country(store: Store, country: str) -> bool:
    code = (country or "US").upper()
    if store.scope == "global" or store.countries == "*":
        return True
    return code in {part.strip().upper() for part in store.countries.split(",") if part.strip()}


def catalog_for_country(db: Session, country: str) -> list[Store]:
    """Stores for this country that have a configured live API.

    Stores without real listings are hidden everywhere; a store appears as soon
    as its API keys are added to `.env`.
    """
    live_ids = set(configured_live_store_ids())
    return [
        store
        for store in db.query(Store).all()
        if store.id in live_ids and store_matches_country(store, country)
    ]


def seed_stores(db: Session) -> None:
    payload = load_seed()
    wanted = {item["id"] for item in payload["stores"]}
    stale_ids = [row.id for row in db.query(Store).all() if row.id not in wanted]
    if stale_ids:
        deal_ids = [d.id for d in db.query(Deal).filter(Deal.store_id.in_(stale_ids)).all()]
        if deal_ids:
            db.query(AppNotification).filter(AppNotification.deal_id.in_(deal_ids)).delete(
                synchronize_session=False
            )
            db.query(Deal).filter(Deal.id.in_(deal_ids)).delete(synchronize_session=False)
        db.query(StorePreference).filter(StorePreference.store_id.in_(stale_ids)).delete(
            synchronize_session=False
        )
        db.query(Store).filter(Store.id.in_(stale_ids)).delete(synchronize_session=False)
        db.flush()

    for item in payload["stores"]:
        countries = ",".join(item.get("countries") or ["*"])
        region = "GLOBAL" if item.get("scope") == "global" else (item.get("countries") or ["US"])[0]
        fields = {
            "name": item["name"],
            "domain": item["domain"],
            "category": item["category"],
            "departments": ",".join(item["departments"]),
            "url": item["url"],
            "region": region,
            "countries": countries,
            "scope": item.get("scope", "local"),
        }
        store = db.get(Store, item["id"])
        if store is None:
            db.add(Store(id=item["id"], **fields))
        else:
            for key, value in fields.items():
                setattr(store, key, value)
    db.commit()
