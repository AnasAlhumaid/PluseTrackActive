#!/bin/bash
# Builds PulseTrack with dummy data, captures 3 simulator screenshots, builds 6.5" marketing JPGs.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/AppStoreScreenshots"
RAW="$OUT/simulator_raw"
DERIVED="/tmp/PulseTrackScreenshotDerived"
BUNDLE_ID="AnasAlhumaid.PulseTrack"

# 6.5" App Store size (1242×2688) — iPhone 11 Pro Max / XS Max class
SIM_NAME="${SIM_NAME:-iPhone 11 Pro Max}"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
if [[ ! -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]]; then
  echo "Install Xcode and run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

mkdir -p "$RAW"

echo "==> Building PulseTrack…"
xcodebuild \
  -project "$ROOT/PulseTrack.xcodeproj" \
  -scheme "PulseTrack" \
  -destination "platform=iOS Simulator,name=$SIM_NAME" \
  -derivedDataPath "$DERIVED" \
  build -quiet

APP="$DERIVED/Build/Products/Debug-iphonesimulator/PulseTrack.app"

UDID=$(xcrun simctl list devices available | grep "$SIM_NAME (" | head -1 | sed -E 's/.*\(([A-F0-9-]+)\).*/\1/' || true)
if [[ -z "$UDID" ]]; then
  echo "Simulator '$SIM_NAME' not found. Install it in Xcode → Settings → Platforms."
  xcrun simctl list devices available | grep iPhone | head -10
  exit 1
fi

echo "==> Using simulator: $SIM_NAME ($UDID)"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b

xcrun simctl install "$UDID" "$APP"
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true

echo "==> Launching with dummy data (-ScreenshotMode)…"
xcrun simctl launch "$UDID" "$BUNDLE_ID" -ScreenshotMode
sleep 3

W=390
H=844
MID_X=$((W / 2))
# Swipe from lower-middle to upper-middle (scroll content up)
swipe_up() {
  xcrun simctl ui "$UDID" swipe "$MID_X" 700 "$MID_X" 200 2>/dev/null || \
    xcrun simctl io "$UDID" swipe "$MID_X" 700 "$MID_X" 200 2>/dev/null || true
}

capture() {
  local n="$1"
  xcrun simctl io "$UDID" screenshot "$RAW/${n}.png"
  echo "  saved $RAW/${n}.png"
}

echo "==> Capturing 3 screenshots…"
capture "01_top"
sleep 1
swipe_up
sleep 1
capture "02_mid"
sleep 1
swipe_up
sleep 1
capture "03_bottom"

echo "==> Building 6.5\" marketing frames (1242×2688)…"
python3 "$OUT/build_starry_6_5.py" \
  "$RAW/01_top.png" \
  "$RAW/02_mid.png" \
  "$RAW/03_bottom.png"

echo ""
echo "Done."
echo "  Raw simulator:     $RAW/"
echo "  App Store 6.5\":   $OUT/6.5_inch_Starry/"
echo "Upload StarryStyle_1/2/3.jpg to App Store Connect → 6.5\" Display"
