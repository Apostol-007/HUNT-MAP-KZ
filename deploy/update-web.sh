#!/usr/bin/env bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
conf=/etc/nginx/sites-available/qaztrail
test -f "$conf"
test -f /opt/qaz-trail/app/server/app.py
test -f /etc/letsencrypt/live/qaztrail.kz/fullchain.pem
nginx -t
apt-get install -y --no-install-recommends apache2-utils
backup=$(mktemp -d /root/qaz-web-backup.XXXXXX)
cp -a "$conf" "$backup/nginx"
cp -a /opt/qaz-trail/app/server "$backup/server"
cp -a /var/www/qaztrail "$backup/site"
if [[ -d /var/www/qaztrail-admin ]]; then cp -a /var/www/qaztrail-admin "$backup/admin"; fi
install -d -m 0755 /var/www/qaztrail/vendor /var/www/qaztrail-admin
if [[ ! -s /etc/nginx/qaztrail-admin.htpasswd ]]; then
    htpasswd -cB /etc/nginx/qaztrail-admin.htpasswd admin || { echo "Password creation failed"; exit 1; }
    chown root:www-data /etc/nginx/qaztrail-admin.htpasswd
    chmod 640 /etc/nginx/qaztrail-admin.htpasswd
fi
# Vendor pinned Leaflet locally; no browser CDN dependency.
for f in leaflet.js leaflet.css; do
  curl -fsSL --retry 3 "https://unpkg.com/leaflet@1.9.4/dist/$f" -o "$backup/$f"
done
install -d /var/www/qaztrail/vendor/images
for f in marker-icon.png marker-icon-2x.png marker-shadow.png; do
  curl -fsSL --retry 3 "https://unpkg.com/leaflet@1.9.4/dist/images/$f" -o "$backup/$f"
  install -m 644 "$backup/$f" /var/www/qaztrail/vendor/images/
done
install -m 644 "$backup"/leaflet.{js,css} /var/www/qaztrail/vendor/
for f in maplibre-gl.js maplibre-gl.css; do
 curl -fsSL --retry 3 "https://unpkg.com/maplibre-gl@4.7.1/dist/$f" -o "$backup/$f"
 install -m 644 "$backup/$f" /var/www/qaztrail/vendor/
done
install -m 644 "$src"/web/site/* /var/www/qaztrail/
install -m 644 "$src"/web/admin/* /var/www/qaztrail-admin/
install -m 644 "$src/web/site/style.css" /var/www/qaztrail-admin/
echo '.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px}.cards article{margin:0}' >> /var/www/qaztrail-admin/style.css
install -m 644 "$src/server/app.py" "$src/server/web_map.py" "$src/server/admin_ops.py" "$src/server/admin_uploads.py" /opt/qaz-trail/app/server/
# Separate TLS vhosts using existing certificate; preserve original config as backup.
install -m 644 "$src/deploy/qaztrail-web.nginx" "$conf"
if ! nginx -t; then cp -a "$backup/nginx" "$conf"; cp -a "$backup/server/." /opt/qaz-trail/app/server/; exit 1; fi
systemctl restart qaz-trail
if ! curl -fsS --retry 8 --retry-connrefused --retry-delay 1 http://127.0.0.1:18765/health; then
  cp -a "$backup/nginx" "$conf"
  cp -a "$backup/server/." /opt/qaz-trail/app/server/
  systemctl restart qaz-trail
  exit 1
fi
systemctl reload nginx
echo "WEB READY; backup: $backup"
