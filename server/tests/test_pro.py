from fastapi.testclient import TestClient
from server.app import app

ADMIN = {"X-Qaz-Admin": "1", "X-Qaz-User": "admin"}
MUTATE = {**ADMIN, "Origin": "https://admin.qaztrail.kz", "X-Qaz-Action": "pro"}


def client(tmp_path, monkeypatch):
    monkeypatch.setenv("QAZ_PRO_DB", str(tmp_path / "pro.sqlite"))
    return TestClient(app)


def test_free_by_default_and_admin_only(tmp_path, monkeypatch):
    c = client(tmp_path, monkeypatch)
    assert c.get("/v1/pro/status").json() == {"paid": False, "pro": True, "until": None}
    assert c.get("/ops/v2/pro").status_code == 403
    assert c.put("/ops/v2/pro/mode", headers=ADMIN, json={"paid": True}).status_code == 403
    assert c.post("/ops/v2/pro/codes", headers=ADMIN, json={"label": "x"}).status_code == 403
    assert c.get("/ops/v2/pro", headers=ADMIN).json()["paid"] is False


def test_paid_mode_codes_devices_and_revoke(tmp_path, monkeypatch):
    c = client(tmp_path, monkeypatch)
    assert c.put("/ops/v2/pro/mode", headers=MUTATE, json={"paid": True}).json() == {"paid": True}
    assert c.get("/v1/pro/status").json()["pro"] is False
    made = c.post("/ops/v2/pro/codes", headers=MUTATE, json={"label": "Планшет", "days": 30, "max_devices": 1})
    assert made.status_code == 201
    code, code_id = made.json()["code"], made.json()["id"]
    assert len(code) == 14
    bad = c.post("/v1/pro/activate", json={"code": "AAAA-BBBB-CCCC", "device": "tablet-0001", "platform": "android"})
    assert bad.status_code == 403
    ok = c.post("/v1/pro/activate", json={"code": code.lower().replace("-", " "), "device": "tablet-0001", "platform": "android"})
    assert ok.status_code == 200
    token = ok.json()["token"]
    st = c.get("/v1/pro/status", params={"device": "tablet-0001"}, headers={"X-Qaz-Pro": token}).json()
    assert st["paid"] and st["pro"] and st["until"] > 0
    # Wrong device with a stolen token gets nothing.
    assert c.get("/v1/pro/status", params={"device": "other-0001"}, headers={"X-Qaz-Pro": token}).json()["pro"] is False
    # Second device over the limit; same device may re-activate.
    assert c.post("/v1/pro/activate", json={"code": code, "device": "phone-00002", "platform": "web"}).status_code == 409
    assert c.post("/v1/pro/activate", json={"code": code, "device": "tablet-0001", "platform": "android"}).status_code == 200
    listed = c.get("/ops/v2/pro", headers=ADMIN).json()["codes"][0]
    assert listed["used"] == 1 and listed["active"] and listed["hint"] == code[-4:] and "code" not in listed
    assert c.post(f"/ops/v2/pro/codes/{code_id}/revoke", headers=MUTATE).status_code == 200
    token2 = c.post("/v1/pro/activate", json={"code": code, "device": "tablet-0001", "platform": "android"})
    assert token2.status_code == 403
    assert c.get("/v1/pro/status", params={"device": "tablet-0001"}, headers={"X-Qaz-Pro": token}).json()["pro"] is False
    # Turning paid mode off makes everything free again.
    c.put("/ops/v2/pro/mode", headers=MUTATE, json={"paid": False})
    assert c.get("/v1/pro/status").json()["pro"] is True


def test_activation_rate_limit(tmp_path, monkeypatch):
    c = client(tmp_path, monkeypatch)
    c.put("/ops/v2/pro/mode", headers=MUTATE, json={"paid": True})
    codes = [c.post("/v1/pro/activate", json={"code": "WRONG-CODE-1", "device": "device-0001", "platform": "web"}).status_code for _ in range(11)]
    assert codes[:10] == [403] * 10 and codes[10] == 429


def test_rate_limit_is_per_client_ip(tmp_path, monkeypatch):
    c = client(tmp_path, monkeypatch)
    c.put("/ops/v2/pro/mode", headers=MUTATE, json={"paid": True})
    body = {"code": "WRONG-CODE-1", "device": "device-0001", "platform": "web"}
    for _ in range(11):
        c.post("/v1/pro/activate", json=body, headers={"X-Real-IP": "10.0.0.1"})
    assert c.post("/v1/pro/activate", json=body, headers={"X-Real-IP": "10.0.0.1"}).status_code == 429
    assert c.post("/v1/pro/activate", json=body, headers={"X-Real-IP": "10.0.0.2"}).status_code == 403
