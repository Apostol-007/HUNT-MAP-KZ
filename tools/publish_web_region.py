#!/usr/bin/env python3
"""Publish immutable QAZ region packages to the public static catalog."""
import argparse, hashlib, json, os, pathlib, re, tempfile, subprocess
def atomic(path,raw):
    fd,tmp=tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd,"wb") as f:
            f.write(raw); f.flush(); os.fsync(f.fileno())
        os.chmod(tmp,0o644)
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)
def publish(file,directory,version):
    if not re.fullmatch(r"[A-Za-z0-9_.-]{1,40}",version): raise ValueError("Invalid version")
    if file.stat().st_size>40000000: raise ValueError("Package too large")
    raw=file.read_bytes()
    root=pathlib.Path(__file__).resolve().parents[1]
    script='const fs=require("fs"),v=require("./web/site/vector-core.js"),r=require("./web/site/region-core.js"),g=require("./web/site/routing-worker.js");const p=r.validate(JSON.parse(fs.readFileSync(0,"utf8")),v.normalize);try{g.graph(p.roads,"auto")}catch{g.graph(p.roads,"pedestrian")}console.log(JSON.stringify({id:p.id,name:p.name,source:p.source,license:p.license,bounds:p.vector.bounds,addresses:p.addresses.length}))'
    meta=json.loads(subprocess.check_output(["node","-e",script],input=raw,cwd=root,timeout=60))
    digest=hashlib.sha256(raw).hexdigest()
    directory.mkdir(parents=True,exist_ok=True)
    name=meta["id"]+"-"+digest+".json"
    target=directory/name
    if target.exists():
        if hashlib.sha256(target.read_bytes()).hexdigest()!=digest: raise ValueError("Existing package corrupted")
    else: atomic(target,raw)
    index=directory/"catalog.json"
    catalog=json.loads(index.read_text()) if index.exists() else {"schema":"qaz-region-catalog-v1","regions":[]}
    if catalog.get("schema")!="qaz-region-catalog-v1": raise ValueError("Invalid catalog")
    record={**meta,"version":version,"file":name,"bytes":len(raw),"sha256":digest}
    rows=catalog["regions"]
    for old in rows:
        if old["id"]==meta["id"] and old["version"]==version and old!=record: raise ValueError("Version already published with different data")
    catalog["regions"]=[x for x in rows if x["id"]!=meta["id"] or x["version"]!=version]+[record]
    atomic(index,json.dumps(catalog,ensure_ascii=False,indent=2).encode())
    return record
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("file",type=pathlib.Path)
    p.add_argument("--version",required=True)
    p.add_argument("--directory",type=pathlib.Path,default=pathlib.Path("/var/www/qaztrail/regions"))
    a=p.parse_args()
    print(json.dumps(publish(a.file,a.directory,a.version),ensure_ascii=False))
