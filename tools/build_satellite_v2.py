#!/usr/bin/env python3
"""Build a separate, bounded Sentinel-2 quarterly RGB mosaic for QAZ TRAIL.
GDAL system Python, no credentials. Never modify the legacy catalog.
"""
import argparse
import fcntl
import json
import math
import os
from pathlib import Path
import re
import shutil
import sqlite3
import tempfile
import subprocess
import time
import urllib.request
from build_satellite import atomic_json, digest, run

BASE = "https://data.source.coop/tge-labs/sentinel-2-quarterly-cloudless-mosaics"
SEARCH = "https://stac.dataspace.copernicus.eu/v1/search"
ATTR = "Modified Copernicus Sentinel data 2025, via Taylor Geospatial / Source Cooperative"
RESERVE = 10 * 1024**3

class SourceUnavailable(RuntimeError):
    pass

def warp_source(*args):
    for attempt in range(3):
        try:
            run(*args)
            return
        except subprocess.CalledProcessError as e:
            if attempt == 2: raise SourceUnavailable(f"Source warp failed after 3 attempts: {args[-2]}") from e
            time.sleep(5 * (attempt + 1))
PILOT = (76.8, 43.0, 78.0, 44.0)
# Summer 2025; fixed reproducible season, not a live satellite feed.
YEAR, QUARTER = 2025, "Q3"

def discover(bounds, quarter=QUARTER):
    intervals={"Q2":"2025-04-01T00:00:00Z/2025-06-30T23:59:59Z","Q3":"2025-07-01T00:00:00Z/2025-09-30T23:59:59Z"}
    if quarter not in intervals: raise ValueError("Unsupported quarter")
    query = {"collections":["sentinel-2-global-mosaics"],"bbox":list(bounds),
             "datetime":intervals[quarter],"limit":100}
    req = urllib.request.Request(SEARCH, data=json.dumps(query).encode(),
                                 headers={"Content-Type":"application/json"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=60) as res:
                raw = res.read(8_000_001)
            break
        except OSError as e:
            if attempt==2: raise SourceUnavailable(f"STAC {quarter}: {e}") from e
            time.sleep(5*(attempt+1))
    if len(raw)>8_000_000: raise ValueError("STAC response too large")
    result = json.loads(raw)
    if any(x.get("rel")=="next" for x in result.get("links",[])):
        raise ValueError("Too many source tiles; narrow bbox")
    tiles = set()
    for feature in result.get("features",[]):
        # Extract documented mirror directory identifier from upstream metadata.
        candidates = [feature.get("id","")]
        candidates.extend(str(a.get("href","")) for a in feature.get("assets",{}).values())
        for value in candidates:
            hits = re.findall(r"(?<![A-Z0-9])([0-9]{2}[A-Z]{3}_[0-9]+_[0-9]+)(?![0-9])",value)
            tiles.update(hits)
    if not tiles: raise SourceUnavailable(f"No usable mirror tile IDs for {quarter}")
    if len(tiles)>32: raise ValueError("Too many mirror tile IDs")
    return sorted(tiles)

def fill_pinholes(path, distance=8):
    """Interpolate isolated missing pixels from their neighbours (8 px = 150 m).

    The mirror has single-pixel gaps that used to reject a whole cell after an
    hour of work. Larger holes stay transparent in the middle, so the coverage
    check still refuses a cell with genuinely missing imagery.
    Valid samples are scaled to 1..255, hence 0 in all bands means no data.
    """
    from osgeo import gdal
    gdal.UseExceptions()
    ds=gdal.Open(str(path),gdal.GA_Update)
    alpha=ds.GetRasterBand(4)
    width,height=ds.RasterXSize,ds.RasterYSize
    missing=sum(int((alpha.ReadAsArray(0,y,width,min(256,height-y))<255).sum()) for y in range(0,height,256))
    if not missing: return 0
    for i in (1,2,3):
        gdal.FillNodata(ds.GetRasterBand(i),alpha,distance,0)
    left=0
    for y in range(0,height,256):
        h=min(256,height-y)
        empty=(ds.ReadAsArray(0,y,width,h)[:3]==0).any(axis=0)
        mask=alpha.ReadAsArray(0,y,width,h)
        mask[:]=255; mask[empty]=0
        left+=int(empty.sum())
        alpha.WriteArray(mask,0,y)
    ds=None
    return missing-left

def build(root, bounds, tiles, quarter=QUARTER):
    if quarter not in ("Q2","Q3"): raise ValueError("Unsupported quarter")
    from osgeo import gdal
    gdal.UseExceptions()
    if not gdal.GetDriverByName("WEBP") or "WEBP" not in (gdal.GetDriverByName("MBTiles").GetMetadataItem("DMD_CREATIONOPTIONLIST") or ""):
        raise RuntimeError("GDAL MBTiles WebP support required; no source download started")
    dest=root/"maps/satellite-v2"; staging=root/"staging/satellite-v2"
    dest.mkdir(parents=True,exist_ok=True); staging.mkdir(parents=True,exist_ok=True)
    if dest.stat().st_dev!=staging.stat().st_dev: raise RuntimeError("Different filesystems")
    if shutil.disk_usage(staging).free < RESERVE+3*1024**3: raise RuntimeError("Disk reserve")
    with (staging/"builder.lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        catalog=dest/"catalog.json"
        if catalog.exists():
            old=json.loads(catalog.read_text())
            if old.get("bounds")==list(bounds) and old.get("tiles")==tiles and old.get("period")==f"{YEAR}-{quarter}":
                p=dest/old["file"]
                if p.is_file() and digest(p)==old["sha256"]: return old
            raise RuntimeError("Existing v2 catalog differs; keep it for manual inspection")
        with tempfile.TemporaryDirectory(dir=staging) as tmp:
            work=Path(tmp); rasters=[]
            # Buffer the working extent so low-zoom averaging does not introduce
            # transparent pixels on cell boundaries. API clips to catalog bounds.
            padded=(bounds[0]-.025,bounds[1]-.025,bounds[2]+.025,bounds[3]+.025)
            for tile in tiles:
                print("SOURCE",tile,flush=True)
                inputs=[]
                for band in ("B04","B03","B02"):
                    src=f"/vsicurl/{BASE}/{YEAR}/{quarter}/{tile}/{band}.tif"
                    # Read only intersecting windows, at a bounded Web Mercator resolution.
                    out=work/f"{tile}-{band}.tif"
                    warp_source("gdalwarp","-overwrite","-t_srs","EPSG:3857","-te_srs","EPSG:4326","-te",*padded,
                        "-tr",19.109257071294,19.109257071294,"-tap","-r","bilinear","-srcnodata","-32768","-dstnodata","-32768",
                        "-wm","64","-co","TILED=YES","-co","COMPRESS=DEFLATE",src,out)
                    inputs.append(out)
                vrt=work/f"{tile}.vrt"
                run("gdalbuildvrt","-separate",vrt,*inputs)
                rgb=work/f"{tile}-rgb.tif"
                run("gdal_translate","-ot","Byte","-scale","0","3000","1","255","-exponent","0.55",
                    "-a_nodata","0","-co","TILED=YES","-co","COMPRESS=DEFLATE",vrt,rgb)
                # Explicitly preserve missing pixels: scale must not turn nodata into imagery.
                ds=gdal.Open(str(rgb),gdal.GA_Update); source=gdal.Open(str(vrt))
                for y in range(0,ds.RasterYSize,128):
                    h=min(128,ds.RasterYSize-y)
                    mask=source.ReadAsArray(0,y,ds.RasterXSize,h)
                    invalid=(mask==-32768).any(axis=0)
                    for i in range(1,4):
                        b=ds.GetRasterBand(i); a=b.ReadAsArray(0,y,ds.RasterXSize,h); a[invalid]=0; b.WriteArray(a,0,y)
                ds=None; source=None
                rasters.append(rgb)
                if shutil.disk_usage(staging).free<RESERVE+1024**3: raise RuntimeError("Disk reserve")
            mosaic=work/"mosaic.vrt"
            run("gdalbuildvrt","-srcnodata","0","-vrtnodata","0",mosaic,*rasters)
            # Derive alpha from actual nodata rather than VRT rectangular footprints.
            rgba=work/"mosaic-rgba.tif"
            run("gdalwarp","-overwrite","-srcnodata","0 0 0","-dstalpha","-wo","UNIFIED_SRC_NODATA=YES","-wm","64","-co","TILED=YES","-co","COMPRESS=DEFLATE",mosaic,rgba)
            filled=fill_pinholes(rgba)
            if filled: print("FILLED",filled,"isolated nodata pixels",flush=True)
            package=work/"pilot.mbtiles"
            run("gdal_translate","-of","MBTILES","-co","TILE_FORMAT=WEBP","-co","QUALITY=82","-co",f"NAME=QAZ TRAIL Sentinel-2 {YEAR} {quarter}","-co","DESCRIPTION="+ATTR,rgba,package)
            run("gdaladdo","-r","average","--config","MBTILES_TILE_FORMAT","WEBP",package,2,4,8,16,32)
            with sqlite3.connect(package) as db:
                if db.execute("PRAGMA quick_check").fetchone()!=("ok",): raise ValueError("MBTiles integrity")
                levels=db.execute("SELECT zoom_level,count(*) FROM tiles GROUP BY zoom_level ORDER BY zoom_level").fetchall()
                if [x[0] for x in levels]!=list(range(8,14)): raise ValueError("Unexpected zoom levels")
            # Verify a preview before exposing anything as production.
            preview=work/"preview.png"
            run("gdal_translate","-of","PNG","-outsize","1200","0",rgba,preview)
            record={"version":2,"source":ATTR,"period":f"{YEAR}-{quarter}","bounds":list(bounds),"tiles":tiles,
                    "file":"pilot.mbtiles","sha256":digest(package),"size_bytes":package.stat().st_size,"levels":levels}
            os.chmod(package,0o644); os.replace(package,dest/"pilot.mbtiles")
            os.chmod(preview,0o644); os.replace(preview,dest/"preview.png")
            atomic_json(catalog,record)
            return record

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,default=Path("/srv/qaz-trail"))
    p.add_argument("--bbox",type=float,nargs=4,default=PILOT)
    p.add_argument("--tile",action="append",default=[],help="Verified mirror ID; repeat for each intersecting tile")
    p.add_argument("--list",action="store_true")
    a=p.parse_args(); w,s,e,n=a.bbox
    if not (46<=w<e<=88 and 40<=s<n<=56 and e-w<=2 and n-s<=2): p.error("Bounded pilot only")
    os.environ.update(GDAL_CACHEMAX="128",GDAL_NUM_THREADS="1",GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR",GDAL_HTTP_TIMEOUT="60",GDAL_HTTP_MAX_RETRY="2")
    tiles=sorted(set(a.tile)) if a.tile else discover(a.bbox)
    if not tiles or len(tiles)>32 or not all(re.fullmatch(r"[0-9]{2}[A-Z]{3}_[0-9]+_[0-9]+",t) for t in tiles): p.error("Invalid mirror tiles")
    print(json.dumps({"bounds":list(a.bbox),"tiles":tiles,"period":"2025-Q3"}),flush=True)
    if not a.list: print(json.dumps(build(a.root,a.bbox,tiles),ensure_ascii=False),flush=True)
if __name__=="__main__": main()
