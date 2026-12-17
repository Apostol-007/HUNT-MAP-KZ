#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "$0")/.." && pwd)"
dest=/var/www/qaztrail
conf=/etc/nginx/sites-available/qaztrail
api=/opt/qaz-trail/app/server/web_map.py
test -s "$dest/vendor/maplibre-gl.js"
test -s "$dest/vendor/maplibre-gl.css"
test -f "$conf"
test -f "$api"
nginx -t
command -v node >/dev/null || { echo "Install Node.js >=18 first" >&2; exit 1; }
/opt/qaz-trail/venv/bin/python -c "import PIL" || { echo "Install Pillow in /opt/qaz-trail/venv first" >&2; exit 1; }
command -v pdftotext >/dev/null || { echo "Install poppler-utils first" >&2; exit 1; }
for f in "$src"/web/site/*.js; do node --check "$f"; done
node --test "$src"/web/tests/*.test.cjs
backup=$(mktemp -d /root/qaz-web-backup.XXXXXX)
cp -a "$dest" "$backup/site"
cp -a "$conf" "$backup/nginx"
cp -a "$api" "$backup/web_map.py"
rollback(){ trap - ERR; cp -a "$backup/site/." "$dest/"; cp -a "$backup/nginx" "$conf"; cp -a "$backup/web_map.py" "$api"; systemctl restart qaz-trail || true; nginx -t && systemctl reload nginx || true; echo "Rollback: $backup" >&2; exit 1; }
trap rollback ERR
python3 - "$conf" <<'PY'
import pathlib, sys
p=pathlib.Path(sys.argv[1])
s=p.read_text()
needle=" location = /v1/web/search {"
if "location ^~ /v1/wildlife/" not in s and "location /v1/wildlife/" not in s:
    if s.count(needle)!=1: raise SystemExit("Unexpected nginx configuration")
    s=s.replace(needle," location ^~ /v1/wildlife/ { limit_except GET { deny all; } proxy_pass http://127.0.0.1:18765; }\n"+needle,1)
    p.write_text(s)
if "location = /v1/web/address-region" not in s:
    if s.count(needle)!=1: raise SystemExit("Unexpected nginx configuration")
    s=s.replace(needle," location = /v1/web/address-region { access_log off; limit_req zone=qazroute burst=2 nodelay; proxy_read_timeout 20s; proxy_pass http://127.0.0.1:18765; }\n"+needle,1)
    p.write_text(s)
PY
nginx -t
install -m 0644 "$src/server/web_map.py" "$api"
systemctl restart qaz-trail
curl -fsS --retry 8 --retry-connrefused --retry-delay 1 http://127.0.0.1:18765/health
install -d -m 0755 "$dest/regions"
if [[ ! -f "$dest/regions/catalog.json" ]]; then
    printf '%s\n' '{"schema":"qaz-region-catalog-v1","regions":[]}' > "$dest/regions/catalog.json"
fi
install -d -m 0755 "$dest/legal"
install -m 0644 "$src"/iOS/HuntMap/LegalDocuments/*.pdf "$dest/legal/"
python3 "$src/tools/build_legal_index.py" "$src/iOS/HuntMap/LegalDocuments" "$dest/legal/index.json"
find "$src/web/site" -maxdepth 1 -type f -exec install -m 0644 -t "$dest" {} +
install -m 0644 "$src/iOS/HuntMap/HuntGrounds153.geojson" "$dest/grounds-bundled.geojson"
systemctl reload nginx
trap - ERR
echo "WEB READY; backup $backup"
