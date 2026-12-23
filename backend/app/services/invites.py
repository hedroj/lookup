"""Private invite links. The key in a link is what signs a person in.

Only a hash of each key is stored, so a link is shown once and can be replaced
but not looked up again.
"""

from __future__ import annotations

import hashlib
import os
import secrets
from datetime import datetime

from sqlalchemy.orm import Session

from app.models import Invite, UserSettings, new_id


class InviteProblem(Exception):
    """The message is safe to show."""


def are_required() -> bool:
    """On unless switched off, so a server put online is never left open by mistake."""
    return os.getenv("REQUIRE_INVITES", "true").strip().lower() not in {"0", "false", "no"}


def _hash(key: str) -> str:
    return hashlib.sha256(key.encode()).hexdigest()


def link(key: str) -> str:
    # Browsers do not send the part after "#", so the key stays out of web server logs.
    app_url = os.getenv("APP_URL", "").strip() or "http://127.0.0.1:5173"
    return f"{app_url.rstrip('/')}/#/invite/{key}"


def find(db: Session, key: str) -> Invite | None:
    """The working invite for this key, if there is one."""
    return (
        db.query(Invite)
        .filter(Invite.key_hash == _hash(key), Invite.revoked_at.is_(None))
        .first()
    )


def create(db: Session, name: str, user_id: str | None = None) -> tuple[Invite, str]:
    """A new invite and its key. user_id hands over the watchers of an existing user."""
    name = " ".join(name.split())
    if not name:
        raise InviteProblem("The invite needs a name.")
    user_id = (user_id or "").strip() or new_id()
    if db.query(Invite).filter(Invite.user_id == user_id).first():
        raise InviteProblem("That user already has an invite. Renew it instead.")
    key = secrets.token_urlsafe(32)
    invite = Invite(name=name, user_id=user_id, key_hash=_hash(key), created_at=datetime.utcnow())
    db.add(invite)
    db.commit()
    return invite, key


def _get(db: Session, invite_id: str) -> Invite:
    invite = db.get(Invite, invite_id)
    if invite is None:
        raise InviteProblem("There is no invite with that id.")
    return invite


def renew(db: Session, invite_id: str) -> tuple[Invite, str]:
    """Replace the key. The old link stops working, and the watchers are kept."""
    invite = _get(db, invite_id)
    key = secrets.token_urlsafe(32)
    invite.key_hash = _hash(key)
    invite.revoked_at = None
    db.commit()
    return invite, key


def revoke(db: Session, invite_id: str) -> Invite:
    """Stop the link and the person's background scans. Their watchers are kept."""
    invite = _get(db, invite_id)
    invite.revoked_at = invite.revoked_at or datetime.utcnow()
    settings = db.get(UserSettings, invite.user_id)
    if settings is not None:
        settings.last_seen_at = None
    db.commit()
    return invite
