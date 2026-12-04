"""Private operations API. Accessible only through authenticated admin vhost.
No arbitrary shell commands or user-provided filesystem paths.
"""
import json
import os
import re
import shutil
import socket
import subprocess
import time
from pathlib import Path
from typing import Literal
from fastapi import APIRouter, HTTPException, Request
from fastapi.responses import JSONResponse

router = APIRouter(prefix="/ops/v2")
ROOT = Path(os.environ.get("QAZ_DATA_ROOT", "/srv/qaz-trail"))
UNIT = "qaz-satellite-builder.service"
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
    return {**read_metrics(),"services":[unit_state(s) for s in SERVICES],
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

@router.post("/satellite/{action}")
def satellite_action(action:Literal["start","stop"],request:Request):
    private(request,True)
    # One exact, root-owned helper with a fixed unit and fixed arguments.
    code,_=broker(action)
    if code: raise HTTPException(503,"Action failed; inspect service state")
    return JSONResponse({"accepted":True,"service":unit_state(UNIT)})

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
