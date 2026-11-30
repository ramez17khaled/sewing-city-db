"""Database access: one MySQL connection per HTTP request."""
import os

import pymysql
from flask import g


def config():
    extra = {}
    if os.environ.get("DB_SSL_CA"):
        # encrypted and verified connection to a MySQL server on another machine
        extra["ssl"] = {"ca": os.environ["DB_SSL_CA"]}
    return {
        **extra,
        "host": os.environ.get("DB_HOST", "localhost"),
        "port": int(os.environ.get("DB_PORT", "3306")),
        "user": os.environ.get("DB_USER", "sc_web"),
        "password": os.environ.get("DB_PASSWORD", ""),
        "database": os.environ.get("DB_NAME", "sewing_city"),
        "charset": "utf8mb4",
        "cursorclass": pymysql.cursors.DictCursor,
        "autocommit": True,
        "connect_timeout": 10,
    }


def get_db():
    if "db" not in g:
        conn = pymysql.connect(**config())
        with conn.cursor() as cur:
            cur.execute("SET NAMES utf8mb4 COLLATE utf8mb4_0900_ai_ci")
        g.db = conn
    return g.db


def close_db(_exc=None):
    conn = g.pop("db", None)
    if conn is not None:
        conn.close()


def set_app_user(login):
    """Login of the web user, written in the audit log by the triggers."""
    with get_db().cursor() as cur:
        cur.execute("SET @app_user = %s", (login,))


def query(sql, params=None):
    with get_db().cursor() as cur:
        cur.execute(sql, params or ())
        return cur.fetchall()


def one(sql, params=None):
    rows = query(sql, params)
    return rows[0] if rows else None


def execute(sql, params=None):
    """Runs an INSERT / UPDATE and returns (rowcount, lastrowid)."""
    with get_db().cursor() as cur:
        count = cur.execute(sql, params or ())
        return count, cur.lastrowid
