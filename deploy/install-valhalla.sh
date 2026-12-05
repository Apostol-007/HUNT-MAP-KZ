#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]] || { echo "Run as root"; exit 1; }
src="$(cd "$(dirname "$0")/.." && pwd)"
archive=/srv/qaz-trail/maps/valhalla/valhalla_tiles.tar
test -s "$archive"
echo '301a0d83cb6f1a461287bb54a1d285c31307f42dbe8c76ad337e6d70fc8ae737  '"$archive" | sha256sum -c -
if systemctl is-active --quiet qaz-valhalla; then echo "Already running; refusing replacement"; exit 1; fi
if ss -H -ltn 'sport = :8002' | grep -q .; then echo "Port 8002 in use"; exit 1; fi
install -o root -g root -m 0755 "$src/deploy/qaz-routing-guard" /usr/local/sbin/qaz-routing-guard
/usr/local/sbin/qaz-routing-guard
avail=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
(( avail >= 900000 )) || { echo "Insufficient available RAM"; exit 1; }
command -v docker >/dev/null || { echo "Docker required. Install docker.io explicitly (review host firewall/network changes first)."; exit 1; }
docker info >/dev/null
image=ghcr.io/gis-ops/docker-valhalla/valhalla:3.5.1
docker pull "$image"
imageid=$(docker image inspect --format '{{.Id}}' "$image")
install -d -o root -g root -m 0755 /etc/qaz-valhalla
tmp=$(mktemp /etc/qaz-valhalla/config.XXXXXX)
trap 'rm -f "$tmp"' EXIT
docker run --rm --network none --memory 256m --entrypoint valhalla_build_config "$imageid" > "$tmp"
python3 - "$tmp" <<'PY'
import json,sys
p=sys.argv[1]
with open(p) as f: c=json.load(f)
m=c["mjolnir"]
m.update(tile_extract="/data/valhalla_tiles.tar",tile_dir="/nonexistent",max_cache_size=67108864,use_lru_mem_cache=True,lru_mem_cache_hard_control=True,global_synchronized_cache=True)
for k in ("tile_url","traffic_extract","admin","timezone","landmarks","incident_dir","incident_log"):
    m.pop(k,None)
c["httpd"]["service"]["listen"]="tcp://0.0.0.0:8002"
# Avoid filesystem log paths and use stdout inside the container.
for name in ("httpd","loki","thor","odin","skadi","meili"):
    if isinstance(c.get(name),dict):
        c[name].pop("logging",None)
with open(p,"w") as f: json.dump(c,f,indent=2)
PY
install -m 0644 "$tmp" /etc/qaz-valhalla/valhalla.json
printf 'QAZ_VALHALLA_IMAGE=%s\n' "$imageid" > /etc/qaz-valhalla/image.env
install -m 0644 "$src/deploy/qaz-valhalla.service" /etc/systemd/system/qaz-valhalla.service
systemctl daemon-reload
systemctl start qaz-valhalla
if ! "$src/deploy/check-valhalla.sh"; then
 journalctl -u qaz-valhalla -n 40 --no-pager
 systemctl stop qaz-valhalla
 echo "Routing smoke test failed; check graph format/version and memory. Existing data unchanged."
 exit 1
fi
systemctl enable qaz-valhalla
bash "$src/deploy/publish-valhalla-catalog.sh"
echo "VALHALLA READY: verified local and API routes"
