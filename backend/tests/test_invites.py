import unittest
from datetime import datetime
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.db import Base, get_db
from app.main import app
from app.models import Invite, UserSettings, Watcher
from app.services import background_scans, invites


class InvitesTest(unittest.TestCase):
    def setUp(self) -> None:
        engine = create_engine(
            "sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool
        )
        Base.metadata.create_all(engine)
        self.db = sessionmaker(bind=engine, autoflush=False)()
        self.addCleanup(engine.dispose)
        self.addCleanup(self.db.close)
        app.dependency_overrides[get_db] = lambda: self.db
        self.addCleanup(app.dependency_overrides.clear)
        env = patch.dict("os.environ", {"APP_URL": "https://lookup.example/"})
        env.start()
        self.addCleanup(env.stop)
        invites.os.environ.pop("REQUIRE_INVITES", None)
        # Without "with", the app's startup (real database, scans) does not run.
        self.client = TestClient(app)

    def _get(self, path: str, key: str | None = None, **headers):
        if key:
            headers["Authorization"] = f"Bearer {key}"
        return self.client.get(path, headers=headers)

    def _watcher(self, user_id: str, name: str) -> None:
        self.db.add(Watcher(
            id=name, user_id=user_id, query=name, min_discount_percent=0, store_ids="",
            active=True, created_at=datetime.utcnow(),
        ))
        self.db.commit()

    def test_every_route_refuses_people_without_an_invite(self) -> None:
        self._watcher("victim", "tv")
        checked = 0
        for path, methods in self.client.get("/openapi.json").json()["paths"].items():
            if path == "/health":
                continue
            for method in methods:
                url = path.replace("{", "").replace("}", "")
                for headers in ({}, {"X-User-Id": "victim"}, {"Authorization": "Bearer wrong"}):
                    res = self.client.request(method, url, headers=headers, json={})
                    self.assertEqual(res.status_code, 401, (method, path, headers))
                    checked += 1
        self.assertGreater(checked, 30)

    def test_a_key_opens_only_its_own_watchers(self) -> None:
        sam, sam_key = invites.create(self.db, "Sam")
        _, kim_key = invites.create(self.db, "Kim", "existing")
        self._watcher(sam.user_id, "lamp")
        self._watcher("existing", "tv")
        self.assertEqual(self._get("/me", sam_key).json(), {"name": "Sam"})
        res = self._get("/watchers", sam_key, **{"X-User-Id": "existing"})
        self.assertEqual([w["query"] for w in res.json()], ["lamp"])
        self.assertEqual([w["query"] for w in self._get("/watchers", kim_key).json()], ["tv"])
        with self.assertRaises(invites.InviteProblem):
            invites.create(self.db, "Again", "existing")

    def test_only_a_hash_is_stored_and_the_link_hides_the_key(self) -> None:
        invite, key = invites.create(self.db, "Sam")
        self.assertNotIn(key, [getattr(invite, c.name) for c in Invite.__table__.columns])
        self.assertEqual(invites.link(key), f"https://lookup.example/#/invite/{key}")

    def test_revoking_stops_the_link_and_the_scans(self) -> None:
        invite, key = invites.create(self.db, "Sam")
        self._watcher(invite.user_id, "lamp")
        self._get("/watchers", key)
        self.assertIsNotNone(background_scans.next_due(self.db, datetime.utcnow()))
        invites.revoke(self.db, invite.id)
        self.assertEqual(self._get("/watchers", key).status_code, 401)
        self.assertIsNone(background_scans.next_due(self.db, datetime.utcnow()))
        _, new_key = invites.renew(self.db, invite.id)
        self.assertEqual(self._get("/watchers", key).status_code, 401)
        self.assertEqual(len(self._get("/watchers", new_key).json()), 1)
        self.assertIsNotNone(self.db.get(UserSettings, invite.user_id).last_seen_at)

    def test_health_shows_details_only_to_invited_people(self) -> None:
        _, key = invites.create(self.db, "Sam")
        self.assertEqual(self._get("/health").json(), {"ok": True})
        self.assertIn("googleShopping", self._get("/health", key).json())

    def test_invites_can_be_off_on_your_own_computer(self) -> None:
        with patch.dict("os.environ", {"REQUIRE_INVITES": "false"}):
            self.assertEqual(self._get("/watchers", **{"X-User-Id": "me"}).status_code, 200)
            self.assertEqual(self._get("/watchers").status_code, 400)
            self.assertEqual(
                self._get("/watchers", "wrong", **{"X-User-Id": "me"}).status_code, 401
            )
        for value in ("", "true", "yes", "typo"):
            with patch.dict("os.environ", {"REQUIRE_INVITES": value}):
                self.assertTrue(invites.are_required(), value)


if __name__ == "__main__":
    unittest.main()
