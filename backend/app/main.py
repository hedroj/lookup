from __future__ import annotations

from pathlib import Path

from dotenv import load_dotenv
from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import Session

from app.db import Base, SessionLocal, engine, get_db
from app.routers import deals, notifications, settings, stores, watchers
from app.services import background_scans
from app.services.bestbuy import status as bestbuy_status
from app.services.ebay import status as ebay_status
from app.services.etsy import status as etsy_status
from app.services.google_shopping import status as google_shopping_status
from app.services.walmart import status as walmart_status
from app.services.live_stores import configured_live_store_ids
from app.services.store_catalog import migrate_store_columns, seed_stores

load_dotenv(Path(__file__).resolve().parent.parent / ".env", override=True)

app = FastAPI(title="Lookup API", version="0.1.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(stores.router)
app.include_router(settings.router)
app.include_router(watchers.router)
app.include_router(deals.router)
app.include_router(notifications.router)


@app.on_event("startup")
def startup() -> None:
    Base.metadata.create_all(bind=engine)
    migrate_store_columns()
    db = SessionLocal()
    try:
        seed_stores(db)
    finally:
        db.close()
    background_scans.start()


@app.on_event("shutdown")
def shutdown() -> None:
    background_scans.stop()


@app.get("/health")
def health(db: Session = Depends(get_db)) -> dict:
    return {
        "ok": True,
        "ebay": ebay_status(),
        "etsy": etsy_status(),
        "walmart": walmart_status(),
        "bestbuy": bestbuy_status(),
        "googleShopping": google_shopping_status(db),
        "backgroundScans": background_scans.status(),
        "liveStoreIds": configured_live_store_ids(),
    }

