"""QAZ TRAIL PRO: paid mode switch and PRO codes for the tablet and the website.

* Paid mode off (default): every client treats PRO features as free.
* Paid mode on: iPhone uses its App Store subscription; tablet and website use a
  PRO code issued in the admin panel. A code activates a device and yields a
  device token; only hashes of codes and tokens are stored.
"""
import hashlib
import os
import re
import secrets
import sqlite3
import time
from contextlib import closing, contextmanager
from fastapi import APIRouter, HTTPException, Request, Response
from pydantic import BaseModel, ConfigDict, Field

router = APIRouter()
ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # no 0/O, 1/I


@contextmanager
def db():
    path = os.environ.get("QAZ_PRO_DB", "/srv/qaz-trail/staging/admin-uploads/pro.sqlite")
    with closing(sqlite3.connect(path, timeout=5)) as conn, conn:
        conn.row_factory = sqlite3.Row
        conn.execute("CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at REAL NOT NULL, updated_by TEXT NOT NULL)")
        conn.execute("""CREATE TABLE IF NOT EXISTS codes (
            id TEXT PRIMARY KEY, code_hash TEXT UNIQUE NOT NULL, hint TEXT NOT NULL,
            label TEXT NOT NULL, created_at REAL NOT NULL, expires_at REAL,
            max_devices INTEGER NOT NULL, revoked_at REAL)""")
        conn.execute("""CREATE TABLE IF NOT EXISTS activations (
            token_hash TEXT PRIMARY KEY, code_id TEXT NOT NULL, device TEXT NOT NULL,
            platform TEXT NOT NULL, created_at REAL NOT NULL, seen_at REAL NOT NULL,
            UNIQUE(code_id, device))""")
        conn.execute("CREATE TABLE IF NOT EXISTS attempts (client TEXT PRIMARY KEY, window INTEGER NOT NULL, count INTEGER NOT NULL)")
        yield conn


def digest(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()


def normalize(code: str) -> str:
    return re.sub(r"[^A-Z0-9]", "", code.upper())


def paid_mode(conn) -> bool:
    row = conn.execute("SELECT value FROM settings WHERE key='paid'").fetchone()
    return bool(row and row["value"] == "1")


def code_active(row, now) -> bool:
    return row is not None and row["revoked_at"] is None and (row["expires_at"] is None or row["expires_at"] > now)


# ---------- public API (website, tablet, iPhone) ----------

class Activate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    code: str = Field(min_length=4, max_length=40)
    device: str = Field(pattern=r"^[A-Za-z0-9_-]{8,64}$")
    platform: str = Field(pattern=r"^(web|android|ios)$")


@router.get("/v1/pro/status")
def status(response: Response, request: Request, device: str | None = None):
    """Paid mode and, with X-Qaz-Pro token plus device, whether this device has PRO."""
    response.headers["Cache-Control"] = "no-store"
    token = request.headers.get("x-qaz-pro", "")
    now = time.time()
    with db() as conn:
        paid = paid_mode(conn)
        result = {"paid": paid, "pro": not paid, "until": None}
        if paid and token and device and len(token) <= 128:
            row = conn.execute("""SELECT c.* FROM activations a JOIN codes c ON c.id=a.code_id
                                  WHERE a.token_hash=? AND a.device=?""", (digest(token), device)).fetchone()
            if code_active(row, now):
                conn.execute("UPDATE activations SET seen_at=? WHERE token_hash=?", (now, digest(token)))
                result.update(pro=True, until=row["expires_at"])
    return result


@router.post("/v1/pro/activate")
def activate(body: Activate, request: Request, response: Response):
    response.headers["Cache-Control"] = "no-store"
    # nginx sets X-Real-IP (overwriting any client value); behind it request.client is 127.0.0.1.
    client = (request.headers.get("x-real-ip") or (request.client.host if request.client else "unknown"))[:64]
    now = time.time()
    window = int(now // 600)
    with db() as conn:
        conn.execute("BEGIN IMMEDIATE")
        row = conn.execute("SELECT window,count FROM attempts WHERE client=?", (client,)).fetchone()
        count = row["count"] + 1 if row and row["window"] == window else 1
        conn.execute("INSERT INTO attempts VALUES(?,?,?) ON CONFLICT(client) DO UPDATE SET window=excluded.window,count=excluded.count", (client, window, count))
        conn.commit()
        if count > 10:
            raise HTTPException(429, "Слишком много попыток. Подождите 10 минут.")
        code = conn.execute("SELECT * FROM codes WHERE code_hash=?", (digest(normalize(body.code)),)).fetchone()
        if not code_active(code, now):
            raise HTTPException(403, "Код не найден, отозван или истёк.")
        conn.execute("BEGIN IMMEDIATE")
        existing = conn.execute("SELECT token_hash FROM activations WHERE code_id=? AND device=?", (code["id"], body.device)).fetchone()
        used = conn.execute("SELECT COUNT(*) FROM activations WHERE code_id=?", (code["id"],)).fetchone()[0]
        if not existing and used >= code["max_devices"]:
            raise HTTPException(409, "Код уже использован на максимальном числе устройств.")
        token = secrets.token_urlsafe(32)
        if existing:
            conn.execute("UPDATE activations SET token_hash=?,seen_at=?,platform=? WHERE code_id=? AND device=?",
                         (digest(token), now, body.platform, code["id"], body.device))
        else:
            conn.execute("INSERT INTO activations VALUES(?,?,?,?,?,?)", (digest(token), code["id"], body.device, body.platform, now, now))
        return {"token": token, "until": code["expires_at"], "label": code["label"]}


# ---------- admin API (admin.qaztrail.kz only) ----------

def private(request: Request, mutation=False):
    if request.headers.get("x-qaz-admin") != "1" or not request.headers.get("x-qaz-user"):
        raise HTTPException(403, "Admin gateway required")
    if mutation and (request.headers.get("origin") != "https://admin.qaztrail.kz" or request.headers.get("x-qaz-action") != "pro"):
        raise HTTPException(403, "Invalid action origin")
    return request.headers.get("x-qaz-user", "admin")[:64]


class Mode(BaseModel):
    model_config = ConfigDict(extra="forbid")
    paid: bool


class NewCode(BaseModel):
    model_config = ConfigDict(extra="forbid")
    label: str = Field(min_length=1, max_length=80)
    days: int | None = Field(default=None, ge=1, le=3660)
    max_devices: int = Field(default=1, ge=1, le=20)


@router.get("/ops/v2/pro")
def overview(request: Request):
    private(request)
    now = time.time()
    with db() as conn:
        setting = conn.execute("SELECT * FROM settings WHERE key='paid'").fetchone()
        rows = conn.execute("""SELECT c.*, (SELECT COUNT(*) FROM activations a WHERE a.code_id=c.id) used,
                                      (SELECT MAX(seen_at) FROM activations a WHERE a.code_id=c.id) seen
                               FROM codes c ORDER BY c.created_at DESC LIMIT 500""").fetchall()
        return {
            "paid": paid_mode(conn),
            "changed_at": setting["updated_at"] if setting else None,
            "changed_by": setting["updated_by"] if setting else None,
            "codes": [{"id": r["id"], "hint": r["hint"], "label": r["label"], "created_at": r["created_at"],
                       "expires_at": r["expires_at"], "max_devices": r["max_devices"], "used": r["used"],
                       "seen_at": r["seen"], "revoked": r["revoked_at"] is not None,
                       "active": code_active(r, now)} for r in rows],
        }


@router.put("/ops/v2/pro/mode")
def set_mode(body: Mode, request: Request):
    user = private(request, True)
    with db() as conn:
        conn.execute("INSERT INTO settings VALUES('paid',?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at,updated_by=excluded.updated_by",
                     ("1" if body.paid else "0", time.time(), user))
    return {"paid": body.paid}


@router.post("/ops/v2/pro/codes", status_code=201)
def create_code(body: NewCode, request: Request):
    private(request, True)
    raw = "".join(secrets.choice(ALPHABET) for _ in range(12))
    now = time.time()
    with db() as conn:
        code_id = secrets.token_hex(8)
        conn.execute("INSERT INTO codes VALUES(?,?,?,?,?,?,?,NULL)",
                     (code_id, digest(raw), raw[-4:], body.label.strip(), now,
                      now + body.days * 86400 if body.days else None, body.max_devices))
    # The full code is shown once; only its hash is stored.
    return {"id": code_id, "code": "-".join(raw[i:i + 4] for i in range(0, 12, 4))}


@router.post("/ops/v2/pro/codes/{code_id}/revoke")
def revoke(code_id: str, request: Request):
    private(request, True)
    if not re.fullmatch(r"[a-f0-9]{16}", code_id):
        raise HTTPException(404, "Code not found")
    with db() as conn:
        if conn.execute("UPDATE codes SET revoked_at=? WHERE id=? AND revoked_at IS NULL", (time.time(), code_id)).rowcount == 0:
            raise HTTPException(404, "Code not found")
    return {"revoked": code_id}
