from __future__ import annotations

from fastapi import Depends, Header, HTTPException
from sqlalchemy.orm import Session

from app.db import get_db
from app.models import Invite
from app.services import invites


def optional_invite(
    db: Session = Depends(get_db),
    authorization: str | None = Header(default=None),
) -> Invite | None:
    scheme, _, key = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not key.strip():
        return None
    return invites.find(db, key.strip())


def require_user_id(
    invite: Invite | None = Depends(optional_invite),
    authorization: str | None = Header(default=None),
    x_user_id: str | None = Header(default=None, alias="X-User-Id"),
) -> str:
    if invite is not None:
        return invite.user_id
    # A link that stopped working never falls back to the unchecked X-User-Id.
    if authorization or invites.are_required():
        raise HTTPException(
            status_code=401,
            detail="A working invite is required",
            headers={"WWW-Authenticate": "Bearer"},
        )
    if not x_user_id or not x_user_id.strip():
        raise HTTPException(status_code=400, detail="X-User-Id header is required")
    return x_user_id.strip()
