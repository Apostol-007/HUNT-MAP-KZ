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
install -m 0644 "$src/tools/build_satellite.py" /opt/qaz-trail/build_satellite.py
install -o root -g root -m 0755 "$src/deploy/qaz-satellite-control" /usr/local/sbin/qaz-satellite-control
install -m 0644 "$src/deploy/qaz-satellite-builder.service" /etc/systemd/system/qaz-satellite-builder.service
install -m 0644 "$src/deploy/admin_broker.py" /opt/qaz-trail/admin_broker.py
install -m 0644 "$src/deploy/qaz-admin-control.socket" "$src/deploy/qaz-admin-control.service" /etc/systemd/system/
# Existing API sandbox remains unchanged; local broker authenticates peer UID.
install -m 0644 "$src/server/admin_ops.py" "$src/server/app.py" /opt/qaz-trail/app/server/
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
