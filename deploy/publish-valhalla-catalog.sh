#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
dir=/srv/qaz-trail/maps/valhalla
archive="$dir/valhalla_tiles.tar"
test -s "$archive"
hash=301a0d83cb6f1a461287bb54a1d285c31307f42dbe8c76ad337e6d70fc8ae737
printf '%s  %s\n' "$hash" "$archive" | sha256sum -c -
python3 - "$dir" "$hash" <<'PY'
import json, os, pathlib, sys, tempfile
d=pathlib.Path(sys.argv[1])
p=d/"valhalla_tiles.tar"
catalog={"schema":"hunt-valhalla-v1","file":{"url":"https://maps.qaztrail.kz/valhalla/valhalla_tiles.tar","bytes":p.stat().st_size,"sha256":sys.argv[2]}}
with tempfile.NamedTemporaryFile(mode="w",dir=d,delete=False) as f:
    json.dump(catalog,f,indent=2)
    f.flush()
    os.fsync(f.fileno())
    name=f.name
os.chmod(name,0o644)
os.replace(name,d/"catalog.json")
PY
curl -fsS https://maps.qaztrail.kz/valhalla/catalog.json
echo
