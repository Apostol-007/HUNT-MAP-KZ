import sqlite3
from fastapi import FastAPI
from fastapi.testclient import TestClient
import pytest
from server import web_map


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(web_map, "ROOT", tmp_path)
    folder = tmp_path / "maps/addresses-v2"
    folder.mkdir(parents=True)
    db = sqlite3.connect(folder / "kazakhstan_addresses.sqlite")
    db.execute("CREATE TABLE addresses(id INTEGER PRIMARY KEY,kind TEXT,name TEXT,name_ru TEXT DEFAULT '',name_kk TEXT DEFAULT '',address TEXT,house TEXT,lat REAL,lon REAL,search_text TEXT)")
    db.execute("CREATE VIRTUAL TABLE address_fts USING fts5(search_text,content='addresses',content_rowid='id',tokenize='unicode61')")
    rows = [("Абая 106", 43.24, 76.90), ("Абая 10", 51.17, 71.43), ("Абая 10", 43.25, 76.95)]
    for name, lat, lon in rows:
        db.execute("INSERT INTO addresses(kind,name,address,house,lat,lon,search_text) VALUES('house',?,?,'',?,?,?)",
                   (name, name, lat, lon, name))
    for kind, name, ru, lat, lon in [("poi", "АЗС Талдыкорган", "", 42.9, 76.95), ("place", "Талдықорған", "Талдыкорган", 45.01, 78.37),
                                     ("place", "Талдықорған", "Талдыкорган", 45.02, 78.38), ("place", "Қонаев", "Конаев", 43.86, 77.06)]:
        db.execute("INSERT INTO addresses(kind,name,name_ru,address,house,lat,lon,search_text) VALUES(?,?,?,?,'',?,?,?)",
                   (kind, name, ru, name, lat, lon, name + " " + ru))
    db.execute("INSERT INTO address_fts(address_fts) VALUES('rebuild')")
    db.commit()
    db.close()
    app = FastAPI()
    app.include_router(web_map.router)
    return TestClient(app)


def test_exact_house_before_prefix(client):
    names = [r["name"] for r in client.get("/v1/web/search", params={"q": "Абая 10"}).json()]
    assert names == ["Абая 10", "Абая 10", "Абая 106"]


def test_nearest_match_first(client):
    result = client.get("/v1/web/search", params={"q": "Абая 10", "lat": 43.2, "lon": 76.9}).json()
    assert result[0]["lat"] == 43.25
    result = client.get("/v1/web/search", params={"q": "Абая 10", "lat": 51, "lon": 71}).json()
    assert result[0]["lat"] == 51.17
    assert set(result[0]) == {"name", "address", "house", "lat", "lon"}


def test_town_before_nearby_shop_of_the_same_name(client):
    found = client.get("/v1/web/search", params={"q": "талдыкорган", "lat": 43.24, "lon": 76.9}).json()
    assert found[0]["lat"] == 45.01 and found[1]["name"].startswith("АЗС")
    assert client.get("/v1/web/search", params={"q": "Капчагай"}).json()[0]["name"] == "Қонаев"


def test_prefix_still_matches(client):
    assert len(client.get("/v1/web/search", params={"q": "аба"}).json()) == 3
    assert client.get("/v1/web/search", params={"q": "Абая", "lat": 200, "lon": 0}).status_code == 422


def test_region_export_limit(client, monkeypatch):
    url = "/v1/web/address-region"
    assert len(client.get(url, params={"west": 76.9, "south": 43.2}).json()["items"]) == 2
    monkeypatch.setattr(web_map, "ADDRESS_REGION_LIMIT", 1)
    assert client.get(url, params={"west": 76.9, "south": 43.2}).status_code == 413


def test_json_cache_follows_replacement(tmp_path, monkeypatch):
    monkeypatch.setattr(web_map, "SAT", tmp_path)
    path = tmp_path / "catalog.json"
    path.write_text('{"packages":[]}')
    assert web_map.read_catalog()["packages"] == []
    fresh = tmp_path / "next.json"
    fresh.write_text('{"packages":[1]}')
    fresh.replace(path)
    assert web_map.read_catalog()["packages"] == [1]
