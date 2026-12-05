#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "$0")/.." && pwd)"
dest=/var/www/qaztrail
test -d "$dest"
test -s "$dest/vendor/maplibre-gl.js"
test -s "$dest/vendor/maplibre-gl.css"
command -v pdftotext >/dev/null
for f in "$src"/web/site/*.js; do node --check "$f"; done
node --test "$src"/web/tests/*.test.cjs
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/legal"
cp "$src"/web/site/* "$stage/"
cp "$src"/iOS/HuntMap/LegalDocuments/*.pdf "$stage/legal/"
python3 "$src/tools/build_legal_index.py" "$src/iOS/HuntMap/LegalDocuments" "$stage/legal/index.json"
cp "$src/iOS/HuntMap/HuntGrounds153.geojson" "$stage/grounds-bundled.geojson"
python3 - "$stage" "$dest" <<'PY'
import json, pathlib, sys, re
s,d=map(pathlib.Path,sys.argv[1:])
assets=json.loads(re.search(r'const assets=(\[.*?\]);', (s/"sw.js").read_text()).group(1))
for url in assets:
    p=url.split("?")[0].lstrip("/") or "index.html"
    if not (s/p).is_file() and not (d/p).is_file():
        raise SystemExit("Missing required shell resource: "+p)
PY
backup=$(mktemp -d /root/qaz-web-static-backup.XXXXXX)
cp -a "$dest/." "$backup/"
echo "Backup: $backup"
install -d -m 0755 "$dest/legal"
# Publish resources before the HTML and service worker.
find "$stage" -maxdepth 1 -type f ! -name index.html ! -name sw.js -exec install -m 0644 -t "$dest" {} +
install -m 0644 "$stage"/legal/* "$dest/legal/"
install -m 0644 "$stage/index.html" "$dest/index.html"
install -m 0644 "$stage/sw.js" "$dest/sw.js"
install -d -m 0755 "$dest/regions"
if [[ ! -f "$dest/regions/catalog.json" ]]; then
    printf '%s\n' '{"schema":"qaz-region-catalog-v1","regions":[]}' > "$dest/regions/catalog.json"
fi
# Verify the public HTTPS origin, not merely files on disk.
for f in index.html sw.js recover.html point-menu.js workspace.css workspace.js marks-ui.js; do
    curl -fsS --max-time 20 -H 'Cache-Control: no-cache' "https://qaztrail.kz/$f?verify=$(date +%s)" -o "$stage/verify"
    cmp "$stage/$f" "$stage/verify" || { echo "PUBLIC FILE MISMATCH: $f; inspect nginx document root/CDN" >&2; exit 1; }
done
echo "WEB STATIC VERIFIED: $(git -C "$src" rev-parse --short HEAD)"
