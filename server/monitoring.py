"""Opt-in safety monitoring. Latest position only; no background history."""
import hashlib
import hmac
import os
import secrets
import sqlite3
import time
from contextlib import contextmanager
from typing import Literal
from fastapi import APIRouter, Header, HTTPException, Response
from pydantic import BaseModel, Field, ConfigDict

router = APIRouter(prefix="/v1/monitoring")
CONSENT_VERSION = "safety-location-v1"

@contextmanager
def db():
    path = os.environ.get("QAZ_MONITOR_DB")
    if not path:
        raise HTTPException(503, "Monitoring storage not configured")
    with sqlite3.connect(path, timeout=5) as conn:
        conn.row_factory = sqlite3.Row
        conn.execute("""CREATE TABLE IF NOT EXISTS devices (
            id TEXT PRIMARY KEY, token_hash TEXT UNIQUE NOT NULL,
            label TEXT NOT NULL, consent_at REAL NOT NULL,
            lat REAL, lon REAL, accuracy REAL, measured_at REAL, received_at REAL
        )""")
        yield conn

def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()

def bearer(value):
    if not value or not value.startswith("Bearer ") or len(value) > 512:
        raise HTTPException(401, "Bearer credential required")
    return value[7:]

def admin(value):
    expected = os.environ.get("QAZ_MONITOR_ADMIN_TOKEN", "")
    if len(expected) < 32:
        raise HTTPException(503, "Monitoring administrator not configured")
    if not hmac.compare_digest(bearer(value).encode(), expected.encode()):
        raise HTTPException(403, "Access denied")

class Enrollment(BaseModel):
    label: str = Field(min_length=1, max_length=80)
    consent: Literal[True]
    consent_version: Literal["safety-location-v1"]

class Position(BaseModel):
    model_config = ConfigDict(allow_inf_nan=False)
    lat: float = Field(ge=-90, le=90)
    lon: float = Field(ge=-180, le=180)
    accuracy: float = Field(ge=0, le=100)
    measured_at: float

@router.post("/devices", status_code=201)
def register(body: Enrollment, response: Response, authorization: str | None = Header(default=None)):
    invitation = os.environ.get("QAZ_MONITOR_ENROLL_TOKEN", "")
    if len(invitation) < 32:
        raise HTTPException(503, "Enrollment not configured")
    if not hmac.compare_digest(bearer(authorization).encode(), invitation.encode()):
        raise HTTPException(403, "Access denied")
    token = secrets.token_urlsafe(32)
    device_id = secrets.token_hex(16)
    with db() as conn:
        conn.execute("INSERT INTO devices(id,token_hash,label,consent_at) VALUES(?,?,?,?)",
                     (device_id,digest(token),body.label,time.time()))
    response.headers["Cache-Control"] = "no-store"
    return {"id":device_id,"token":token,"consent_version":CONSENT_VERSION}

@router.put("/position")
def position(body: Position, authorization: str | None = Header(default=None)):
    token_hash = digest(bearer(authorization))
    now = time.time()
    if not now-300 <= body.measured_at <= now+5:
        raise HTTPException(422, "Position timestamp outside allowed window")
    with db() as conn:
        row = conn.execute("SELECT measured_at FROM devices WHERE token_hash=?", (token_hash,)).fetchone()
        if row is None:
            raise HTTPException(401, "Unknown or revoked device")
        conn.execute("""UPDATE devices SET lat=?,lon=?,accuracy=?,measured_at=?,received_at=?
            WHERE token_hash=? AND (measured_at IS NULL OR measured_at < ?)""",
            (body.lat,body.lon,body.accuracy,body.measured_at,now,token_hash,body.measured_at))
    return {"accepted":True}

@router.delete("/consent", status_code=204)
def revoke(authorization: str | None = Header(default=None)):
    with db() as conn:
        conn.execute("DELETE FROM devices WHERE token_hash=?", (digest(bearer(authorization)),))
    return Response(status_code=204)

@router.get("/admin/devices")
def snapshot(response: Response, authorization: str | None = Header(default=None)):
    admin(authorization)
    now = time.time()
    with db() as conn:
        # Automatically expire stored positions after 24 hours.
        conn.execute("UPDATE devices SET lat=NULL,lon=NULL,accuracy=NULL,received_at=NULL WHERE received_at < ?", (now-86400,))
        rows = conn.execute("SELECT id,label,lat,lon,accuracy,measured_at,received_at FROM devices ORDER BY id").fetchall()
    response.headers["Cache-Control"] = "no-store"
    return {"devices":[dict(row, status=("online" if row["received_at"] and now-row["received_at"]<=60 else "offline")) for row in rows]}
