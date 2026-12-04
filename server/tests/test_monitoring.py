import time
from fastapi.testclient import TestClient
from server.app import app

def test_monitoring_consent_and_revocation(tmp_path, monkeypatch):
    monkeypatch.setenv("QAZ_MONITOR_DB", str(tmp_path / "monitor.db"))
    monkeypatch.setenv("QAZ_MONITOR_ADMIN_TOKEN", "a"*40)
    monkeypatch.setenv("QAZ_MONITOR_ENROLL_TOKEN", "b"*40)
    c = TestClient(app)
    base = "/v1/monitoring"
    headers = lambda token: {"Authorization": "Bearer "+token}
    assert c.get(base+"/admin/devices").status_code == 401
    assert c.get(base+"/admin/devices", headers=headers("b"*40)).status_code == 403
    payload = {"label":"test", "consent":False,"consent_version":"safety-location-v1"}
    assert c.post(base+"/devices",json=payload,headers=headers("b"*40)).status_code == 422
    payload["consent"] = True
    enrolled = c.post(base+"/devices",json=payload,headers=headers("b"*40))
    assert enrolled.status_code == 201
    device = headers(enrolled.json()["token"])
    fix = {"lat":43.2,"lon":76.8,"accuracy":5,"measured_at":time.time()}
    assert c.put(base+"/position",json=fix,headers=device).status_code == 200
    assert c.get(base+"/admin/devices",headers=headers("a"*40)).json()["devices"][0]["lat"] == 43.2
    assert c.delete(base+"/consent",headers=device).status_code == 204
    assert c.get(base+"/admin/devices",headers=headers("a"*40)).json()["devices"] == []
    assert c.put(base+"/position",json=fix,headers=device).status_code == 401
