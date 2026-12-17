from fastapi.testclient import TestClient
from server.app import app
from server import admin_ops

HEADERS={"X-Qaz-Admin":"1","X-Qaz-User":"admin"}

def test_private_and_csrf(monkeypatch):
    c=TestClient(app)
    assert c.get("/ops/v2/packages").status_code==403
    assert c.post("/ops/v2/satellite/start",headers=HEADERS).status_code==403
    assert c.post("/ops/v2/satellite/reboot",headers=HEADERS).status_code==422
    monkeypatch.setattr(admin_ops,"broker",lambda a:(0,""))
    monkeypatch.setattr(admin_ops,"unit_state",lambda u:{"name":u,"state":"active"})
    assert c.post("/ops/v2/satellite/start",headers=HEADERS|{"Origin":"https://admin.qaztrail.kz","X-Qaz-Action":"satellite"}).json()["accepted"]

def test_empty_catalog(monkeypatch,tmp_path):
    monkeypatch.setattr(admin_ops,"ROOT",tmp_path)
    assert TestClient(app).get("/ops/v2/packages",headers=HEADERS).json()=={"packages":[]}
