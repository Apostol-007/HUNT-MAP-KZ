#!/usr/bin/env python3
"""Combine existing regional OSM GeoJSON and licensed address JSON; no invented data."""
import argparse, json, hashlib, pathlib
p=argparse.ArgumentParser(description=__doc__)
for k in ("id","name","map","roads","addresses","output","source","license"): p.add_argument("--"+k,required=True)
a=p.parse_args()
def load(path): return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
addresses=load(a.addresses)
if isinstance(addresses,dict):
    if addresses.get("truncated"): raise SystemExit("Address source truncated")
    addresses=addresses["items"]
doc={"schema":"qaz-region-v1","id":a.id,"name":a.name,"source":a.source,"license":a.license,"map":load(a.map),"roads":load(a.roads),"addresses":addresses}
raw=json.dumps(doc,ensure_ascii=False,separators=(",",":"),allow_nan=False).encode()
if len(raw)>40000000: raise SystemExit("Package exceeds 40 MB")
out=pathlib.Path(a.output)
out.write_bytes(raw)
print("SHA-256:",hashlib.sha256(raw).hexdigest())
