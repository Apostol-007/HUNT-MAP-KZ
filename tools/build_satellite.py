#!/usr/bin/env python3
"""Sequential ESA WorldCover 2021 RGBNIR -> offline satellite MBTiles.
Run with Ubuntu system Python (python3-gdal). No AWS credentials required.
"""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import tempfile
from urllib.parse import quote

BUCKET = "https://esa-worldcover-s2.s3.eu-central-1.amazonaws.com/"
INDEX = "https://esa-worldcover.s3.eu-central-1.amazonaws.com/esa_worldcover_grid_composites.fgb"
RESERVE = 10 * 1024**3
# Broad bounding rectangle, NOT the legal Kazakhstan boundary.
BBOX = (46.0, 40.0, 88.0, 56.0)
ATTR = "ESA WorldCover project 2021, derived from Copernicus Sentinel-2 data"
LICENSE = "CC-BY-4.0"

def run(*args):
    subprocess.run([str(a) for a in args], check=True)

def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def atomic_json(path, value):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as f:
        tmp = Path(f.name)
        try:
            json.dump(value, f, ensure_ascii=False, indent=2)
            f.write("\n")
            f.flush()
            os.fsync(f.fileno())
            os.chmod(tmp, 0o644)
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)

def validate(file):
    with sqlite3.connect(file.resolve().as_uri() + "?mode=ro&immutable=1", uri=True) as db:
        if db.execute("PRAGMA quick_check").fetchall() != [("ok",)]:
            raise ValueError("SQLite integrity failure")
        levels = db.execute("SELECT zoom_level, count(*) FROM tiles GROUP BY zoom_level ORDER BY zoom_level").fetchall()
        meta = dict(db.execute("SELECT name,value FROM metadata"))
        if [z for z,n in levels] != list(range(8,14)) or meta.get("format") not in ("jpg","jpeg","png"):
            raise ValueError("Unexpected zooms or raster format")
    return levels

def existing(dest, tile):
    f, m = dest / (tile+".mbtiles"), dest / (tile+".json")
    if not f.exists() and not m.exists():
        return None
    try:
        record = json.loads(m.read_text())
        if record["id"] != tile or record["file"] != f.name or record["year"] != 2021 or record["type"] != "satellite":
            raise ValueError("Unexpected metadata")
        if record["size_bytes"] != f.stat().st_size or record["sha256"] != digest(f):
            raise ValueError("Checksum mismatch")
        if sum(n for z,n in validate(f)) != record["tiles"]:
            raise ValueError("Tile count mismatch")
        return record
    except Exception as e:
        raise RuntimeError(f"{tile}: existing package requires manual inspection; never overwritten") from e

def publish_catalog(dest):
    records = []
    for path in sorted(dest.glob("*.json")):
        if re.fullmatch(r"[NS]\d{2}[EW]\d{3}", path.stem):
            records.append(existing(dest,path.stem))
    atomic_json(dest / "catalog.json", {
        "schema_version": 1, "type": "satellite", "source": "ESA WorldCover Sentinel-2",
        "year": 2021, "license": LICENSE, "attribution": ATTR,
        "packages": records,
    })

def select(index, bbox):
    from osgeo import ogr
    ds = ogr.Open(str(index), 0)
    if ds is None:
        raise ValueError("Cannot open ESA index")
    layer = ds.GetLayer(0)
    layer.SetSpatialFilterRect(*bbox)
    records = {}
    for feature in layer:
        tile = feature.GetField("tile")
        uri = feature.GetField("s2_rgbnir_2021")
        if not tile or not re.fullmatch(r"[NS]\d{2}[EW]\d{3}",tile):
            raise ValueError("Invalid tile ID")
        if not uri:
            continue
        key = uri.removeprefix("s3://esa-worldcover-s2/")
        if not re.fullmatch(r"rgbnir/2021/[NS]\d{2}/ESA_WorldCover_10m_2021_v200_"+tile+r"_S2RGBNIR\.tif",key):
            raise ValueError("Unexpected source: "+uri)
        lat = int(tile[1:3]) * (1 if tile[0]=="N" else -1)
        lon = int(tile[4:7]) * (1 if tile[3]=="E" else -1)
        # Exclude cells merely touching the bounding rectangle.
        if lon >= bbox[2] or lon+1 <= bbox[0] or lat >= bbox[3] or lat+1 <= bbox[1]:
            continue
        records[tile] = (BUCKET+quote(key,safe="/"), [lon,lat,lon+1,lat+1])
    return sorted(records.items())

def build(dest, staging, tile, url, bounds):
    if shutil.disk_usage(staging).free < RESERVE + 3*1024**3:
        raise RuntimeError("Insufficient free space (10 GiB reserve + 3 GiB working allowance)")
    with tempfile.TemporaryDirectory(prefix=tile+".", dir=staging) as d:
        w=Path(d)
        src=w/"source.tif"; vrt=w/"rgb.vrt"; merc=w/"rgb3857.tif"; out=w/(tile+".mbtiles")
        run("curl","--fail","--location","--proto","=https","--proto-redir","=https","--retry","3","--max-time","1800","--max-filesize",str(2*1024**3),url,"-o",src)
        run("gdal_translate","-of","VRT","-b","3","-b","2","-b","1","-ot","Byte","-scale","0","3000","0","255","-exponent","0.8",src,vrt)
        run("gdalwarp","-overwrite","-t_srs","EPSG:3857","-tr","19.109257071294","19.109257071294","-tap","-r","bilinear","-wm","128","-co","TILED=YES","-co","COMPRESS=DEFLATE",vrt,merc)
        run("gdal_translate","-of","MBTILES","-co","TILE_FORMAT=JPEG","-co","QUALITY=80","-co","NAME=QAZ TRAIL Satellite "+tile,"-co","DESCRIPTION="+ATTR,merc,out)
        run("gdaladdo","-r","average",out,"2","4","8","16","32")
        levels=validate(out)
        record={"id":tile,"name":"QAZ TRAIL Satellite "+tile,"type":"satellite","format":"mbtiles","source":"ESA WorldCover Sentinel-2","year":2021,"license":LICENSE,"attribution":ATTR,"bounds":bounds,"minzoom":8,"maxzoom":13,"file":out.name,"size_bytes":out.stat().st_size,"sha256":digest(out),"tiles":sum(n for z,n in levels)}
        if shutil.disk_usage(dest).free < RESERVE:
            raise RuntimeError("Disk reserve reached")
        if (dest/out.name).exists() or (dest/(tile+".json")).exists():
            raise RuntimeError("Package appeared during build")
        os.chmod(out,0o644)
        os.replace(out,dest/out.name)
        atomic_json(dest/(tile+".json"),record)
        return record

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,default=Path("/srv/qaz-trail"))
    p.add_argument("--bbox",type=float,nargs=4,default=BBOX,metavar=("W","S","E","N"))
    p.add_argument("--limit",type=int,default=0,help="Maximum new packages; 0 means all selected")
    p.add_argument("--list",action="store_true",help="Only list selected cells")
    args=p.parse_args()
    w,s,e,n=args.bbox
    if not (-180<=w<e<=180 and -60<=s<n<=83) or args.limit<0:
        p.error("Invalid bbox or limit")
    root=args.root.resolve()
    dest=root/"maps/satellite"; staging=root/"staging/satellite"
    dest.mkdir(parents=True,exist_ok=True); staging.mkdir(parents=True,exist_ok=True)
    if dest.stat().st_dev != staging.stat().st_dev:
        raise RuntimeError("Staging and public directory must be on the same filesystem")
    os.environ["GDAL_CACHEMAX"]="128"
    os.environ["GDAL_NUM_THREADS"]="1"
    with (staging/"builder.lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        index=staging/"worldcover_grid.fgb"
        if not index.exists():
            temp=staging/"worldcover_grid.download"
            run("curl","-fL","--retry","3","--max-time","180",INDEX,"-o",temp)
            os.replace(temp,index)
        selected=select(index,args.bbox)
        print(f"SELECTED {len(selected)} cells (rectangle, not national boundary)",flush=True)
        if args.list:
            for tile,(url,bounds) in selected: print(tile,url)
            return
        publish_catalog(dest)
        done=0
        for i,(tile,(url,bounds)) in enumerate(selected,1):
            print(f"[{i}/{len(selected)}] {tile}",flush=True)
            if existing(dest,tile):
                print("SKIP verified",flush=True)
                continue
            record=build(dest,staging,tile,url,bounds)
            publish_catalog(dest)
            done+=1
            print(f"READY {tile} {record['size_bytes']} bytes, new={done}",flush=True)
            if args.limit and done>=args.limit: break
        print(f"COMPLETE: {done} new packages",flush=True)

if __name__=="__main__":
    main()
