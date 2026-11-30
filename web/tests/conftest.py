"""
Test configuration. The tests need the database installed WITH the demo data:

    scripts/install.sh --sample --app-password <pwd>
    cd web && DB_USER=sc_web DB_PASSWORD=<pwd> python -m pytest

They run against the real MySQL database (as the limited sc_web account),
so they also check that the application role has enough privileges.
"""
import os
import secrets
import sys

import pytest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

os.environ.setdefault("SECRET_KEY", "test-secret-key-0123456789-abcdefghijklmnop")
os.environ.setdefault("SC_ADMIN_LOGIN", "ci.admin")
os.environ.setdefault("SC_ADMIN_PASSWORD", "Bootstrap-2026-pw")
os.environ.setdefault("SC_IP_MAX_ATTEMPTS", "100000")

from app import app as flask_app  # noqa: E402
import auth  # noqa: E402

PASSWORD = "Test-password-2026"


class Session:
    """A browser: its own cookies, CSRF token and helpers."""

    def __init__(self):
        self.client = flask_app.test_client()
        self.csrf = self.client.get("/api/auth/csrf").get_json()["token"]

    def _headers(self):
        return {"X-CSRF-Token": self.csrf}

    def get(self, path):
        return self.client.get(path)

    def post(self, path, json=None, csrf=True):
        return self.client.post(path, json=json or {}, headers=self._headers() if csrf else {})

    def patch(self, path, json=None):
        return self.client.patch(path, json=json or {}, headers=self._headers())

    def put(self, path, json=None):
        return self.client.put(path, json=json or {}, headers=self._headers())

    def login(self, login, password):
        r = self.post("/api/auth/login", {"login": login, "password": password})
        if r.status_code == 200:
            self.csrf = r.get_json()["csrf"]
        return r


def unique(prefix):
    return f"{prefix}.{secrets.token_hex(3)}"


def make_user(role, must_change=False, num_emp=None):
    """Creates an account directly in the database."""
    login = unique(role.lower())
    with flask_app.app_context():
        auth.create_user(login, f"Test {role}", role, PASSWORD, num_emp=num_emp,
                         must_change=must_change, created_by="pytest")
    return login


@pytest.fixture
def session():
    return Session()


@pytest.fixture
def admin():
    s = Session()
    assert s.login(make_user("ADMIN"), PASSWORD).status_code == 200
    return s


@pytest.fixture
def login_as():
    def _login(role):
        s = Session()
        login = make_user(role)
        assert s.login(login, PASSWORD).status_code == 200
        s.username = login
        return s
    return _login
