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


def test_monitoring_enrollment_alias_and_revoke(tmp_path, monkeypatch):
    import time
    monkeypatch.setenv("QAZ_MONITOR_DB",str(tmp_path/"monitor.sqlite"))
    c=TestClient(app)
    h={"X-Qaz-Admin":"1","X-Qaz-User":"admin"}
    url="/ops/v2/monitoring/devices"
    r=c.post("/v1/monitoring/devices",json={"label":"iPhone","consent":True,"consent_version":"safety-location-v1"})
    assert r.status_code==201
    device=r.json()
    auth={"Authorization":"Bearer "+device["token"]}
    assert c.get(url,headers=h).json()["devices"][0]["status"]=="waiting"
    alias=url+"/"+device["id"]+"/alias"
    assert c.put(alias,headers=h,json={"name":"Test"}).status_code==403
    assert c.put(alias,headers={**h,"Origin":"https://admin.qaztrail.kz","X-Qaz-Action":"monitoring"},json={"name":"Test"}).status_code==200
    assert c.put("/v1/monitoring/position",headers=auth,json={"lat":43.2,"lon":76.9,"accuracy":5,"measured_at":time.time()}).status_code==200
    row=c.get(url,headers=h).json()["devices"][0]
    assert row["alias"]=="Test" and row["status"]=="online"
    assert "token_hash" not in row
    assert c.delete("/v1/monitoring/consent",headers=auth).status_code==204
    assert c.get(url,headers=h).json()["devices"]==[]
