"""Manage invite links. Run from the backend folder:

python scripts/invites.py add "Sam"
python scripts/invites.py list
python scripts/invites.py renew <id>
python scripts/invites.py revoke <id>
"""

import argparse
import sys
from pathlib import Path

from dotenv import load_dotenv

BACKEND = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND))
load_dotenv(BACKEND / ".env", override=True)

from app.db import Base, SessionLocal, engine  # noqa: E402
from app.models import Invite, UserSettings  # noqa: E402
from app.services import invites  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description="Manage Lookup invite links.")
    commands = parser.add_subparsers(dest="command", required=True)
    add = commands.add_parser("add", help="create a link for one person")
    add.add_argument("name")
    add.add_argument("--user-id", help="give the link an existing user's watchers")
    commands.add_parser("list", help="show everyone who has been invited")
    for name, text in (
        ("renew", "replace a link; the old one stops working"),
        ("revoke", "stop a link and that person's scans"),
    ):
        commands.add_parser(name, help=text).add_argument("id")
    args = parser.parse_args()

    Base.metadata.create_all(engine)
    with SessionLocal() as db:
        try:
            if args.command == "list":
                for invite in db.query(Invite).order_by(Invite.created_at):
                    settings = db.get(UserSettings, invite.user_id)
                    seen = settings.last_seen_at if settings else None
                    state = "revoked" if invite.revoked_at else "active"
                    last = f"last seen {seen:%Y-%m-%d}" if seen else "not seen yet"
                    print(f"{invite.id}  {invite.name}  {state}  {last}")
                return 0
            if args.command == "revoke":
                print(f"{invites.revoke(db, args.id).name}'s link no longer works.")
                return 0
            if args.command == "add":
                invite, key = invites.create(db, args.name, args.user_id)
            else:
                invite, key = invites.renew(db, args.id)
        except invites.InviteProblem as exc:
            print(exc, file=sys.stderr)
            return 1
        print(f"Private link for {invite.name}. It is shown only once:")
        print(invites.link(key))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
