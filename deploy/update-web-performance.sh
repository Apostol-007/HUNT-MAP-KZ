#!/bin/bash
# Idempotent: tile cache, compression and realistic limits for the public web map.
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
conf=/etc/nginx/sites-available/qaztrail
unit=/etc/systemd/system/qaz-trail.service
test -f "$conf"; test -f "$unit"; nginx -t
backup=$(mktemp -d /root/qaz-perf-backup.XXXXXX)
cp -a "$conf" "$backup/nginx"; cp -a "$unit" "$backup/unit"
rollback(){ trap - ERR; cp -a "$backup/nginx" "$conf"; cp -a "$backup/unit" "$unit"; systemctl daemon-reload; systemctl restart qaz-trail || true; nginx -t && systemctl reload nginx || true; echo "Rolled back: $backup" >&2; exit 1; }
trap rollback ERR
python3 - "$conf" "$unit" <<'PY'
import pathlib, re, sys
conf, unit = map(pathlib.Path, sys.argv[1:])
s = conf.read_text()
if "keys_zone=qazsat" not in s:
    anchor = "limit_req_zone $binary_remote_addr zone=qazsearch"
    if s.count(anchor) != 1: raise SystemExit("Unexpected nginx zones")
    s = s.replace(anchor, "proxy_cache_path /var/cache/nginx/qazsat levels=1:2 keys_zone=qazsat:4m max_size=1500m inactive=14d use_temp_path=off;\n" + anchor)
s = re.sub(r"(zone=qaztiles:2m rate=)\d+r/s", r"\g<1>60r/s", s)
# Dragging a route point recalculates it: six requests a minute were not enough.
s = s.replace("zone=qazroute:1m rate=6r/m", "zone=qazroute:1m rate=20r/m").replace("limit_req zone=qazroute burst=2 nodelay;", "limit_req zone=qazroute burst=6 nodelay; limit_req_status 429;")
old = re.compile(r"^ location /v1/web/satellite/ \{.*?\}$", re.M | re.S)
if len(old.findall(s)) != 1: raise SystemExit("Unexpected tile location")
s = old.sub(''' location /v1/web/satellite/ { access_log off; limit_req zone=qaztiles burst=200 nodelay; limit_req_status 429;
  proxy_cache qazsat; proxy_cache_lock on; proxy_cache_valid 200 1h; proxy_cache_valid 404 5m; proxy_cache_use_stale error timeout updating http_503;
  proxy_cache_background_update on; add_header X-Cache $upstream_cache_status always; proxy_pass http://127.0.0.1:18765; }''', s)
if "gzip_types application/javascript" not in s:
    anchor = " root /var/www/qaztrail;\n"
    if s.count(anchor) != 1: raise SystemExit("Unexpected web root")
    s = s.replace(anchor, anchor + " gzip on; gzip_vary on; gzip_proxied any; gzip_comp_level 5; gzip_min_length 1024;\n gzip_types application/javascript text/javascript text/css application/json application/geo+json application/manifest+json image/svg+xml;\n")
if "location ^~ /routing/" not in s:
    anchor = " location /v1/web/satellite/ {"
    if s.count(anchor) != 1: raise SystemExit("Unexpected tile location")
    # Offline road packs: served compressed (about five times smaller) and named as GeoJSON.
    s = s.replace(anchor, ' location ^~ /routing/ { types { application/geo+json geojson; application/json json; } add_header Cache-Control "public, max-age=3600" always; try_files $uri =404; }\n' + anchor)
conf.write_text(s)
u = unit.read_text()
u, n = re.subn(r"--limit-concurrency \d+", "--limit-concurrency 96", u)
if n != 1: raise SystemExit("Unexpected API unit")
unit.write_text(u)
PY
install -d -m 0700 -o www-data -g root /var/cache/nginx/qazsat
nginx -t
systemctl daemon-reload
systemctl restart qaz-trail
curl -fsS --retry 8 --retry-connrefused --retry-delay 1 http://127.0.0.1:18765/health
systemctl reload nginx
trap - ERR
echo; echo "PERFORMANCE READY; backup $backup"
