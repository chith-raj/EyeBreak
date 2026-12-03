#!/usr/bin/env bash
# Builds EyeBreak.app using only the Xcode Command Line Tools.
#
#   scripts/build-app.sh            # build build/EyeBreak.app
#   scripts/build-app.sh --run      # build, then launch it
#   scripts/build-app.sh --test     # also run the EyeBreakCore unit tests first
#
# Short intervals for manual testing (after building):
#   open build/EyeBreak.app --args -EyeBreakWorkDuration 30 -EyeBreakBreakDuration 10
set -euo pipefail

cd "$(dirname "$0")/.."

RUN=0
TEST=0
for arg in "$@"; do
  case "$arg" in
    --run) RUN=1 ;;
    --test) TEST=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

APP_NAME="EyeBreak"
BUNDLE_ID="dev.eyebreak.EyeBreak"
VERSION="0.1.0"
BUILD_NUMBER="1"
APP="build/${APP_NAME}.app"

if [[ "$TEST" == 1 ]]; then
  echo "==> Running EyeBreakCore tests"
  swift test --package-path EyeBreakCore
fi

echo "==> Compiling (release)"
swift build -c release --product "$APP_NAME"
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "==> Assembling ${APP}"
# Quit a running copy so the bundle can be replaced.
osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleExecutable</key>
	<string>${APP_NAME}</string>
	<key>CFBundleIdentifier</key>
	<string>${BUNDLE_ID}</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD_NUMBER}</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.healthcare-fitness</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo "==> Signing (ad-hoc, runs on this Mac only)"
codesign --force --sign - --options runtime \
  --entitlements EyeBreak/EyeBreak.entitlements \
  "$APP"
codesign --verify --strict "$APP"

echo "==> Built $(pwd)/$APP"

if [[ "$RUN" == 1 ]]; then
  open "$APP"
  echo "==> Launched. Look for the eye icon in the menu bar."
fi
