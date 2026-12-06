from fastapi.testclient import TestClient
from server.app import app
from server import admin_ops

def test_metrics_is_private_and_lightweight(monkeypatch, tmp_path):
    monkeypatch.setattr(admin_ops,"ROOT",tmp_path)
    def forbidden(*args,**kwargs):
        raise AssertionError("metrics must not scan catalog or invoke systemctl")
    monkeypatch.setattr(admin_ops,"catalog",forbidden)
    monkeypatch.setattr(admin_ops,"unit_state",forbidden)
    c=TestClient(app)
    assert c.get("/ops/v2/metrics").status_code==403
    r=c.get("/ops/v2/metrics",headers={"X-Qaz-Admin":"1","X-Qaz-User":"admin"})
    assert r.status_code==200
    assert r.headers["cache-control"]=="no-store"
    d=r.json()
    assert d["cpu_total"]>=d["cpu_idle"]>=0
    assert "services" not in d and "satellite" not in d
