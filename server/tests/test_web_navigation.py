from fastapi.testclient import TestClient
from server.app import app
from server import web_map
import urllib.error

def test_route_invalid_and_unavailable(monkeypatch):
    c=TestClient(app)
    assert c.get("/v1/web/route",params={"points":"91,0;43,76"}).status_code==422
    def fail(*a,**k): raise OSError("offline")
    monkeypatch.setattr("urllib.request.urlopen",fail)
    assert c.get("/v1/web/route",params={"points":"43,76;44,77"}).status_code==503

def test_labels_no_database(monkeypatch,tmp_path):
    monkeypatch.setattr(web_map,"ROOT",tmp_path)
    c=TestClient(app)
    assert c.get("/v1/web/labels",params={"west":76,"south":43,"east":77,"north":44}).status_code==503
    assert c.get("/v1/web/labels",params={"west":0,"south":0,"east":77,"north":44}).status_code==422
