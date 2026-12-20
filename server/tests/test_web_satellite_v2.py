import io
import json
import sqlite3
from PIL import Image
from server import web_map

def test_v2_pilot_overlay(tmp_path, monkeypatch):
    monkeypatch.setattr(web_map,"ROOT",tmp_path)
    monkeypatch.setattr(web_map,"SAT",tmp_path/"maps/satellite")
    v2=tmp_path/"maps/satellite-v2"
    v2.mkdir(parents=True)
    (v2/"catalog.json").write_text(json.dumps({"version":2,"file":"pilot.mbtiles"}))
    image=Image.new("RGBA",(256,256),(60,100,40,255))
    b=io.BytesIO(); image.save(b,format="PNG")
    with sqlite3.connect(v2/"pilot.mbtiles") as db:
        db.execute("CREATE TABLE tiles(zoom_level,tile_column,tile_row,tile_data)")
        db.execute("INSERT INTO tiles VALUES(8,182,161,?)",(b.getvalue(),))
    response=web_map.satellite(8,182,94,render=2)
    pixel=Image.open(io.BytesIO(response.body)).convert("RGBA").getpixel((128,128))
    assert pixel[3]==255 and all(abs(a-b)<=8 for a,b in zip(pixel,(60,100,40)))
