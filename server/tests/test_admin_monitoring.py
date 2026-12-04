from fastapi.testclient import TestClient
from server.app import app
from server import admin_ops as a

def test_monitoring_private_and_empty(tmp_path, monkeypatch):
    monkeypatch.setattr(a,"ROOT",tmp_path)
    c=TestClient(app)
    url="/ops/v2/monitoring/devices"
    assert c.get(url).status_code==403
    h={"X-Qaz-Admin":"1","X-Qaz-User":"admin"}
    assert c.get(url,headers=h).json()=={"devices":[],"configured":False}
