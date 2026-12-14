#!/bin/bash
# Pilot only: build first; no automatic removal of existing coverage.
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "$0")/.." && pwd)"
root=/srv/qaz-trail
exec 9>/run/lock/qaz-map-engine-4.lock
flock -n 9 || { echo "Map update already running" >&2; exit 1; }
for cmd in gdalwarp gdal_translate gdalbuildvrt gdaladdo curl node; do command -v "$cmd" >/dev/null; done
/usr/bin/python3 -c 'from osgeo import gdal; import numpy'
/opt/qaz-trail/venv/bin/python -c 'import PIL'
echo "Checking source availability and building pilot. Existing map is unchanged."
nice -n 10 /usr/bin/python3 "$src/tools/build_satellite_v2.py" --root "$root" "$@"
# --list does not publish or deploy.
for arg in "$@"; do [[ "$arg" != --list ]] || exit 0; done
test -s "$root/maps/satellite-v2/catalog.json"
test -s "$root/maps/satellite-v2/preview.png"
/usr/bin/python3 - "$root" <<'PY'
import hashlib,json,pathlib,sys,sqlite3
root=pathlib.Path(sys.argv[1])/"maps/satellite-v2"
m=json.loads((root/"catalog.json").read_text())
assert m["version"]==2 and m["file"]=="pilot.mbtiles"
p=root/m["file"]
with p.open("rb") as f: assert hashlib.file_digest(f,"sha256").hexdigest()==m["sha256"]
with sqlite3.connect(p.resolve().as_uri()+"?mode=ro",uri=True) as db:
    assert db.execute("PRAGMA quick_check").fetchone()==("ok",)
    assert db.execute("SELECT DISTINCT zoom_level FROM tiles ORDER BY zoom_level").fetchall()==[(i,) for i in range(8,14)]
print("PILOT VERIFIED; preview:",root/"preview.png")
PY
bash "$src/deploy/update-web-navigation.sh"
bash "$src/deploy/update-web-static.sh"
echo "Pilot installed. Legacy imagery retained outside pilot. Do not delete legacy packages until replacement coverage is verified."
