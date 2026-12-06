#!/bin/bash
# Builds CatPet.app next to this script. Needs Xcode or the Command Line Tools
# (install them with: xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"
APP="CatPet.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/sprites"
cp sprites/*.png "$APP/Contents/Resources/sprites/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>CatPet</string>
  <key>CFBundleIdentifier</key><string>com.callmetaif.catpet</string>
  <key>CFBundleExecutable</key><string>CatPet</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc -O -parse-as-library -framework AppKit -o "$APP/Contents/MacOS/CatPet" Sources/main.swift
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
if [ "${1:-}" = "install" ]; then
  # Put the app in /Applications and start it. It turns on "start at login" by itself,
  # so the cats come back every time you log in.
  pkill -x CatPet 2>/dev/null || true
  rm -rf "/Applications/$APP"
  cp -R "$APP" /Applications/
  open "/Applications/$APP"
  echo "Installed to /Applications and started. The cats will start every time you log in."
else
  echo "Built $APP. Start it with: open $APP   (or run ./build.sh install to keep it running always)"
fi
