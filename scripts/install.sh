#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DEST="/Applications/Tilebar.app"
BUILD_LOG="/tmp/tilebar_install_build.log"

echo "Running Tilebar unit tests..."
if sysctl -n hw.optional.arm64 2>/dev/null | grep -q 1; then
  (cd "$ROOT_DIR" && arch -arm64 swift test --filter TilebarTests)
else
  (cd "$ROOT_DIR" && swift test --filter TilebarTests)
fi

echo "Building universal Release Tilebar.app..."
xcodebuild \
  -project "$ROOT_DIR/Tilebar.xcodeproj" \
  -scheme Tilebar \
  -configuration Release \
  -derivedDataPath "$ROOT_DIR/.build/xcode-derived" \
  CODE_SIGNING_ALLOWED=NO \
  build > "$BUILD_LOG" 2>&1

# Pick a persistent signing identity so macOS privacy grants survive rebuilds
SIGN_ID="-"
if security find-identity -v -p codesigning | grep -q '"Tilebar Local Dev"'; then
  SIGN_ID="Tilebar Local Dev"
elif VALID_CERT=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application|Apple Development/ {print $2; exit}') && [[ -n "${VALID_CERT:-}" ]]; then
  SIGN_ID="$VALID_CERT"
elif security find-identity -p codesigning | grep -q '"Tilebar Local Dev"'; then
  SIGN_ID="Tilebar Local Dev"
fi

echo "Installing to $APP_DEST (signing with: $SIGN_ID)..."
pkill -x Tilebar || true
sleep 0.4
rm -rf "$APP_DEST"
ditto "$ROOT_DIR/.build/xcode-derived/Build/Products/Release/Tilebar.app" "$APP_DEST"

codesign --force --deep --sign "$SIGN_ID" \
  --entitlements "$ROOT_DIR/Resources/Tilebar.entitlements" \
  --options runtime \
  "$APP_DEST"

codesign --verify --deep --strict "$APP_DEST"
touch "$APP_DEST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_DEST"
if sysctl -n hw.optional.arm64 2>/dev/null | grep -q 1; then
  arch -arm64 open -a "$APP_DEST"
else
  open -a "$APP_DEST"
fi
echo "Tilebar installed and launched from $APP_DEST"
