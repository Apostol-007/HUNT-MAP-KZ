#!/bin/bash
set -Eeuo pipefail
[[ $(id -u) == 0 ]]
src="$(cd "$(dirname "$0")/.." && pwd)"
systemctl is-active --quiet qaz-valhalla.service
test -f /etc/qaz-valhalla/image.env
if systemctl is-active --quiet qaz-satellite-worker.service; then echo "Stop worker before upgrading"; exit 1; fi
if [[ -e /run/systemd/transient/qaz-satellite-builder.service ]] && systemctl is-active --quiet qaz-satellite-builder.service; then echo "Stop legacy builder first"; exit 1; fi
backup=$(mktemp -d /root/qaz-shared-backup.XXXXXX)
for f in qaz-valhalla.service qaz-satellite-worker.service; do cp -a "/etc/systemd/system/$f" "$backup/$f"; done
for f in qaz-routing-guard qaz-satellite-control; do cp -a "/usr/local/sbin/$f" "$backup/$f"; done
rollback(){
 trap - ERR
 systemctl stop qaz-satellite-worker.service qaz-memory-watch.timer qaz-memory-watch.service || true
 for f in qaz-valhalla.service qaz-satellite-worker.service; do cp -a "$backup/$f" "/etc/systemd/system/$f"; done
 for f in qaz-routing-guard qaz-satellite-control; do cp -a "$backup/$f" "/usr/local/sbin/$f"; done
 systemctl daemon-reload
 systemctl restart qaz-valhalla.service
 echo "Rolled back; backup $backup" >&2
}
trap 'rollback; exit 1' ERR
install -m 0755 "$src/deploy/qaz-routing-guard" "$src/deploy/qaz-satellite-control" /usr/local/sbin/
install -m 0644 "$src/deploy/qaz-valhalla.service" "$src/deploy/qaz-satellite-worker.service" "$src/deploy/qaz-memory-watch.service" "$src/deploy/qaz-memory-watch.timer" /etc/systemd/system/
install -o root -g root -m 0644 "$src/deploy/qaz-memory-watch.py" /opt/qaz-trail/
systemctl daemon-reload
# Update the running container without restarting it; systemd persists limits on next start.
docker update --memory 450m --memory-swap 600m --cpus 0.50 --cpu-shares 1024 qaz-valhalla
bash "$src/deploy/check-valhalla.sh"
systemctl enable --now qaz-memory-watch.timer
echo "SHARED PROFILE READY; builder remains stopped until explicitly started; backup $backup"
