from fastapi.testclient import TestClient
from server.app import app
from server import admin_ops
H={"X-Qaz-Admin":"1","X-Qaz-User":"admin"}
def test_inventory(tmp_path,monkeypatch):
    monkeypatch.setattr(admin_ops,"ROOT",tmp_path)
    (tmp_path/"releases").mkdir()
    (tmp_path/"releases"/"test.ipa").write_bytes(b"fixture")
    (tmp_path/"releases"/"secret.txt").write_text("hidden")
    c=TestClient(app)
    assert c.get("/ops/v2/inventory").status_code==403
    items=c.get("/ops/v2/inventory",headers=H).json()["items"]
    assert len(items)==1 and items[0]["name"]=="test.ipa"
def test_checks(monkeypatch):
    from server import web_map
    monkeypatch.setattr(web_map,"route",lambda **kw:{"trip":{"summary":{"length":3.5,"time":120}}})
    monkeypatch.setattr(web_map,"search",lambda **kw:[{"name":"test"}])
    c=TestClient(app)
    assert c.get("/ops/v2/route-check",headers=H).json()["length_km"]==3.5
    assert c.get("/ops/v2/address-check",headers=H).json()["matches"]==1
