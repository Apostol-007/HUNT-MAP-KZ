#!/usr/bin/env bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]] || { echo 'Run as root'; exit 1; }
src="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test -f "$src/server/app.py"
test -f "$src/server/requirements.txt"
if systemctl is-active --quiet qaz-trail.service; then
  echo 'Already running; use a reviewed upgrade procedure'; exit 1
fi
if ss -H -ltn 'sport = :18765' | grep -q .; then
  echo 'Port 18765 in use; no changes made'; exit 1
fi
for path in /opt/qaz-trail /etc/systemd/system/qaz-trail.service; do
  if [[ -e "$path" ]]; then echo "Existing $path; refusing overwrite"; exit 1; fi
done
apt-get update
apt-get install -y --no-install-recommends python3-venv curl ca-certificates
getent passwd qaztrail >/dev/null || useradd --system --user-group --home-dir /nonexistent --shell /usr/sbin/nologin qaztrail
install -d -m 0755 /opt/qaz-trail/app/server /srv/qaz-trail
install -d -m 0755 /srv/qaz-trail/{packs,wildlife_packs,boundaries,maps,staging,releases}
install -m 0644 "$src"/server/*.py /opt/qaz-trail/app/server/
install -m 0644 "$src/server/requirements.txt" /opt/qaz-trail/app/server/
python3 -m venv /opt/qaz-trail/venv
/opt/qaz-trail/venv/bin/pip install --no-cache-dir -r /opt/qaz-trail/app/server/requirements.txt
install -m 0644 "$src/deploy/qaz-trail.service" /etc/systemd/system/qaz-trail.service
systemctl daemon-reload
systemctl start qaz-trail.service
if ! curl --fail --silent --show-error --retry 10 --retry-connrefused --retry-delay 1 http://127.0.0.1:18765/health; then
  systemctl stop qaz-trail.service
  echo 'Health check failed; inspect journalctl -u qaz-trail.service'; exit 1
fi
systemctl enable qaz-trail.service
echo
echo 'Local API installed. Existing firewall, web server and WARDEN untouched.'
