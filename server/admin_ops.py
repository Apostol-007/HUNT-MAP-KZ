"""Private operations API. Accessible only through authenticated admin vhost.
No arbitrary shell commands or user-provided filesystem paths.
"""
import json
import sqlite3
from contextlib import closing
from pydantic import BaseModel, Field
import os
import re
import shutil
import socket
import subprocess
import time
from pathlib import Path
from typing import Literal
from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import JSONResponse

router = APIRouter(prefix="/ops/v2")
ROOT = Path(os.environ.get("QAZ_DATA_ROOT", "/srv/qaz-trail"))
UNIT = "qaz-satellite-worker.service"
LEGACY_UNIT = "qaz-satellite-builder.service"
SERVICES = ("qaz-trail.service", "nginx.service", UNIT, "qaz-valhalla.service", "certbot.timer")

def private(request: Request, mutation=False):
    if request.headers.get("x-qaz-admin") != "1" or not request.headers.get("x-qaz-user"):
        raise HTTPException(403, "Admin gateway required")
    if mutation and (request.headers.get("origin") != "https://admin.qaztrail.kz" or
                     request.headers.get("x-qaz-action") != "satellite"):
        raise HTTPException(403, "Invalid action origin")

def command(args, timeout=4):
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout, check=False)
        return p.returncode, p.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return -1, ""

def unit_state(unit):
    code, out = command(["/usr/bin/systemctl", "show", unit, "--property=LoadState,ActiveState,SubState,Result", "--no-pager"])
    if code: return {"name":unit,"state":"unknown","substate":"","result":""}
    fields = dict(line.split("=",1) for line in out.splitlines() if "=" in line)
    return {"name":unit,"state":fields.get("ActiveState","unknown"),"substate":fields.get("SubState",""),"result":fields.get("Result",""),"loaded":fields.get("LoadState","")}

def builder_state():
    worker=unit_state(UNIT)
    # Avoid querying a stale transient unit after systemd has removed its fragment.
    if Path("/run/systemd/transient/qaz-satellite-builder.service").exists():
        legacy=unit_state(LEGACY_UNIT)
        if legacy["state"] in ("active","activating","deactivating","reloading"):
            return {**legacy,"name":UNIT,"actual_unit":LEGACY_UNIT}
    return {**worker,"actual_unit":UNIT}

def broker(action):
    try:
        with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as client:
            client.settimeout(8)
            client.connect("/run/qaz-admin-control/control.sock")
            client.sendall(action.encode("ascii")+b"\n")
            client.shutdown(socket.SHUT_WR)
            chunks=[]
            remaining=65536
            while remaining:
                part=client.recv(min(4096,remaining))
                if not part: break
                chunks.append(part)
                remaining-=len(part)
        result=json.loads(b"".join(chunks))
        return int(result["code"]),str(result["output"])
    except (OSError,ValueError,KeyError):
        return -1,""

def catalog():
    p = ROOT/"maps/satellite/catalog.json"
    if not p.is_file(): return []
    if p.stat().st_size > 2_000_000: raise HTTPException(503,"Catalog too large")
    rows=json.loads(p.read_text()).get("packages",[])
    return [r for r in rows if isinstance(r,dict) and re.fullmatch(r"[NS][0-9]{2}[EW][0-9]{3}",str(r.get("id","")))]

def file_status(relative):
    p=ROOT/relative
    return {"present":p.is_file(),"bytes":p.stat().st_size if p.is_file() else 0}

def tcp_ready(port):
    try:
        with socket.create_connection(("127.0.0.1",port),timeout=.25): return True
    except OSError: return False

def read_metrics():
    mem={}
    for line in Path("/proc/meminfo").read_text().splitlines():
        k,v=line.split(":",1)
        if k in ("MemTotal","MemAvailable","SwapTotal","SwapFree"): mem[k]=int(v.split()[0])*1024
    ticks=list(map(int,Path("/proc/stat").read_text().splitlines()[0].split()[1:9]))
    disk=shutil.disk_usage(ROOT)
    return {"timestamp":time.time(),"hostname":socket.gethostname(),"uptime":float(Path("/proc/uptime").read_text().split()[0]),
            "cores":os.cpu_count(),"cpu_total":sum(ticks),"cpu_idle":ticks[3]+ticks[4],
            "memory":mem,"disk":{"total":disk.total,"used":disk.used,"free":disk.free},
            "load":os.getloadavg()}

@router.get("/metrics")
def metrics(request: Request):
    private(request)
    return JSONResponse(read_metrics(),headers={"Cache-Control":"no-store"})

@router.get("/overview")
def overview(request: Request):
    private(request)
    rows=catalog()
    migration_path=ROOT/"maps/satellite/migration.json"
    migration={}
    if migration_path.is_file() and migration_path.stat().st_size<16384:
        try: migration=json.loads(migration_path.read_text())
        except (OSError,ValueError): pass
    if not isinstance(migration,dict): migration={}
    migration["converted"]=sum(r.get("period") in ("2025-Q3","2025-Q2") for r in rows)
    migration["total"]=len(rows)
    migration["worker"]=builder_state()["state"]
    if migration.get("state")=="running" and migration["worker"] not in ("active","activating"): migration["state"]="interrupted"
    return {**read_metrics(),"migration":migration,"services":[builder_state() if s==UNIT else unit_state(s) for s in SERVICES],
            "satellite":{"count":len(rows),"bytes":sum(int(r.get("size_bytes",0)) for r in rows),"target":671,"target_note":"Прямоугольник исходной задачи ESA, не граница Казахстана"},
            "address":file_status("maps/addresses-v2/kazakhstan_addresses.sqlite"),
            "valhalla":file_status("maps/valhalla/valhalla_tiles.tar"),
            "routing_port":tcp_ready(8002)}

@router.get("/packages")
def packages(request: Request):
    private(request)
    return {"packages":catalog()}

@router.get("/journal")
def journal(request: Request):
    private(request)
    code,out=broker("journal")
    if code: raise HTTPException(503,"Satellite journal unavailable")
    return {"lines":out[-24000:].splitlines()}

# Read-only inventory and bounded verification: never accept arbitrary paths.
DATASETS = {"addresses": "maps/addresses-v2/kazakhstan_addresses.sqlite",
            "valhalla": "maps/valhalla/valhalla_tiles.tar"}
def inventory():
    items=[]
    for key,relative in DATASETS.items():
        p=ROOT/relative
        if p.is_file():
            items.append({"id":key,"name":p.name,"bytes":p.stat().st_size,
                          "modified":p.stat().st_mtime,"kind":"dataset"})
    for p in sorted((ROOT/"releases").glob("*.ipa")):
        if p.is_file() and not p.is_symlink() and re.fullmatch(r"[A-Za-z0-9_.-]{1,120}\.ipa",p.name):
            items.append({"id":p.name,"name":p.name,"bytes":p.stat().st_size,
                          "modified":p.stat().st_mtime,"kind":"release"})
    return items[:1000]

@router.get("/inventory")
def inventory_endpoint(request:Request):
    private(request)
    return {"items":inventory()}

@router.get("/route-check")
def route_check(request:Request):
    private(request)
    # Fixed smoke-test coordinates in Almaty; no external service.
    from server.web_map import route
    result=route(points="43.2383,76.9456;43.2565,76.9285",mode="auto")
    summary=result["trip"]["summary"]
    return {"length_km":summary["length"],"seconds":summary["time"]}

@router.get("/address-check")
def address_check(request:Request):
    private(request)
    from server.web_map import search
    rows=search(q="Алматы")
    return {"matches":len(rows),"query":"Алматы","sample":[r["name"] for r in rows[:5]]}

@router.get("/grounds")
def ground_inventory(request:Request):
    private(request)
    path=ROOT/"boundaries/catalog.json"
    if not path.is_file(): return {"items":[]}
    if path.stat().st_size>2_000_000: raise HTTPException(503,"Catalog too large")
    records=json.loads(path.read_text())
    if not isinstance(records,list): raise HTTPException(503,"Invalid grounds catalog")
    return {"items":[{"id":str(x.get("ground_id","")),"name":str(x.get("name",""))} for x in records[:1000] if isinstance(x,dict)]}

# Package verification is read-only and serialised to protect the small VPS.
import hashlib
import sqlite3
import threading
from contextlib import closing
from pydantic import BaseModel, Field

verify_lock=threading.Lock()
PLAN = ROOT/"staging/admin-uploads/satellite-plan.json"

@router.get("/satellite/coverage")
def satellite_coverage(request:Request):
    private(request)
    return {"packages":catalog(),"bounds":[46,40,88,56]}

@router.get("/satellite/verify/{cell}")
def verify_cell(cell:str,request:Request):
    private(request)
    if not re.fullmatch(r"[NS][0-9]{2}[EW][0-9]{3}",cell): raise HTTPException(404,"Unknown cell")
    row=next((r for r in catalog() if r["id"]==cell),None)
    if row is None: raise HTTPException(404,"Cell not published")
    p=ROOT/"maps/satellite"/(cell+".mbtiles")
    if not p.is_file() or p.is_symlink(): raise HTTPException(409,"Package missing")
    if p.stat().st_size!=row["size_bytes"]: raise HTTPException(409,"Size mismatch")
    if p.stat().st_size>256*1024**2: raise HTTPException(422,"Package exceeds interactive check limit")
    if not verify_lock.acquire(blocking=False): raise HTTPException(409,"Verification already running")
    try:
        with p.open("rb") as f: digest=hashlib.file_digest(f,"sha256").hexdigest()
        with closing(sqlite3.connect(p.as_uri()+"?mode=ro&immutable=1",uri=True)) as db:
            end=time.monotonic()+5
            db.set_progress_handler(lambda:int(time.monotonic()>end),10000)
            check=db.execute("PRAGMA quick_check").fetchall()==[("ok",)]
            levels=db.execute("SELECT zoom_level,count(*) FROM tiles GROUP BY zoom_level ORDER BY zoom_level").fetchall()
        return {"id":cell,"sha256":digest,"checksum_ok":digest==row.get("sha256"),"sqlite_ok":check,"levels":levels,"tile_count_ok":sum(n for z,n in levels)==row.get("tiles"),"zoom_ok":[z for z,n in levels]==list(range(8,14))}
    except (sqlite3.Error,OSError): raise HTTPException(503,"Package verification failed or timed out")
    finally: verify_lock.release()

class SatellitePlan(BaseModel):
    west:float=Field(ge=46,le=88)
    south:float=Field(ge=40,le=56)
    east:float=Field(ge=46,le=88)
    north:float=Field(ge=40,le=56)
    limit:int=Field(default=0,ge=0,le=672)

@router.get("/satellite/plan")
def get_plan(request:Request):
    private(request)
    return json.loads(PLAN.read_text()) if PLAN.is_file() else {"west":46,"south":40,"east":88,"north":56,"limit":0}

def require_satellite_mutation(request: Request):
    private(request, True)

@router.post("/satellite/plan", dependencies=[Depends(require_satellite_mutation)])
def set_plan(plan:SatellitePlan,request:Request):
    if not plan.west<plan.east or not plan.south<plan.north: raise HTTPException(422,"Invalid bounds")
    import tempfile
    if not PLAN.parent.is_dir(): raise HTTPException(503,"Plan storage not configured")
    with tempfile.NamedTemporaryFile(mode="w",dir=PLAN.parent,delete=False) as f:
        temp=Path(f.name)
        json.dump(plan.model_dump(),f)
        f.flush()
        os.fsync(f.fileno())
    try: os.replace(temp,PLAN)
    finally: temp.unlink(missing_ok=True)
    print(json.dumps({"event":"satellite_plan","user":request.headers["x-qaz-user"],"plan":plan.model_dump()}),flush=True)
    return {"saved":True,"applies":"next_start"}

# Register the parameterized action route after exact satellite endpoints.
@router.post("/satellite/{action}")
def satellite_action(action:Literal["start","stop"],request:Request):
    private(request,True)
    # One exact, root-owned helper with a fixed unit and fixed arguments.
    code,_=broker(action)
    if code: raise HTTPException(503,"Action failed; inspect service state")
    return JSONResponse({"accepted":True,"service":builder_state()})


class MonitorAlias(BaseModel):
    name: str = Field(max_length=80)

def monitor_path():
    return Path(os.environ.get("QAZ_MONITOR_DB", str(ROOT / "staging/admin-uploads/monitoring.sqlite")))

@router.get("/monitoring/devices")
def monitoring_devices(request: Request):
    private(request)
    path = monitor_path()
    if not path.is_file():
        return JSONResponse({"devices": [], "configured": False}, headers={"Cache-Control":"no-store"})
    now = time.time()
    with closing(sqlite3.connect(path.as_uri()+"?mode=ro", uri=True, timeout=2)) as db:
        db.row_factory = sqlite3.Row
        aliases = db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='device_aliases'").fetchone()
        extra = ", a.name AS alias" if aliases else ", NULL AS alias"
        join = " LEFT JOIN device_aliases a ON a.device_id=d.id" if aliases else ""
        rows = db.execute("SELECT d.id,d.label,d.lat,d.lon,d.accuracy,d.measured_at,d.received_at"+extra+
            " FROM devices d"+join+" WHERE d.consent_at IS NOT NULL ORDER BY d.received_at DESC LIMIT 5000").fetchall()
    devices=[]
    for row in rows:
        item=dict(row)
        fresh=item["measured_at"] is not None and item["received_at"] is not None and now-86400 <= item["measured_at"] <= now+5 and now-86400 <= item["received_at"] <= now+5 and item["lat"] is not None and item["lon"] is not None and item["accuracy"] is not None and -90<=item["lat"]<=90 and -180<=item["lon"]<=180 and 0<=item["accuracy"]<=100
        item["status"]="online" if fresh and now-item["measured_at"]<=60 and now-item["received_at"]<=60 else "offline" if fresh else "waiting"
        if not fresh:
            for key in ("lat","lon","accuracy","measured_at","received_at"): item[key]=None
        devices.append(item)
    return JSONResponse({"configured": True, "devices":devices},headers={"Cache-Control":"no-store"})

@router.put("/monitoring/devices/{device_id}/alias")
def monitoring_alias(device_id: str, body: MonitorAlias, request: Request):
    private(request)
    if request.headers.get("origin")!="https://admin.qaztrail.kz" or request.headers.get("x-qaz-action")!="monitoring":
        raise HTTPException(403,"Invalid action origin")
    if not re.fullmatch(r"[a-f0-9]{32}",device_id) or not monitor_path().is_file():
        raise HTTPException(404,"Device not found")
    with closing(sqlite3.connect(monitor_path(),timeout=5)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        if not db.execute("SELECT 1 FROM devices WHERE id=? AND consent_at IS NOT NULL",(device_id,)).fetchone():
            raise HTTPException(404,"Device not found")
        db.execute("CREATE TABLE IF NOT EXISTS device_aliases(device_id TEXT PRIMARY KEY,name TEXT NOT NULL)")
        name=body.name.strip()
        if name: db.execute("INSERT INTO device_aliases VALUES(?,?) ON CONFLICT(device_id) DO UPDATE SET name=excluded.name",(device_id,name))
        else: db.execute("DELETE FROM device_aliases WHERE device_id=?",(device_id,))
    return {"alias":name or None}
