#!/bin/bash
# Captures a real PulseTrack UI screenshot (mock Health data) and builds 3 App Store JPGs.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/AppStoreScreenshots"
DERIVED="/tmp/PulseTrackScreenshotDerived"
BUNDLE_ID="AnasAlhumaid.PulseTrack"
SIM_NAME="${SIM_NAME:-iPhone 16 Pro}"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
if [[ ! -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]]; then
  echo "Xcode is required. Install Xcode and run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

echo "Building PulseTrack (ScreenshotMode)…"
xcodebuild \
  -project "$ROOT/PulseTrack.xcodeproj" \
  -scheme "PulseTrack Screenshots" \
  -destination "platform=iOS Simulator,name=$SIM_NAME" \
  -derivedDataPath "$DERIVED" \
  build >/dev/null

APP="$DERIVED/Build/Products/Debug-iphonesimulator/PulseTrack.app"
UDID=$(xcrun simctl list devices available | grep "$SIM_NAME (" | head -1 | sed -E 's/.*\(([A-F0-9-]+)\).*/\1/')
if [[ -z "$UDID" ]]; then
  echo "Simulator '$SIM_NAME' not found. Install an iOS simulator runtime in Xcode → Settings → Platforms."
  exit 1
fi

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl launch "$UDID" "$BUNDLE_ID" -ScreenshotMode
sleep 3

RAW="$OUT/app-capture.png"
xcrun simctl io "$UDID" screenshot "$RAW"
echo "Saved simulator capture: $RAW"

python3 "$OUT/build_premium_marketing.py" "$RAW"
echo "Done. Upload PulseTrack_AppStore_1/2/3.jpg from $OUT"
