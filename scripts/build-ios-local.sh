#!/bin/bash
# Trusted local checkout only. No GitHub runner registration or remote job execution.
set -euo pipefail
umask 077
cd "$(dirname "${BASH_SOURCE[0]}")/.."
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo "Requires Apple Silicon macOS"; exit 1; }
MODE="${1:-fast}"
[[ "$MODE" == fast || "$MODE" == ipa ]] || { echo "Usage: bash scripts/build-ios-local.sh [fast|ipa]"; exit 2; }
command -v xcodegen >/dev/null || { echo "Install XcodeGen: brew install xcodegen"; exit 1; }
xcodebuild -version
ROOT="$HOME/Library/Caches/QAZTrail-iOS"
mkdir -p "$ROOT"
chmod 700 "$ROOT"
LOCK="$ROOT/.lock"
mkdir "$LOCK" 2>/dev/null || { echo "Another build is running (or stale lock: $LOCK)"; exit 1; }
trap 'rmdir "$LOCK"' EXIT
TOOLCHAIN="$( { xcodebuild -version; xcrun --sdk iphoneos --show-sdk-version; } | shasum -a 256 | cut -c1-16)"
WORKSPACE="$(pwd -P | shasum -a 256 | cut -c1-16)"
CACHE="$ROOT/$TOOLCHAIN/$WORKSPACE"
export HUNT_BUILD_DIR="$CACHE/$MODE/DerivedData"
PACKAGES="$CACHE/Packages"
mkdir -p "$HUNT_BUILD_DIR" "$PACKAGES"
export RUNNER_TEMP="$(mktemp -d "${TMPDIR:-/tmp}/qaz-ipa.XXXXXX")"
trap 'rm -rf "$RUNNER_TEMP"; rmdir "$LOCK"' EXIT
export GITHUB_STEP_SUMMARY="$RUNNER_TEMP/summary"
export HUNT_OUTPUT_DIR="$PWD/build/ipa/$MODE"
mkdir -p "$HUNT_OUTPUT_DIR"
START=$(date +%s)
EXTRA=()
if [[ "$MODE" == fast ]]; then
  EXTRA+=(SWIFT_OPTIMIZATION_LEVEL=-Onone SWIFT_COMPILATION_MODE=incremental GCC_OPTIMIZATION_LEVEL=0 DEBUG_INFORMATION_FORMAT=dwarf)
fi
(
 cd iOS
 xcodegen generate --spec project.yml
 xcodebuild -resolvePackageDependencies -project HuntMapKZ.xcodeproj -scheme HuntMapKZ -clonedSourcePackagesDirPath "$PACKAGES"
 xcodebuild -project HuntMapKZ.xcodeproj -scheme HuntMapKZ -configuration Release \
   -sdk iphoneos -destination 'generic/platform=iOS' -showBuildTimingSummary \
   -disableAutomaticPackageResolution -derivedDataPath "$HUNT_BUILD_DIR" \
   -clonedSourcePackagesDirPath "$PACKAGES" \
   "${EXTRA[@]}" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' \
   HUNT_OFFLINE_STYLE_URL="${HUNT_OFFLINE_STYLE_URL:-}" MAPTILER_API_KEY="${MAPTILER_API_KEY:-}" \
   build 2>&1 | tee "$HUNT_OUTPUT_DIR/build.log"
)
bash scripts/package-ios-ipa.sh
shasum -a 256 "$HUNT_OUTPUT_DIR/HUNT_MAP_KZ_unsigned.ipa"
echo "Total: $(( $(date +%s) - START )) s"
echo "IPA: $HUNT_OUTPUT_DIR/HUNT_MAP_KZ_unsigned.ipa"
