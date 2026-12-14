#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
conf=/etc/nginx/sites-available/qaztrail
test -s /etc/nginx/qaztrail-admin.htpasswd
test -f "$conf"
test -f /opt/qaz-trail/app/server/app.py
nginx -t
# Refuse to grant privilege if service user is different.
[[ "$(systemctl show qaz-trail -p User --value)" == qaztrail ]]
backup=$(mktemp -d /root/qaz-admin-backup.XXXXXX)
cp -a "$conf" "$backup/nginx"
cp -a /opt/qaz-trail/app/server "$backup/server"
cp -a /var/www/qaztrail-admin "$backup/admin"
systemctl stop qaz-satellite-worker.service
install -m 0644 "$src/tools/build_satellite.py" "$src/tools/build_satellite_v2.py" "$src/tools/migrate_satellite_v2.py" /opt/qaz-trail/
install -o root -g root -m 0644 "$src/deploy/run_satellite_plan.py" /opt/qaz-trail/run_satellite_plan.py
install -d -m 0755 /var/www/qaztrail-admin/vendor
for f in leaflet.js leaflet.css; do
 if [[ -s /var/www/qaztrail/vendor/$f ]]; then install -m 0644 /var/www/qaztrail/vendor/$f /var/www/qaztrail-admin/vendor/$f; else curl -fsSL --retry 3 "https://unpkg.com/leaflet@1.9.4/dist/$f" -o /var/www/qaztrail-admin/vendor/$f; fi
done
install -o root -g root -m 0755 "$src/deploy/qaz-satellite-control" /usr/local/sbin/qaz-satellite-control
install -m 0644 "$src/deploy/qaz-satellite-worker.service" /etc/systemd/system/qaz-satellite-worker.service
# Remove only our obsolete persistent unit; never touch /run/systemd/transient.
legacy=/etc/systemd/system/qaz-satellite-builder.service
if [[ -f "$legacy" && ! -L "$legacy" ]] && grep -qx "Description=QAZ TRAIL ESA satellite builder" "$legacy"; then
 cp -a "$legacy" "$backup/legacy-builder.service"
 rm -f "$legacy"
fi
install -m 0644 "$src/deploy/admin_broker.py" /opt/qaz-trail/admin_broker.py
install -m 0644 "$src/deploy/qaz-admin-control.socket" "$src/deploy/qaz-admin-control.service" /etc/systemd/system/
# Existing API sandbox remains unchanged; local broker authenticates peer UID.
install -d -o qaztrail -g qaztrail -m 0700 /srv/qaz-trail/staging/admin-uploads
# Give the API write access only to the IPA staging and release directories.
chown root:qaztrail /srv/qaz-trail/releases
chmod 2775 /srv/qaz-trail/releases
install -d -m 0755 /etc/systemd/system/qaz-trail.service.d
printf "[Service]\nReadWritePaths=/srv/qaz-trail/staging/admin-uploads /srv/qaz-trail/releases\n" > /etc/systemd/system/qaz-trail.service.d/admin-uploads.conf
install -m 0644 "$src/server/monitoring.py" "$src/server/admin_uploads.py" "$src/server/admin_ops.py" "$src/server/app.py" /opt/qaz-trail/app/server/
install -m 0644 "$src"/web/admin/* /var/www/qaztrail-admin/
python3 - "$conf" <<'PY'
import pathlib,sys
p=pathlib.Path(sys.argv[1])
s=p.read_text()
needle=' location = /ops/status { proxy_pass http://127.0.0.1:18765; add_header Cache-Control "no-store" always; }'
block=''' location ^~ /ops/v2/ {
    proxy_set_header X-Qaz-Admin 1;
    proxy_set_header X-Qaz-User $remote_user;
    proxy_pass http://127.0.0.1:18765;
    proxy_read_timeout 30s;
    add_header Cache-Control "no-store" always;
 }'''
if block not in s:
    if needle not in s: raise SystemExit("Admin vhost differs; no nginx change")
    s=s.replace(needle,needle+"\n"+block,1)
    p.write_text(s)
upload = " location ^~ /ops/v2/uploads {\n    proxy_set_header X-Qaz-Admin 1;\n    proxy_set_header X-Qaz-User $remote_user;\n    client_max_body_size 4m;\n    proxy_read_timeout 180s;\n    proxy_pass http://127.0.0.1:18765;\n    add_header Cache-Control \"no-store\" always;\n }"
if upload not in s:
    s=s.replace(" location ^~ /ops/v2/ {",upload+"\n location ^~ /ops/v2/ {",1)
    p.write_text(s)
# Expose only device enrollment, position and consent endpoints on API vhost.
import re
pattern=r"(server_name\s+api\.qaztrail\.kz\s*;)"
route="""
 location = /v1/monitoring/devices { client_max_body_size 4k; proxy_set_header X-Real-IP $remote_addr; proxy_pass http://127.0.0.1:18765; }
 location = /v1/monitoring/position { client_max_body_size 4k; proxy_pass http://127.0.0.1:18765; }
 location = /v1/monitoring/consent { client_max_body_size 4k; proxy_pass http://127.0.0.1:18765; }
"""
s=s.replace("location = /v1/monitoring/devices { client_max_body_size 4k; proxy_pass", "location = /v1/monitoring/devices { client_max_body_size 4k; proxy_set_header X-Real-IP $remote_addr; proxy_pass")
p.write_text(s)
if "location = /v1/monitoring/devices" not in s:
    s,n=re.subn(pattern,lambda m:m.group(0)+route,s)
    if n!=1: raise SystemExit("API vhost differs; inspect configuration")
    p.write_text(s)
PY
if ! nginx -t; then cp -a "$backup/nginx" "$conf"; exit 1; fi
systemctl daemon-reload
systemctl enable --now qaz-admin-control.socket
systemctl restart qaz-trail
if ! curl -fsS --retry 8 --retry-connrefused --retry-delay 1 http://127.0.0.1:18765/health; then
 cp -a "$backup/nginx" "$conf"
 cp -a "$backup/server/." /opt/qaz-trail/app/server/
 cp -a "$backup/admin/." /var/www/qaztrail-admin/
 systemctl restart qaz-trail
 exit 1
fi
systemctl reload nginx
echo "ADMIN READY; backup $backup"
