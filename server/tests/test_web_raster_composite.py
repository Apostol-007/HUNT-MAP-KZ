import io
import json
import math
import sqlite3
from PIL import Image
from server import web_map

def test_composite_preserves_uncovered_pixels(tmp_path, monkeypatch):
    monkeypatch.setattr(web_map,"SAT",tmp_path)
    z,x,y=8,182,94
    n=2**z
    w=x/n*360-180
    e=(x+1)/n*360-180
    north=math.degrees(math.atan(math.sinh(math.pi*(1-2*y/n))))
    south=math.degrees(math.atan(math.sinh(math.pi*(1-2*(y+1)/n))))
    rows=[]
    for name,lo,hi,color in [("N43E075",w,w+(e-w)/4,(200,0,0)),("N43E076",w+(e-w)/2,e,(0,200,0))]:
        b=io.BytesIO();Image.new("RGB",(256,256),color).save(b,format="PNG")
        with sqlite3.connect(tmp_path/(name+".mbtiles")) as db:
            db.execute("CREATE TABLE tiles(zoom_level,tile_column,tile_row,tile_data)")
            db.execute("INSERT INTO tiles VALUES(?,?,?,?)",(z,x,n-1-y,b.getvalue()))
        rows.append({"id":name,"bounds":[lo,south,hi,north]})
    (tmp_path/"catalog.json").write_text(json.dumps({"packages":rows}))
    result=web_map.satellite(z,x,y,render=2)
    im=Image.open(io.BytesIO(result.body))
    assert result.media_type=="image/webp"
    def close(pixel,color): return pixel[3]==255 and all(abs(a-b)<=8 for a,b in zip(pixel,color))
    assert close(im.getpixel((32,128)),(200,0,0))
    assert im.getpixel((96,128))[3]==0
    assert close(im.getpixel((192,128)),(0,200,0))
