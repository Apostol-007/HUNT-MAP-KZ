#!/usr/bin/env python3
"""Replace legacy cells individually. No permanent duplicate of a replaced cell."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import sqlite3
import tempfile
import time
from build_satellite import atomic_json, digest
from build_satellite_v2 import build, discover, ATTR, RESERVE, SourceUnavailable

class CoverageGap(RuntimeError):
    pass

def read(p):
    return json.loads(p.read_text())

def verify(p, record):
    if p.stat().st_size!=record["size_bytes"] or digest(p)!=record["sha256"]:
        raise RuntimeError("Checksum mismatch")
    with sqlite3.connect(p.resolve().as_uri()+"?mode=ro&immutable=1",uri=True) as db:
        if db.execute("PRAGMA quick_check").fetchone()!=("ok",):
            raise RuntimeError("SQLite integrity")
        return db.execute("SELECT zoom_level,count(*) FROM tiles GROUP BY zoom_level ORDER BY zoom_level").fetchall()

def verify_coverage(old,new,bounds):
    # Check all former tile keys and opacity inside the cell. Never replace
    # a valid old tile with missing imagery. System Python uses GDAL.
    from osgeo import gdal
    import math
    import numpy as np
    gdal.UseExceptions()
    with sqlite3.connect(old.resolve().as_uri()+"?mode=ro",uri=True) as a_db, sqlite3.connect(new.resolve().as_uri()+"?mode=ro",uri=True) as b_db:
        for z,x,tms in a_db.execute("SELECT zoom_level,tile_column,tile_row FROM tiles"):
            n=2**z; y=n-1-tms
            def px(lon): return (lon+180)/360*n*256-x*256
            def py(lat): return (1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2*n*256-y*256
            l=max(0,math.ceil(px(bounds[0])-.5)); rr=min(256,math.ceil(px(bounds[2])-.5))
            t=max(0,math.ceil(py(bounds[3])-.5)); bb=min(256,math.ceil(py(bounds[1])-.5))
            if rr<=l or bb<=t: continue
            data=b_db.execute("SELECT tile_data FROM tiles WHERE zoom_level=? AND tile_column=? AND tile_row=?",(z,x,tms)).fetchone()
            if not data: raise CoverageGap(f"Missing tile Z{z}/{x}/{y}")
            vp="/vsimem/qaz-check.png"
            gdal.FileFromMemBuffer(vp,data[0])
            try:
                im=gdal.Open(vp)
                if im.RasterCount==4:
                    alpha=im.GetRasterBand(4).ReadAsArray(l,t,rr-l,bb-t)
                    if np.any(alpha<255): raise CoverageGap(f"Z{z}/{x}/{y}: {int(np.count_nonzero(alpha<255))} non-opaque pixels of {alpha.size}")
                elif im.RasterCount!=3: raise RuntimeError("Unexpected raster format")
                im=None
            finally: gdal.Unlink(vp)

def build_replacement(scratch,old,bounds):
    failures=[]
    for quarter in ("Q3","Q2"):
        try:
            print("TRY",quarter,flush=True)
            tiles=discover([bounds[0]-.025,bounds[1]-.025,bounds[2]+.025,bounds[3]+.025],quarter)
            rec=build(scratch/quarter,bounds,tiles,quarter)
            new=scratch/quarter/"maps/satellite-v2/pilot.mbtiles"
            levels=verify(new,rec)
            if [z for z,n in levels]!=list(range(8,14)): raise CoverageGap("Missing zoom levels")
            verify_coverage(old,new,bounds)
            return new,rec,levels
        except (CoverageGap,SourceUnavailable) as e:
            failures.append(quarter+": "+str(e))
            print("RETRY QUARTER",quarter,str(e),flush=True)
            shutil.rmtree(scratch/quarter,ignore_errors=False) if (scratch/quarter).exists() else None
    raise CoverageGap("; ".join(failures))

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,default=Path("/srv/qaz-trail"))
    p.add_argument("--limit",type=int,default=0)
    a=p.parse_args()
    if a.limit<0: p.error("Negative limit")
    root=a.root.resolve(); sat=root/"maps/satellite"; stage=root/"staging/satellite"
    stage.mkdir(parents=True,exist_ok=True)
    status=sat/"migration.json"
    with (stage/"builder.lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        catalog=read(sat/"catalog.json")
        rows=catalog["packages"]
        # Keep the catalog order stable after sorting, prioritize the Almaty region.
        rows.sort(key=lambda r: ((r["bounds"][0]+r["bounds"][2])/2-77.0)**2+((r["bounds"][1]+r["bounds"][3])/2-43.4)**2)
        if not rows: raise RuntimeError("Empty legacy catalog")
        done=0
        blocked=[]
        def report(state,cell="",error=""):
            atomic_json(status,{"state":state,"cell":cell,"error":error[:500],"total":len(rows),
                "converted":sum(r.get("period") in ("2025-Q3","2025-Q2") for r in rows),
                "blocked":len(blocked),"blocked_cells":blocked[-30:],"free_bytes":shutil.disk_usage(root).free,"updated":time.time()})
        report("running")
        for index,row in enumerate(rows):
            cell=row["id"]
            if not re.fullmatch(r"[NS]\d{2}[EW]\d{3}",cell): raise ValueError("Invalid cell")
            old=sat/(cell+".mbtiles"); meta=sat/(cell+".json")
            try:
                # The manifest is the commit record. Recover metadata after a completed cutover.
                pending=sat/(cell+".pending.json")
                if pending.exists():
                    candidate=read(pending)
                    if candidate.get("id")!=cell: raise RuntimeError("Invalid pending record")
                    if old.is_file() and digest(old)==candidate["sha256"]:
                        atomic_json(meta,candidate); rows[index]=candidate
                        atomic_json(sat/"catalog.json",catalog); pending.unlink()
                        row=candidate
                    elif old.is_file() and digest(old)==row["sha256"]:
                        pending.unlink()
                    else: raise RuntimeError("Interrupted publication requires inspection")
                if row.get("period") in ("2025-Q3","2025-Q2"):
                    verify(old,row)
                    continue
                report("running",cell)
                print("BUILD",cell,flush=True)
                verify(old,row)
                bounds=row["bounds"]
                if len(bounds)!=4 or not (46<=bounds[0]<bounds[2]<=88 and 40<=bounds[1]<bounds[3]<=56 and bounds[2]-bounds[0]<=1.01 and bounds[3]-bounds[1]<=1.01):
                    raise RuntimeError("Unexpected bounds")
                if shutil.disk_usage(root).free<RESERVE+3*1024**3: raise RuntimeError("Disk reserve")
                with tempfile.TemporaryDirectory(prefix="replace-"+cell+"-",dir=stage) as d:
                    scratch=Path(d)
                    new,rec,levels=build_replacement(scratch,old,bounds)
                    if shutil.disk_usage(root).free<RESERVE: raise RuntimeError("Disk reserve before publication")
                    candidate={**row,"source":ATTR,"year":2025,"period":rec["period"],"attribution":ATTR,
                        "size_bytes":rec["size_bytes"],"sha256":rec["sha256"],"tiles":sum(n for z,n in levels)}
                    atomic_json(pending,candidate)
                    # Atomic replacement: old file is unlinked by rename, no second archive.
                    os.replace(new,old)
                    atomic_json(meta,candidate); rows[index]=candidate
                    atomic_json(sat/"catalog.json",catalog); pending.unlink()
                done+=1; report("running",cell)
                print("REPLACED",cell,flush=True)
                if a.limit and done>=a.limit: break
            except (CoverageGap, SourceUnavailable) as e:
                if shutil.disk_usage(root).free<RESERVE+3*1024**3:
                    report("failed",cell,"Disk reserve"); raise RuntimeError("Disk reserve") from e
                blocked.append({"cell":cell,"reason":str(e)})
                report("running",cell,str(e))
                print("SKIPPED",cell,str(e),flush=True)
                continue
            except Exception as e:
                report("failed",cell,str(e)); raise
        report("complete" if all(r.get("period") in ("2025-Q3","2025-Q2") for r in rows) else "partial" if blocked else "paused")
if __name__=="__main__":
    os.environ.update(GDAL_CACHEMAX="128",GDAL_NUM_THREADS="1",GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR",GDAL_HTTP_TIMEOUT="60",GDAL_HTTP_MAX_RETRY="2")
    main()
