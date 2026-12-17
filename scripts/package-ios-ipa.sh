#!/bin/bash
set -euo pipefail
START=$(date +%s)
trap 'echo "Packaging: $(( $(date +%s) - START )) s" >> "$GITHUB_STEP_SUMMARY"' EXIT
PRODUCTS="${HUNT_BUILD_DIR:-$RUNNER_TEMP/HuntBuild}/Build/Products/Release-iphoneos"
APP="$PRODUCTS/HuntMapKZ.app"
test -d "$APP" || { echo "Expected .app not found: $APP"; exit 1; }
test -f "$APP/Info.plist" || { echo "Info.plist missing"; exit 1; }
EXECUTABLE=$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$APP/Info.plist")
test -f "$APP/$EXECUTABLE" || { echo "App executable missing"; exit 1; }
test -f "$APP/HuntGrounds153.geojson" || { echo "Embedded grounds missing"; exit 1; }
python3 scripts/verify_bundled_grounds.py "$APP/HuntGrounds153.geojson"
# Prevent a green IPA build when the library UI exists but PDF assets are missing.
for document in wildlife-protection.pdf rules-civil-service-weapons.pdf approval-voucher-form-rules.pdf approval-hunting-rules.pdf; do
  if [[ -z "$(find "$APP" -type f -name "$document" -print -quit)" ]]; then
    echo "Required legal-library PDF not embedded: $document"
    exit 1
  fi
done
python3 - "$APP/Info.plist" <<'PY'
import plistlib, sys, pathlib, re
with open(sys.argv[1], "rb") as f:
    info = plistlib.load(f)
icons = info.get("CFBundleIcons", {})
assert not icons.get("CFBundleAlternateIcons"), "Unexpected alternate icons"
assert icons.get("CFBundlePrimaryIcon")
assert info.get("CFBundleDisplayName") == "QAZ TRAIL"
print("PASS: QAZ TRAIL, single primary icon")
PY
/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist"
OUT="${HUNT_OUTPUT_DIR:-$RUNNER_TEMP/unsigned-output}"
mkdir -p "$OUT"
rm -rf "$OUT/Payload"
rm -f "$OUT/HUNT_MAP_KZ_unsigned.ipa"
mkdir -p "$OUT/Payload"
ditto "$APP" "$OUT/Payload/HuntMapKZ.app"
(cd "$OUT" && /usr/bin/zip -1 -qry HUNT_MAP_KZ_unsigned.ipa Payload)
/usr/bin/unzip -t "$OUT/HUNT_MAP_KZ_unsigned.ipa" | tail -1

