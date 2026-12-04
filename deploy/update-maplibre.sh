#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "$0")/.." && pwd)"
dest=/var/www/qaztrail
test -d "$dest"
nginx -t
backup=$(mktemp -d /root/qaz-web3-backup.XXXXXX)
cp -a "$dest" "$backup/site"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for f in maplibre-gl.js maplibre-gl.css; do
 curl -fsSL --retry 3 "https://unpkg.com/maplibre-gl@4.7.1/dist/$f" -o "$tmp/$f"
 test -s "$tmp/$f"
done
install -d -m 0755 "$dest/vendor"
install -m 0644 "$tmp"/maplibre-gl.* "$dest/vendor/"
install -m 0644 "$src"/web/site/* "$dest/"
install -m 0644 "$src/iOS/HuntMap/HuntGrounds153.geojson" "$dest/grounds-bundled.geojson"
echo "WEB 4.1 READY; static files only; backup $backup/site"
