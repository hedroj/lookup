"""Scans active watchers on a schedule, so deals are found while the app is closed.

Runs in one thread inside the API. Run a single API process, or each one would scan.
"""

from __future__ import annotations

import os
import threading
from datetime import datetime, timedelta
from typing import Any

from sqlalchemy.orm import Session

from app.db import SessionLocal
from app.models import UserSettings, Watcher
from app.services.deal_engine import scan_watcher

# Watchers pause when their owner has not opened the app for this long.
_AWAY_AFTER = timedelta(days=14)
_SEEN_PRECISION = timedelta(hours=1)
_RETRY_AFTER_FAILURE = timedelta(minutes=15)
_PAUSE_BETWEEN_SCANS = 5
_CHECK_EVERY = 30

_stop = threading.Event()
_thread: threading.Thread | None = None
_retry_at: dict[str, datetime] = {}
_last_scan_at: datetime | None = None


def is_enabled() -> bool:
    return os.getenv("BACKGROUND_SCANS", "true").strip().lower() not in {"0", "false", "no"}


def scan_every() -> timedelta:
    try:
        minutes = int(os.getenv("SCAN_INTERVAL_MINUTES", "120"))
    except ValueError:
        minutes = 120
    return timedelta(minutes=max(minutes, 15))


def status() -> dict[str, Any]:
    return {
        "running": _thread is not None and _thread.is_alive(),
        "intervalMinutes": int(scan_every().total_seconds() // 60),
        "lastScanAt": f"{_last_scan_at.isoformat()}Z" if _last_scan_at else None,
    }


def mark_seen(db: Session, user_id: str, country: str | None = None) -> None:
    """Record that the user opened the app, which keeps their watchers scanned."""
    now = datetime.utcnow()
    settings = db.get(UserSettings, user_id)
    if settings is None:
        settings = UserSettings(user_id=user_id, country=(country or "US").strip().upper() or "US")
        db.add(settings)
    elif settings.last_seen_at and now - settings.last_seen_at < _SEEN_PRECISION:
        return
    settings.last_seen_at = now
    db.commit()


def next_due(db: Session, now: datetime) -> Watcher | None:
    """The watcher that has waited longest, or None if all are up to date."""
    waiting = [watcher_id for watcher_id, at in _retry_at.items() if at > now]
    return (
        db.query(Watcher)
        .join(UserSettings, UserSettings.user_id == Watcher.user_id)
        .filter(
            Watcher.active.is_(True),
            UserSettings.last_seen_at > now - _AWAY_AFTER,
            Watcher.last_scanned_at.is_(None) | (Watcher.last_scanned_at <= now - scan_every()),
            Watcher.id.not_in(waiting),
        )
        .order_by(Watcher.last_scanned_at.asc().nulls_first(), Watcher.created_at)
        .first()
    )


def run_once(db: Session) -> bool:
    """Scan one watcher that is due. Returns False if there was none."""
    global _last_scan_at
    now = datetime.utcnow()
    watcher = next_due(db, now)
    if watcher is None:
        return False
    watcher_id = watcher.id
    # Cleared on success. A scan that saves nothing would otherwise repeat at once.
    _retry_at[watcher_id] = now + _RETRY_AFTER_FAILURE
    try:
        deals, alerts = scan_watcher(db, watcher)
    except Exception as exc:
        db.rollback()
        print(f"Background scan of {watcher_id} failed: {type(exc).__name__}")
        return True
    _last_scan_at = datetime.utcnow()
    if deals:
        _retry_at.pop(watcher_id, None)
    found = sum(not deal.is_empty for deal in deals)
    print(f"Background scan of {watcher_id}: {found} deals, {alerts} new alerts")
    return True


def _run() -> None:
    while not _stop.is_set():
        scanned = False
        try:
            with SessionLocal() as db:
                scanned = run_once(db)
        except Exception as exc:
            print(f"Background scans hit a problem: {type(exc).__name__}")
        _stop.wait(_PAUSE_BETWEEN_SCANS if scanned else _CHECK_EVERY)


def start() -> None:
    global _thread
    if not is_enabled() or (_thread is not None and _thread.is_alive()):
        return
    _stop.clear()
    _thread = threading.Thread(target=_run, name="background-scans", daemon=True)
    _thread.start()


def stop() -> None:
    _stop.set()
