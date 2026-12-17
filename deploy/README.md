# QAZ TRAIL Cloud Server / Ubuntu 24.04

Separate read-only API and static package storage. No changes to WARDEN, SSH, firewall, swap or existing web listeners. One Uvicorn worker bound to loopback port 18765, memory cap 450 MiB. Installer is deliberately first-install only and refuses existing installation paths or port conflicts.

From a trusted checked-out repository revision, run as root:

    bash deploy/install.sh
    systemctl status qaz-trail --no-pager
    curl -fsS http://127.0.0.1:18765/health

If installation fails, inspect journalctl -u qaz-trail --no-pager; no automatic deletion of existing directories.

Before exposing publicly: inspect ss -tulpn and existing nginx configuration; set DNS A record to cloud IP; review example server block, obtain TLS, redirect HTTP to HTTPS. Do not open backend port. Static files under /srv/qaz-trail/maps are public, never store personal data there. Upload licensed files and matching catalogs using staging on the same filesystem and atomic rename. Existing iOS host remains unchanged. No automatic cloud migration or weather upstream access.

Disable API: systemctl disable --now qaz-trail.service. Data remains intact.

Pending: signed catalog publication, authenticated admin UI, deployment CI, iOS endpoint switch after real HTTPS validation.
