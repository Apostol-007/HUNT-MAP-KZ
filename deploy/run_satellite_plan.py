"""Validate unprivileged plan again before launching the fixed builder."""
import json
import os
from pathlib import Path
import math

path=Path("/srv/qaz-trail/staging/admin-uploads/satellite-plan.json")
args=["/usr/bin/python3","/opt/qaz-trail/build_satellite.py"]
if path.exists():
    if path.stat().st_size>4096: raise ValueError("Plan too large")
    d=json.loads(path.read_text())
    w,s,e,n=(float(d[k]) for k in ("west","south","east","north"))
    limit=d["limit"]
    if not all(math.isfinite(x) for x in (w,s,e,n)) or not (46<=w<e<=88 and 40<=s<n<=56):
        raise ValueError("Invalid plan extent")
    if type(limit) is not int or not 0<=limit<=672: raise ValueError("Invalid plan limit")
    args+=["--bbox",str(w),str(s),str(e),str(n),"--limit",str(limit)]
os.execv(args[0],args)
