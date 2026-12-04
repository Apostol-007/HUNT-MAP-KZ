"""Read-only web map and private operations endpoints. Nginx protects /ops/."""
import json
import os
from pathlib import Path
import sqlite3
import shutil
import time
import re
from fastapi import APIRouter, HTTPException, Query
from fastapi.responses import Response

router = APIRouter()
ROOT = Path(os.getenv("QAZ_DATA_ROOT", "/srv/qaz-trail"))
SAT = ROOT / "maps/satellite"

def read_catalog():
    path = SAT / "catalog.json"
    if not path.is_file():
        return {"packages": []}
    if path.stat().st_size > 2_000_000:
        raise HTTPException(503, "Catalog too large")
    return json.loads(path.read_text())

@router.get("/v1/web/coverage")
def coverage():
    features = []
    for row in read_catalog().get("packages", []):
        b = row["bounds"]
        features.append({"type":"Feature","properties":{"id":row["id"],"bytes":row["size_bytes"]},
            "geometry":{"type":"Polygon","coordinates":[[[b[0],b[1]],[b[2],b[1]],[b[2],b[3]],[b[0],b[3]],[b[0],b[1]]]]}})
    return {"type":"FeatureCollection","features":features}

def connection(path):
    return sqlite3.connect(path.resolve().as_uri()+"?mode=ro&immutable=1",uri=True,timeout=1)

@router.get("/v1/web/satellite/{z}/{x}/{y}")
def satellite(z:int,x:int,y:int):
    import math
    if not 8<=z<=13 or not 0<=x<2**z or not 0<=y<2**z:
        raise HTTPException(404)
    n=2**z
    west=x/n*360-180
    east=(x+1)/n*360-180
    north=math.degrees(math.atan(math.sinh(math.pi*(1-2*y/n))))
    south=math.degrees(math.atan(math.sinh(math.pi*(1-2*(y+1)/n))))
    # Choose overlapping source cells only, never scan every SQLite archive.
    for row in read_catalog().get("packages",[]):
        if not re.fullmatch(r"[NS][0-9]{2}[EW][0-9]{3}",row["id"]):
            continue
        b=row["bounds"]
        if b[2]<=west or b[0]>=east or b[3]<=south or b[1]>=north:
            continue
        path=SAT/(row["id"]+".mbtiles")
        if not path.is_file(): continue
        try:
            with connection(path) as db:
                tile=db.execute("SELECT tile_data FROM tiles WHERE zoom_level=? AND tile_column=? AND tile_row=? LIMIT 1",(z,x,n-1-y)).fetchone()
            if tile:
                return Response(tile[0],media_type="image/jpeg",headers={"Cache-Control":"public, max-age=3600"})
        except sqlite3.Error:
            continue
    raise HTTPException(404,"No published tile")

@router.get("/v1/web/search")
def search(q:str=Query(min_length=2,max_length=100)):
    words=re.findall(r"[^\W_]+",q,flags=re.UNICODE)[:8]
    if not words:return []
    match=" AND ".join('"'+w+'"*' for w in words)
    path=ROOT/"maps/addresses-v2/kazakhstan_addresses.sqlite"
    if not path.is_file():raise HTTPException(503,"Address index unavailable")
    try:
        with connection(path) as db:
            end=time.monotonic()+1
            db.set_progress_handler(lambda: int(time.monotonic()>end),10000)
            rows=db.execute("SELECT a.name,a.address,a.house,a.lat,a.lon FROM address_fts JOIN addresses a ON a.id=address_fts.rowid WHERE address_fts MATCH ? ORDER BY rank LIMIT 25",(match,)).fetchall()
    except sqlite3.Error:raise HTTPException(503,"Address query unavailable")
    return [dict(zip(("name","address","house","lat","lon"),row)) for row in rows]

@router.get("/ops/status")
def status():
    disk=shutil.disk_usage(ROOT)
    mem={}
    for line in Path("/proc/meminfo").read_text().splitlines():
        key,value=line.split(":",1)
        if key in ("MemTotal","MemAvailable"):mem[key]=int(value.split()[0])*1024
    records=read_catalog().get("packages",[])
    return {"disk_total":disk.total,"disk_free":disk.free,"memory":mem,
        "load":os.getloadavg(),"satellite_count":len(records),
        "satellite_bytes":sum(p["size_bytes"] for p in records),
        "address_ready":(ROOT/"maps/addresses-v2/kazakhstan_addresses.sqlite").is_file(),
        "valhalla_ready":(ROOT/"maps/valhalla/valhalla_tiles.tar").is_file()}
