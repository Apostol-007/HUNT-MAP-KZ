"""Bounded resumable IPA staging. Never overwrite an existing release."""
try:
    import fcntl
except ImportError:  # Windows development machine; uploads stay disabled there.
    fcntl = None
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import time
import zipfile
import plistlib
from contextlib import contextmanager
from fastapi import APIRouter, HTTPException, Request, Body
from pydantic import BaseModel, Field
from server.admin_ops import private, ROOT

router = APIRouter(prefix="/ops/v2/uploads")
STAGE = ROOT / "staging/admin-uploads"
DEST = ROOT / "releases"
CHUNK = 4 * 1024**2
MAX_SIZE = 2 * 1024**3
RESERVE = 10 * 1024**3
MAX_SESSIONS = 8
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,119}\.ipa",re.ASCII)
ID = re.compile(r"[a-f0-9]{64}")
SHA = ID

class UploadSpec(BaseModel):
    name: str = Field(max_length=124)
    size: int = Field(gt=0,le=MAX_SIZE)
    sha256: str = Field(min_length=64,max_length=64)

def auth(request, mutation=False):
    private(request)
    if mutation and (request.headers.get("origin")!="https://admin.qaztrail.kz" or request.headers.get("x-qaz-action")!="upload"):
        raise HTTPException(403,"Invalid upload origin")
    return request.headers["x-qaz-user"]

def ensure():
    if not STAGE.is_dir() or not DEST.is_dir():
        raise HTTPException(503,"Upload storage not configured")
    if STAGE.stat().st_dev!=DEST.stat().st_dev:
        raise HTTPException(503,"Staging and releases must be on one filesystem")

@contextmanager
def lock():
    ensure()
    if fcntl is None:
        raise HTTPException(503,"Upload locking unavailable on this platform")
    with (STAGE/".lock").open("a") as handle:
        try:
            fcntl.flock(handle,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:
            raise HTTPException(409,"Another upload operation is active; retry")
        yield

def paths(key):
    if not ID.fullmatch(key): raise HTTPException(404,"Unknown upload")
    return STAGE/(key+".json"), STAGE/(key+".part")

def read(key,user):
    meta,part=paths(key)
    if not meta.is_file(): raise HTTPException(404,"Unknown upload")
    data=json.loads(meta.read_text())
    if data["user"]!=user: raise HTTPException(404,"Unknown upload")
    return data,meta,part

def save(meta,data):
    temp=meta.with_suffix(".tmp")
    with temp.open("w") as f:
        json.dump(data,f,ensure_ascii=False)
        f.flush()
        os.fsync(f.fileno())
    os.replace(temp,meta)

def info(data,part):
    return {k:data[k] for k in ("id","name","size","sha256","state","created")} | {
        "offset":part.stat().st_size if part.exists() else data["size"] if data["state"]=="published" else 0,
        "chunk_size":CHUNK}

def audit(user,action,key,name):
    # JSON log line in the existing API journal, no secrets.
    print(json.dumps({"event":"admin_upload","user":user,"action":action,"id":key,"name":name,"time":time.time()},ensure_ascii=False),flush=True)

@router.get("")
def listing(request:Request):
    user=auth(request)
    ensure()
    result=[]
    for meta in sorted(STAGE.glob("*.json"))[:MAX_SESSIONS+100]:
        try:
            data,_,part=read(meta.stem,user)
            result.append(info(data,part))
        except (HTTPException,OSError,ValueError,KeyError):
            continue
    return {"items":result}

@router.post("")
def create(spec:UploadSpec,request:Request):
    user=auth(request,True)
    if not NAME.fullmatch(spec.name) or not SHA.fullmatch(spec.sha256):
        raise HTTPException(422,"Use ASCII IPA filename and lowercase SHA-256")
    key=hashlib.sha256(json.dumps([user,spec.name,spec.size,spec.sha256]).encode()).hexdigest()
    with lock():
        meta,part=paths(key)
        if meta.exists():
            data,_,_=read(key,user)
            return info(data,part)
        if (DEST/spec.name).exists(): raise HTTPException(409,"Release already exists; use new filename")
        pending=0
        active=0
        for m in STAGE.glob("*.json"):
            data=json.loads(m.read_text())
            if data["state"]=="staged":
                active+=1
                _,p=paths(data["id"])
                pending+=max(0,data["size"]-(p.stat().st_size if p.exists() else 0))
        if active>=MAX_SESSIONS: raise HTTPException(409,"Too many staged uploads")
        if shutil.disk_usage(STAGE).free < RESERVE+pending+spec.size:
            raise HTTPException(507,"Not enough disk space with 10 GiB reserve")
        data={"id":key,"user":user,"name":spec.name,"size":spec.size,"sha256":spec.sha256,"state":"staged","created":time.time()}
        # Recover a harmless empty orphan after a crash during creation.
        if part.exists() and part.stat().st_size: raise HTTPException(409,"Orphaned upload; contact operator")
        part.touch(mode=0o600,exist_ok=True)
        save(meta,data)
        audit(user,"create",key,spec.name)
        return info(data,part)

@router.put("/{key}")
def append(key:str,request:Request,offset:int,chunk:bytes=Body(media_type="application/octet-stream")):
    user=auth(request,True)
    if not 0<len(chunk)<=CHUNK or offset<0: raise HTTPException(422,"Invalid chunk")
    with lock():
        data,meta,part=read(key,user)
        if data["state"]!="staged": raise HTTPException(409,"Upload is not staged")
        actual=part.stat().st_size
        if offset!=actual: raise HTTPException(409,detail={"offset":actual})
        if actual+len(chunk)>data["size"]: raise HTTPException(422,"Chunk exceeds file size")
        if shutil.disk_usage(STAGE).free < RESERVE+len(chunk): raise HTTPException(507,"Disk reserve reached")
        with part.open("ab") as f:
            try:
                f.write(chunk)
                f.flush()
                os.fsync(f.fileno())
            except OSError:
                f.truncate(actual)
                raise
        return info(data,part)

def validate_ipa(part):
    try:
        with zipfile.ZipFile(part) as z:
            # Inspect metadata only; never extract or execute archive entries.
            names=[n for n in z.infolist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist",n.filename)]
            if len(names)!=1 or names[0].file_size>1024**2: raise ValueError()
            plist=plistlib.loads(z.read(names[0]))
            if not isinstance(plist,dict) or not plist.get("CFBundleIdentifier") or not plist.get("CFBundleVersion"):
                raise ValueError()
            return {"bundle":str(plist["CFBundleIdentifier"])[:200],"version":str(plist.get("CFBundleShortVersionString",""))[:100],"build":str(plist["CFBundleVersion"])[:100]}
    except (ValueError,TypeError,OSError,RuntimeError,zipfile.BadZipFile,plistlib.InvalidFileException,KeyError,OverflowError):
        raise HTTPException(422,"Invalid IPA structure")

@router.post("/{key}/publish")
def publish(key:str,request:Request):
    user=auth(request,True)
    with lock():
        data,meta,part=read(key,user)
        target=DEST/data["name"]
        if data["state"]=="published": return info(data,part)
        if part.stat().st_size!=data["size"]: raise HTTPException(409,"Upload incomplete")
        with part.open("rb") as f:
            digest=hashlib.file_digest(f,"sha256").hexdigest()
        if digest!=data["sha256"]: raise HTTPException(422,"SHA-256 mismatch; discard staged upload")
        details=validate_ipa(part)
        if shutil.disk_usage(STAGE).free<RESERVE: raise HTTPException(507,"Disk reserve reached")
        os.chmod(part,0o644)
        try:
            os.link(part,target)
        except FileExistsError:
            # Recover after a crash between link and metadata commit, only same inode.
            if not target.is_symlink() and os.path.samestat(part.stat(),target.stat()): pass
            else: raise HTTPException(409,"Release already exists")
        data["state"]="published"
        save(meta,data)
        part.unlink(missing_ok=True)
        audit(user,"publish",key,data["name"])
        return info(data,part)|details

@router.delete("/{key}")
def discard(key:str,request:Request):
    user=auth(request,True)
    with lock():
        data,meta,part=read(key,user)
        if data["state"]=="published": raise HTTPException(409,"Published releases cannot be deleted here")
        part.unlink(missing_ok=True)
        meta.unlink()
        audit(user,"discard",key,data["name"])
        return {"discarded":True}
