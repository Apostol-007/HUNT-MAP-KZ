"""Read-only web map and private operations endpoints. Nginx protects /ops/."""
import json
import math
import os
from pathlib import Path
import sqlite3
import shutil
import time
import re
from contextlib import closing
from fastapi import APIRouter, HTTPException, Query
from fastapi.responses import Response

router = APIRouter()
ROOT = Path(os.getenv("QAZ_DATA_ROOT", "/srv/qaz-trail"))
SAT = ROOT / "maps/satellite"

_json_cache = {}

def cached_json(path):
    """Parse a published JSON file once per version. Callers must not mutate it."""
    info = path.stat()
    key = (info.st_ino, info.st_mtime_ns, info.st_size)
    hit = _json_cache.get(path)
    if hit is None or hit[0] != key:
        hit = (key, json.loads(path.read_text(encoding="utf-8")))
        _json_cache[path] = hit
    return hit[1]

def read_catalog():
    path = SAT / "catalog.json"
    if not path.is_file():
        return {"packages": []}
    if path.stat().st_size > 2_000_000:
        raise HTTPException(503, "Catalog too large")
    return cached_json(path)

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
def satellite(z:int,x:int,y:int,render:int=1):
    if not 8<=z<=13 or not 0<=x<2**z or not 0<=y<2**z:
        raise HTTPException(404)
    n=2**z
    west=x/n*360-180
    east=(x+1)/n*360-180
    north=math.degrees(math.atan(math.sinh(math.pi*(1-2*y/n))))
    south=math.degrees(math.atan(math.sinh(math.pi*(1-2*(y+1)/n))))
    from io import BytesIO
    from PIL import Image
    canvas = Image.new("RGBA", (256,256)) if render==2 else None
    # Choose overlapping source cells only, never scan every SQLite archive.
    for row in read_catalog().get("packages",[]):
        b=row["bounds"]
        if b[2]<=west or b[0]>=east or b[3]<=south or b[1]>=north:
            continue
        if not re.fullmatch(r"[NS][0-9]{2}[EW][0-9]{3}",row["id"]):
            continue
        path=SAT/(row["id"]+".mbtiles")
        if not path.is_file(): continue
        try:
            with closing(connection(path)) as db:
                tile=db.execute("SELECT tile_data FROM tiles WHERE zoom_level=? AND tile_column=? AND tile_row=? LIMIT 1",(z,x,n-1-y)).fetchone()
            if tile:
                if canvas is None:
                    return Response(tile[0],media_type="image/png" if tile[0].startswith(b"\x89PNG") else "image/webp" if tile[0][:4]==b"RIFF" and tile[0][8:12]==b"WEBP" else "image/jpeg",headers={"Cache-Control":"public, max-age=3600"})
                try:
                    with Image.open(BytesIO(tile[0])) as im:
                        if im.size != (256,256): continue
                        rgba=im.convert("RGBA")
                    # Clip each source to its published geographic cell; do not cover neighbours with JPEG padding.
                    def px(lon): return (lon+180)/360*n*256-x*256
                    def py(lat): return (1-math.asinh(math.tan(math.radians(max(-85.0511,min(85.0511,lat)))))/math.pi)/2*n*256-y*256
                    left=max(0,min(256,math.ceil(px(b[0])-.5)));right=max(0,min(256,math.ceil(px(b[2])-.5)))
                    top=max(0,min(256,math.ceil(py(b[3])-.5)));bottom=max(0,min(256,math.ceil(py(b[1])-.5)))
                    if right>left and bottom>top: canvas.alpha_composite(rgba.crop((left,top,right,bottom)),(left,top))
                except (OSError,ValueError): continue
        except sqlite3.Error:
            continue
    # V2 is an independent overlay. Missing pixels retain the legacy image.
    if canvas is not None:
        v2 = ROOT / "maps/satellite-v2"
        try:
            manifest = v2 / "catalog.json"
            if manifest.is_file() and manifest.stat().st_size < 100000:
                record = cached_json(manifest)
                if record.get("version")==2 and record.get("file")=="pilot.mbtiles":
                    with closing(connection(v2/"pilot.mbtiles")) as db:
                        tile=db.execute("SELECT tile_data FROM tiles WHERE zoom_level=? AND tile_column=? AND tile_row=? LIMIT 1",(z,x,n-1-y)).fetchone()
                    if tile:
                        with Image.open(BytesIO(tile[0])) as im:
                            if im.size==(256,256): canvas.alpha_composite(im.convert("RGBA"))
        except (OSError,ValueError,sqlite3.Error):
            pass
    if canvas is not None and canvas.getbbox():
        # WebP keeps the alpha channel and is several times smaller than PNG.
        out=BytesIO();canvas.save(out,format="WEBP",quality=82,method=2)
        return Response(out.getvalue(),media_type="image/webp",headers={"Cache-Control":"public, max-age=3600"})
    raise HTTPException(404,"No published tile")

# Former names people still type.
RENAMED={"капчагай":"конаев","капшагай":"конаев","нур султан":"астана","нурсултан":"астана"}

def places(db,words,origin):
    """Towns and villages whose name is exactly the query: they go before streets and shops."""
    wanted=" ".join(words).casefold()
    wanted=RENAMED.get(wanted,wanted)
    match=" AND ".join('"'+w+'"' for w in wanted.split())
    end=time.monotonic()+0.4
    db.set_progress_handler(lambda: int(time.monotonic()>end),10000)
    try:
        found=db.execute("SELECT a.id,a.name,a.address,a.house,a.lat,a.lon,a.name_ru,a.name_kk FROM address_fts JOIN addresses a ON a.id=address_fts.rowid "
                         "WHERE address_fts MATCH ? AND a.kind='place' LIMIT 300",(match,)).fetchall()
    except sqlite3.OperationalError:
        return []
    plain=lambda text:" ".join(re.findall(r"[^\W_]+",text or "",flags=re.UNICODE)).casefold()
    found=[row for row in found if wanted in (plain(row[1]),plain(row[6]),plain(row[7]))]
    if origin:
        scale=math.cos(math.radians(origin[0]))**2
        found.sort(key=lambda row:(row[4]-origin[0])**2+(row[5]-origin[1])**2*scale)
    result=[]
    for row in found:
        # A town is often present twice, as a point and as an outline.
        if all(abs(row[4]-other[4])>0.1 or abs(row[5]-other[5])>0.1 for other in result):result.append(row[:6])
    return result[:3]

@router.get("/v1/web/search")
def search(q:str=Query(min_length=2,max_length=100),
           lat:float|None=Query(None,ge=-90,le=90),lon:float|None=Query(None,ge=-180,le=180)):
    """Address search. With lat/lon the closest matches come first."""
    words=re.findall(r"[^\W_]+",q,flags=re.UNICODE)[:8]
    if not words:return []
    # Whole words first ("Абая 10" is not "Абая 106"), prefixes fill the rest.
    exact=" AND ".join('"'+w+'"' for w in words)
    prefix=" AND ".join('"'+w+'"*' for w in words)
    near=lat is not None and lon is not None
    path=ROOT/"maps/addresses-v2/kazakhstan_addresses.sqlite"
    if not path.is_file():raise HTTPException(503,"Address index unavailable")
    try:
        with closing(connection(path)) as db:
            columns="SELECT a.id,a.name,a.address,a.house,a.lat,a.lon FROM address_fts JOIN addresses a ON a.id=address_fts.rowid WHERE address_fts MATCH ? "
            rows=places(db,words,(lat,lon) if near else None);failure=None
            for match in (exact,prefix):
                # Ranking a very common word can be slow: fall back to unranked matches.
                orders=[("ORDER BY rank",())]
                if near:
                    scale=math.cos(math.radians(lat))**2
                    orders.insert(0,("ORDER BY (a.lat-?)*(a.lat-?)+(a.lon-?)*(a.lon-?)*?",(lat,lat,lon,lon,scale)))
                for order,params in orders+[("",())]:
                    end=time.monotonic()+0.6
                    db.set_progress_handler(lambda: int(time.monotonic()>end),10000)
                    try:
                        found=db.execute(columns+order+" LIMIT 25",(match,*params)).fetchall()
                    except sqlite3.OperationalError as error:
                        failure=error
                        continue
                    failure=None
                    seen={row[0] for row in rows}
                    rows+=[row for row in found if row[0] not in seen]
                    break
                if len(rows)>=25: break
            if failure is not None and not rows: raise failure
    except sqlite3.Error:raise HTTPException(503,"Address query unavailable")
    return [dict(zip(("name","address","house","lat","lon"),row[1:])) for row in rows[:25]]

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

# Local routing only. No public routing provider fallback.
@router.get("/v1/web/route")
def route(points: str = Query(min_length=3, max_length=500),
          mode: str = Query("auto", pattern="^(auto|pedestrian|bicycle)$")):
    import urllib.request
    import urllib.error
    try:
        locations = []
        for pair in points.split(";"):
            lat, lon = map(float, pair.split(","))
            if not (math.isfinite(lat) and math.isfinite(lon) and -90 <= lat <= 90 and -180 <= lon <= 180):
                raise ValueError()
            locations.append({"lat":lat,"lon":lon})
        if not 2 <= len(locations) <= 8:
            raise ValueError()
    except ValueError:
        raise HTTPException(422,"Invalid route points")
    payload = json.dumps({"locations":locations,"costing":mode,"units":"kilometers","alternates":2 if len(locations)==2 else 0,"shape_format":"polyline6"}).encode()
    req = urllib.request.Request("http://127.0.0.1:8002/route",data=payload,headers={"Content-Type":"application/json"})
    try:
        with urllib.request.urlopen(req,timeout=15) as res:
            raw=res.read(4_000_001)
        if len(raw)>4_000_000: raise ValueError()
        data=json.loads(raw)
        if not isinstance(data.get("trip"),dict): raise ValueError()
        return data
    except urllib.error.HTTPError as e:
        if 400 <= e.code < 500: raise HTTPException(422,"No routable path for selected points")
        raise HTTPException(503,"Routing engine unavailable")
    except (OSError,ValueError):
        raise HTTPException(503,"Routing engine unavailable")

@router.get("/v1/web/labels")
def labels(west:float=Query(ge=-180,le=180),south:float=Query(ge=-90,le=90),
           east:float=Query(ge=-180,le=180),north:float=Query(ge=-90,le=90)):
    # Real OSM address-index place labels, not fabricated road geometry.
    if not west<east or not south<north or east-west>4 or north-south>4:
        raise HTTPException(422,"Zoom in")
    path=ROOT/"maps/addresses-v2/kazakhstan_addresses.sqlite"
    if not path.is_file(): raise HTTPException(503,"Address index unavailable")
    try:
        with closing(connection(path)) as db:
            end=time.monotonic()+0.8
            db.set_progress_handler(lambda:int(time.monotonic()>end),10000)
            columns={r[1] for r in db.execute("PRAGMA table_info(addresses)")}
            if "kind" not in columns: return {"available":False,"items":[]}
            rows=db.execute("SELECT name,lat,lon FROM addresses WHERE kind='place' AND lat BETWEEN ? AND ? AND lon BETWEEN ? AND ? LIMIT 120",(south,north,west,east)).fetchall()
        return {"available":True,"items":[{"name":r[0],"lat":r[1],"lon":r[2]} for r in rows]}
    except sqlite3.Error: raise HTTPException(503,"Labels unavailable")


# The densest published 0.1-degree cell (Almaty) holds about 42 000 addresses.
ADDRESS_REGION_LIMIT = 60000

@router.get("/v1/web/address-region")
def address_region(west: float = Query(ge=40, le=90), south: float = Query(ge=39, le=57)):
    """Bounded 0.1-degree export; refuse incomplete regions instead of silently truncating."""
    if not math.isfinite(west) or not math.isfinite(south):
        raise HTTPException(422, "Invalid region")
    path = ROOT / "maps/addresses-v2/kazakhstan_addresses.sqlite"
    if not path.is_file():
        raise HTTPException(503, "Address index unavailable")
    try:
        with closing(connection(path)) as db:
            end = time.monotonic() + 5
            db.set_progress_handler(lambda: int(time.monotonic() > end), 10000)
            rows = db.execute("SELECT name,address,house,lat,lon FROM addresses WHERE lat>=? AND lat<? AND lon>=? AND lon<? LIMIT ?", (south,south+0.1,west,west+0.1,ADDRESS_REGION_LIMIT+1)).fetchall()
    except sqlite3.Error:
        raise HTTPException(503, "Address export unavailable")
    if len(rows)>ADDRESS_REGION_LIMIT:
        raise HTTPException(413, "Region exceeds address limit")
    return {"items":[dict(zip(("name","address","house","lat","lon"),r)) for r in rows],"truncated":False}
