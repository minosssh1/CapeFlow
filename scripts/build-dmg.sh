#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$DIR")"
VOL_NAME="MousecapeSafe"
RW_DMG="/tmp/MousecapeSafe-rw.dmg"
FINAL_DMG="${1:-$PROJECT_DIR/build/MousecapeSafe-Installer.dmg}"
mkdir -p "$(dirname "$FINAL_DMG")"
MOUNT_DIR="/Volumes/$VOL_NAME"
APP_SRC="${2:-$PROJECT_DIR/MousecapeSafe.app}"

if [ ! -d "$APP_SRC" ]; then
    echo "❌ App bundle not found at $APP_SRC. Building first..."
    "$PROJECT_DIR/MousecapeSafe/build.sh"
fi

hdiutil detach "$MOUNT_DIR" 2>/dev/null || true
rm -f "$RW_DMG" "$FINAL_DMG"

echo "1. Creating read-write DMG image..."
hdiutil create -size 30m -volname "$VOL_NAME" -fs HFS+ -ov "$RW_DMG" >/dev/null

echo "2. Mounting image..."
hdiutil attach "$RW_DMG" -readwrite -nobrowse >/dev/null
sleep 1

echo "3. Copying MousecapeSafe.app and Applications link..."
cp -R "$APP_SRC" "$MOUNT_DIR/MousecapeSafe.app"
ln -s /Applications "$MOUNT_DIR/Applications"

echo "4. Setting clean Finder layout..."
osascript << 'APPLESCRIPT' || true
tell application "Finder"
    tell disk "MousecapeSafe"
        open
        delay 1
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {220, 160, 800, 520}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 104
        set position of item "MousecapeSafe.app" of container window to {165, 175}
        set position of item "Applications" of container window to {415, 175}
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT

echo "5. Finalizing DMG..."
sync
sleep 1
hdiutil detach "$MOUNT_DIR" >/dev/null

echo "6. Compressing into release DMG..."
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$FINAL_DMG" -ov >/dev/null
rm -f "$RW_DMG"

echo "✅ Done! Release DMG created at: $FINAL_DMG"
ls -lh "$FINAL_DMG"
