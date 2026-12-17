#!/bin/bash
set -Eeuo pipefail
src="$(cd "$(dirname "$0")/.." && pwd)"
cd "$src"
bash deploy/update-admin.sh
bash deploy/update-web-navigation.sh
python3 - "$(git rev-parse HEAD)" <<'PY'
import json,sys,pathlib
from datetime import datetime,timezone
for root,component in [("/var/www/qaztrail","WEB"),("/var/www/qaztrail-admin","ADMIN")]:
    p=pathlib.Path(root)/"release.json"
    p.write_text(json.dumps({"version":"7.0.0","component":component,"commit":sys.argv[1],"deployed_at":datetime.now(timezone.utc).isoformat()}))
PY
echo "WEB + ADMIN release 7.0 deployed; IPA requires separate installation"
