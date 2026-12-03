#!/usr/bin/env python3
"""Build offline Kazakhstan address/place/POI database from a local OSM PBF.
Data © OpenStreetMap contributors, ODbL-1.0. No external requests in builder.
Way positions are representative points, not surveyed entrances.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
import sqlite3
from pathlib import Path

SCHEMA = """
CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL);
INSERT INTO metadata VALUES('schema_version','1'),('source','OpenStreetMap'),('license','ODbL-1.0');
CREATE TABLE addresses(id INTEGER PRIMARY KEY,name TEXT NOT NULL,address TEXT NOT NULL,
 house TEXT NOT NULL,lat REAL NOT NULL,lon REAL NOT NULL,kind TEXT NOT NULL);
CREATE VIRTUAL TABLE address_fts USING fts5(name,address,house,content='addresses',content_rowid='id',tokenize='unicode61');
CREATE VIRTUAL TABLE address_rtree USING rtree(id,min_lat,max_lat,min_lon,max_lon);
CREATE INDEX address_house ON addresses(house);
"""
def house(value):
    return value.lower().translate(str.maketrans("абвс","abvc")).replace(" ","")

def record(tags,lat,lon):
    if not (math.isfinite(lat) and math.isfinite(lon) and 40<=lat<=56 and 46<=lon<=88):
        return None
    street=tags.get("addr:street") or tags.get("addr:place") or ""
    number=tags.get("addr:housenumber") or ""
    city=tags.get("addr:city") or tags.get("addr:town") or tags.get("addr:village") or ""
    name=tags.get("name") or tags.get("name:ru") or tags.get("name:kk") or ""
    if street and number:
        title,kind=f"{street}, {number}","house"
    elif name and tags.get("place"):
        title,kind=name,"place"
    elif name and tags.get("highway"):
        title,kind=name,"street"
    elif name and any(tags.get(k) for k in ("amenity","shop","tourism","leisure","natural","historic")):
        title,kind=name,"poi"
    else:
        return None
    address=", ".join(dict.fromkeys(filter(None,(city,title,name,tags.get("name:ru"),tags.get("name:kk")))))
    return title,address,house(number) if kind=="house" else "",lat,lon,kind

def build(source,output):
    import osmium
    output=Path(output)
    temp=output.with_suffix(output.suffix+".tmp")
    temp.unlink(missing_ok=True)
    db=sqlite3.connect(temp)
    try:
        db.executescript(SCHEMA)
        batch=[]
        def flush():
            db.executemany("INSERT INTO addresses(name,address,house,lat,lon,kind) VALUES(?,?,?,?,?,?)",batch)
            batch.clear()
        class Handler(osmium.SimpleHandler):
            def add(self,tags,lat,lon):
                item=record(tags,lat,lon)
                if item:
                    batch.append(item)
                    if len(batch)>=5000: flush()
            def node(self,n):
                if n.location.valid(): self.add(n.tags,n.location.lat,n.location.lon)
            def way(self,w):
                if not (w.tags.get("addr:housenumber") or w.tags.get("name")): return
                pts=[(n.location.lat,n.location.lon) for n in w.nodes if n.location.valid()]
                if pts: self.add(w.tags,sum(p[0] for p in pts)/len(pts),sum(p[1] for p in pts)/len(pts))
        Handler().apply_file(str(source),locations=True,idx="flex_mem")
        flush()
        count=db.execute("SELECT count(*) FROM addresses").fetchone()[0]
        if not count: raise RuntimeError("No searchable records in source")
        db.execute("INSERT INTO address_fts(address_fts) VALUES('rebuild')")
        db.execute("INSERT INTO address_rtree SELECT id,lat,lat,lon,lon FROM addresses")
        db.execute("INSERT INTO address_fts(address_fts) VALUES('optimize')")
        counts=dict(db.execute("SELECT kind,count(*) FROM addresses GROUP BY kind"))
        db.commit()
        if db.execute("PRAGMA quick_check").fetchone()[0]!="ok": raise RuntimeError("SQLite integrity failure")
    except BaseException:
        db.close()
        temp.unlink(missing_ok=True)
        raise
    else:
        db.close()
        temp.replace(output)
        return count,counts

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbf",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    if args.output.name!="kazakhstan_addresses.sqlite": parser.error("Use kazakhstan_addresses.sqlite")
    args.output.parent.mkdir(parents=True,exist_ok=True)
    count,counts=build(args.pbf,args.output)
    with args.output.open("rb") as f: digest=hashlib.file_digest(f,"sha256").hexdigest()
    catalog={"schema_version":1,"country":"KZ","created_at":datetime.now(timezone.utc).isoformat(),
      "source":"https://download.geofabrik.de/asia/kazakhstan-latest.osm.pbf","license":"ODbL-1.0",
      "attribution":"OpenStreetMap contributors","file":args.output.name,"size_bytes":args.output.stat().st_size,
      "sha256":digest,"counts":counts,"records":count}
    temp=args.output.with_name("catalog.json.tmp")
    temp.write_text(json.dumps(catalog,ensure_ascii=False,indent=2),encoding="utf-8")
    temp.replace(args.output.with_name("catalog.json"))
    print(f"Exported {count:,} records")
if __name__=="__main__": main()
