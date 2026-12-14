#!/bin/bash
# Run once over an existing trusted SSH connection. Never store passwords in git.
set -Eeuo pipefail
[[ $(id -u) == 0 && -t 0 ]]
src="$(cd "$(dirname "$0")/.." && pwd)"
conf=/etc/nginx/sites-available/qaztrail
test -f "$conf"
test -s /etc/nginx/qaztrail-admin.htpasswd
nginx -t
apt-get install -y ttyd openssh-client sudo apache2-utils
# ttyd --help can exit nonzero; capture first, then inspect without pipefail.
help=$(/usr/bin/ttyd --help 2>&1 || true)
if ! grep -q -- '--writable' <<< "$help"; then
    echo "Cannot determine ttyd writable option"; printf '%s\n' "$help"; exit 1
fi
# Ubuntu packages may start their own ttyd service on the default port.
# Stop only the packaged service, never kill an unknown listener.
if systemctl cat ttyd.service >/dev/null 2>&1; then
    systemctl disable --now ttyd.service
fi
if ss -H -ltn 'sport = :7681' | grep -q . && ! systemctl is-active --quiet qaz-terminal.service; then
    echo "Port 7681 still occupied; inspect ss -ltnp 'sport = :7681'"; exit 1
fi
getent passwd qaz-terminal >/dev/null || useradd --system --user-group --home-dir /var/lib/qaz-terminal --shell /usr/sbin/nologin qaz-terminal
install -d -o qaz-terminal -g qaz-terminal -m 0700 /var/lib/qaz-terminal
# Restrict the operator on the ordinary SSH daemon, before creating its password.
install -d -m 0755 /etc/ssh/sshd_config.d /etc/qaz-terminal
deny=/etc/ssh/sshd_config.d/00-qaz-terminal-deny.conf
if [[ -e "$deny" ]] && ! grep -qx 'DenyUsers qazoperator' "$deny"; then
    echo "Unexpected existing SSH configuration: $deny"; exit 1
fi
printf '%s\n' 'DenyUsers qazoperator' > "$deny"
# Capture sshd output before matching: grep -q can close a pipe early
# and pipefail can turn an otherwise successful verification into failure.
if ! /usr/sbin/sshd -t || ! effective=$(/usr/sbin/sshd -T -C user=qazoperator,host=localhost,addr=127.0.0.1 2>&1); then
    printf '%s\n' "${effective:-sshd configuration test failed}" >&2
    rm -f "$deny"
    exit 1
fi
if ! awk '$1=="denyusers" {for(i=2;i<=NF;i++) if($i=="qazoperator") found=1} END {exit !found}' <<< "$effective"; then
    printf '%s\n' "Cannot verify operator restriction. Effective DenyUsers:" >&2
    awk '$1=="denyusers"' <<< "$effective" >&2
    rm -f "$deny"
    exit 1
fi
echo "Ordinary SSH: qazoperator explicitly denied"
if systemctl is-active --quiet ssh.service; then
    systemctl reload ssh.service
else
    systemctl is-active --quiet ssh.socket || { echo "Ordinary SSH service/socket not active"; exit 1; }
fi
if ! id qazoperator >/dev/null 2>&1; then
    useradd -m -s /bin/bash qazoperator
fi
usermod -aG sudo qazoperator
echo "Set a strong, unique Linux password for qazoperator:"
passwd qazoperator
test -s /etc/ssh/ssh_host_ed25519_key
cat > /etc/qaz-terminal/sshd_config <<'EOF'
Port 7682
ListenAddress 127.0.0.1
HostKey /etc/ssh/ssh_host_ed25519_key
PidFile /run/qaz-terminal-sshd.pid
AllowUsers qazoperator
PermitRootLogin no
PasswordAuthentication yes
KbdInteractiveAuthentication no
PubkeyAuthentication no
PermitEmptyPasswords no
UsePAM yes
DisableForwarding yes
PermitTTY yes
MaxAuthTries 3
MaxSessions 2
LoginGraceTime 45
EOF
/usr/sbin/sshd -t -f /etc/qaz-terminal/sshd_config
{ printf '[127.0.0.1]:7682 '; cat /etc/ssh/ssh_host_ed25519_key.pub; } > /etc/qaz-terminal/known_hosts
chmod 0644 /etc/qaz-terminal/known_hosts
echo "Set a separate HTTPS terminal password (username: operator):"
if [[ -f /etc/nginx/qaztrail-terminal.htpasswd ]]; then
    htpasswd -B /etc/nginx/qaztrail-terminal.htpasswd operator
else
    htpasswd -Bc /etc/nginx/qaztrail-terminal.htpasswd operator
fi
chown root:www-data /etc/nginx/qaztrail-terminal.htpasswd
chmod 0640 /etc/nginx/qaztrail-terminal.htpasswd
install -m 0644 "$src/deploy/qaz-terminal.service" "$src/deploy/qaz-terminal-sshd.service" /etc/systemd/system/
# Use the long option to avoid version-specific short flag differences.
sed -i 's/ -W / --writable /' /etc/systemd/system/qaz-terminal.service
systemctl daemon-reload
systemctl enable --now qaz-terminal-sshd.service
systemctl enable --now qaz-terminal.service
systemctl restart qaz-terminal.service
systemctl is-active --quiet qaz-terminal.service
curl -fsS --retry 5 --retry-connrefused http://127.0.0.1:7681/terminal/ >/dev/null
backup=$(mktemp /root/qaz-terminal-nginx.XXXXXX)
cp -a "$conf" "$backup"
python3 - "$conf" <<'PY'
import pathlib,sys
p=pathlib.Path(sys.argv[1]); s=p.read_text()
needle=" server_name admin.qaztrail.kz;"
block="""\n location = /terminal { return 302 /terminal/; }
 location ^~ /terminal/ {
    auth_basic "QAZ TRAIL SERVER TERMINAL";
    auth_basic_user_file /etc/nginx/qaztrail-terminal.htpasswd;
    proxy_pass http://127.0.0.1:7681;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Authorization "";
    proxy_read_timeout 300s;
    proxy_buffering off;
    add_header Cache-Control "no-store" always;
    add_header X-Frame-Options DENY always;
 }
"""
if s.count(needle)!=1: raise SystemExit("Unexpected admin vhost")
if "location ^~ /terminal/" not in s: p.write_text(s.replace(needle,needle+block,1))
PY
if ! nginx -t || ! systemctl reload nginx; then
    cp -a "$backup" "$conf"; nginx -t && systemctl reload nginx
    exit 1
fi
# Install only terminal navigation, not the admin API or satellite worker.
install -m 0644 "$src/web/admin/index.html" /var/www/qaztrail-admin/index.html
code=$(curl -sS --max-time 15 -o /dev/null -w '%{http_code}' https://admin.qaztrail.kz/terminal/)
[[ "$code" == 401 ]] || { echo "Expected authentication challenge, got $code"; cp -a "$backup" "$conf"; nginx -t && systemctl reload nginx; exit 1; }
echo "TERMINAL READY: https://admin.qaztrail.kz/terminal/ (HTTPS operator, then Linux qazoperator)"
