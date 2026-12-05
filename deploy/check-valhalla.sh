#!/bin/bash
set -Eeuo pipefail
payload='{"locations":[{"lat":43.2383,"lon":76.9456},{"lat":43.2565,"lon":76.9285}],"costing":"auto","units":"kilometers"}'
for i in $(seq 1 20); do
 if response=$(curl -fsS --max-time 15 -H 'Content-Type: application/json' -d "$payload" http://127.0.0.1:8002/route) && printf '%s' "$response" | python3 -c 'import json,sys; t=json.load(sys.stdin)["trip"]; assert t["summary"]["length"]>0 and t["legs"]; print(t["summary"])'; then
  curl -fsS --max-time 20 --get --data-urlencode 'points=43.2383,76.9456;43.2565,76.9285' --data-urlencode 'mode=auto' http://127.0.0.1:18765/v1/web/route | python3 -c 'import json,sys; t=json.load(sys.stdin)["trip"]; assert t["summary"]["length"]>0 and t["legs"]; print("API OK:",t["summary"])'
  exit 0
 fi
 sleep 2
done
exit 1
