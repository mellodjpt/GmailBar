#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="GmailBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

FRAMEWORKS=(-framework Cocoa -framework WebKit -framework ServiceManagement -framework UserNotifications)

swiftc main.swift -o GmailBar_arm64 "${FRAMEWORKS[@]}" -target arm64-apple-macosx13.0
swiftc main.swift -o GmailBar_x86_64 "${FRAMEWORKS[@]}" -target x86_64-apple-macosx13.0

lipo -create GmailBar_arm64 GmailBar_x86_64 -output "$APP/Contents/MacOS/GmailBar"
rm -f GmailBar_arm64 GmailBar_x86_64

codesign --force --deep --sign - "$APP"

echo "Build concluído: $APP"
