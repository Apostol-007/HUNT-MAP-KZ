import sqlite3
import hashlib
import json
from fastapi.testclient import TestClient
from server.app import app
from server import admin_ops as a
H={"X-Qaz-Admin":"1","X-Qaz-User":"admin","Origin":"https://admin.qaztrail.kz","X-Qaz-Action":"satellite"}
def test_plan(tmp_path,monkeypatch):
    monkeypatch.setattr(a,"PLAN",tmp_path/"plan.json")
    c=TestClient(app);url="/ops/v2/satellite/plan"
    data={"west":76,"south":43,"east":77,"north":44,"limit":2}
    assert c.post(url,json=data).status_code==403
    assert c.post(url,json=data|{"east":75},headers=H).status_code==422
    assert c.post(url,json=data,headers=H).json()["applies"]=="next_start"
    assert c.get(url,headers=H).json()==data
def test_verify(tmp_path,monkeypatch):
    monkeypatch.setattr(a,"ROOT",tmp_path)
    d=tmp_path/"maps/satellite";d.mkdir(parents=True)
    p=d/"N43E076.mbtiles"
    with sqlite3.connect(p) as db:
        db.execute("CREATE TABLE tiles(zoom_level INTEGER)")
        db.executemany("INSERT INTO tiles VALUES(?)",[(z,) for z in range(8,14)])
    row={"id":"N43E076","size_bytes":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"tiles":6}
    (d/"catalog.json").write_text(json.dumps({"packages":[row]}))
    c=TestClient(app);url="/ops/v2/satellite/verify/N43E076"
    assert c.get(url).status_code==403
    result=c.get(url,headers=H).json()
    assert all(result[k] for k in ("checksum_ok","sqlite_ok","tile_count_ok","zoom_ok"))
