#!/usr/bin/env bash
# Builds do-it-bro.app from the Swift package — no Xcode project needed.
# Usage: ./build-app.sh   (then open build/do-it-bro.app)
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="do-it-bro"
BUNDLE_ID="com.doitbro.app"
EXEC_NAME="DoItBro"
BUILD_DIR=".build/release"
APP_DIR="build/$APP_NAME.app"
BULL="Sources/DoItBro/Resources/bull.png"

echo "▸ swift build (release)"
swift build -c release

echo "▸ bundling $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BUILD_DIR/$EXEC_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"

# SPM resource bundle (dev-time resources, e.g. bull.png via Bundle.module)
if [ -d "$BUILD_DIR/DoItBro_DoItBro.bundle" ]; then
  cp -R "$BUILD_DIR/DoItBro_DoItBro.bundle" "$APP_DIR/Contents/Resources/"
fi
# Place the bull logo where Bundle.main can find it
if [ -f "$BULL" ]; then
  cp "$BULL" "$APP_DIR/Contents/Resources/bull.png"
fi

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>do-it-bro</string>
    <key>CFBundleDisplayName</key><string>do-it-bro</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSMicrophoneUsageDescription</key><string>do-it-bro uses the microphone only while you tap the mic button to dictate your tasks.</string>
</dict>
</plist>
PLIST

# App icon: generate AppIcon.icns from the bull logo
if [ -f "$BULL" ] && command -v sips >/dev/null && command -v iconutil >/dev/null; then
  echo "▸ generating AppIcon.icns from bull.png"
  ICONSET="build/AppIcon.iconset"
  rm -rf "$ICONSET"; mkdir -p "$ICONSET"
  sips -z 16 16    "$BULL" --out "$ICONSET/icon_16x16.png"      >/dev/null
  sips -z 32 32    "$BULL" --out "$ICONSET/icon_16x16@2x.png"   >/dev/null
  sips -z 32 32    "$BULL" --out "$ICONSET/icon_32x32.png"      >/dev/null
  sips -z 64 64    "$BULL" --out "$ICONSET/icon_32x32@2x.png"   >/dev/null
  sips -z 128 128  "$BULL" --out "$ICONSET/icon_128x128.png"    >/dev/null
  sips -z 256 256  "$BULL" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
  sips -z 256 256  "$BULL" --out "$ICONSET/icon_256x256.png"    >/dev/null
  sips -z 512 512  "$BULL" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
  sips -z 512 512  "$BULL" --out "$ICONSET/icon_512x512.png"    >/dev/null
  sips -z 1024 1024 "$BULL" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
  if iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns" 2>/dev/null; then
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP_DIR/Contents/Info.plist" 2>/dev/null || true
  fi
  rm -rf "$ICONSET"
fi

echo "▸ ad-hoc codesign"
codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true

echo ""
echo "✅ Built $APP_DIR"
echo "   Run it:  open $APP_DIR"
echo "   (a bull icon will appear in your menu bar)"
