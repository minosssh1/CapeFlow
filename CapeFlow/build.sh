#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SAFE_DIR="$ROOT_DIR/CapeFlow"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$ROOT_DIR/CapeFlow.app"
ICONSET_SRC="$ROOT_DIR/Mousecape/Mousecape/Images.xcassets/AppIcon.appiconset"

mkdir -p "$BUILD_DIR"

echo "🔨 1/4 Building capeflow-cli (Swift CLI & Helper Daemon)..."
swiftc -O \
    -framework Cocoa \
    -framework CoreGraphics \
    -framework SystemConfiguration \
    "$SAFE_DIR/Core/"*.swift \
    "$SAFE_DIR/CLI/main.swift" \
    -o "$BUILD_DIR/capeflow-cli"

echo "🔨 2/4 Building CapeFlow.app (SwiftUI/AppKit GUI Application)..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

swiftc -O -parse-as-library \
    -framework Cocoa \
    -framework SwiftUI \
    -framework CoreGraphics \
    -framework SystemConfiguration \
    -framework UniformTypeIdentifiers \
    "$SAFE_DIR/Core/"*.swift \
    "$SAFE_DIR/GUI/"*.swift \
    -o "$APP_BUNDLE/Contents/MacOS/CapeFlow"

cp "$BUILD_DIR/capeflow-cli" "$APP_BUNDLE/Contents/MacOS/capeflow-cli"

# Build isolated Background-Only helper sub-bundle so LaunchAgent never appears in the Dock
HELPER_APP="$APP_BUNDLE/Contents/Library/LoginItems/CapeFlowHelper.app"
mkdir -p "$HELPER_APP/Contents/MacOS"
cp "$BUILD_DIR/capeflow-cli" "$HELPER_APP/Contents/MacOS/capeflow-cli"
cat > "$HELPER_APP/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>capeflow-cli</string>
    <key>CFBundleIdentifier</key>
    <string>com.minosssh1.capeflow.helper</string>
    <key>CFBundleName</key>
    <string>CapeFlowHelper</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.1.0</string>
    <key>CFBundleVersion</key>
    <string>210</string>
    <key>LSBackgroundOnly</key>
    <true/>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF

# Generate AppIcon.icns if source icons exist
if [[ -d "$ICONSET_SRC" ]]; then
    TMP_ICONSET="/tmp/CapeFlow.iconset"
    rm -rf "$TMP_ICONSET"
    mkdir -p "$TMP_ICONSET"
    cp "$ICONSET_SRC/Mousecape-10 (dragged).png" "$TMP_ICONSET/icon_16x16.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-9 (dragged).png"  "$TMP_ICONSET/icon_16x16@2x.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-8 (dragged).png"  "$TMP_ICONSET/icon_32x32.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-7 (dragged).png"  "$TMP_ICONSET/icon_32x32@2x.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-6 (dragged).png"  "$TMP_ICONSET/icon_128x128.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-5 (dragged).png"  "$TMP_ICONSET/icon_128x128@2x.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-4 (dragged).png"  "$TMP_ICONSET/icon_256x256.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-3 (dragged).png"  "$TMP_ICONSET/icon_256x256@2x.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-2 (dragged).png"  "$TMP_ICONSET/icon_512x512.png" 2>/dev/null || true
    cp "$ICONSET_SRC/Mousecape-1 (dragged).png"  "$TMP_ICONSET/icon_512x512@2x.png" 2>/dev/null || true
    iconutil -c icns "$TMP_ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns" || true
    rm -rf "$TMP_ICONSET"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>CapeFlow</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.minosssh1.capeflow</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>CapeFlow</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.1.0</string>
    <key>CFBundleVersion</key>
    <string>210</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>cape</string>
            </array>
            <key>CFBundleTypeName</key>
            <string>Mousecape Cursor Pack</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
        </dict>
        <dict>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>zip</string>
                <string>cur</string>
                <string>ani</string>
                <string>MightyMouse</string>
            </array>
            <key>CFBundleTypeName</key>
            <string>Cursor Archive or File</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
        </dict>
    </array>
</dict>
</plist>
EOF

echo "🔨 3/4 Building hardened Objective-C mousecloak & mousecloakHelper..."
clang -O2 -fstack-protector-strong -D_FORTIFY_SOURCE=2 -fno-objc-arc -fobjc-weak \
    -include "$ROOT_DIR/Mousecape/mousecloak/mousecloak-Prefix.pch" \
    -framework Cocoa -framework SystemConfiguration -framework CoreGraphics -framework ApplicationServices \
    -I"$ROOT_DIR/Mousecape/mousecloak" \
    -I"$ROOT_DIR/Mousecape/mousecloak/CGSInternal" \
    -I"$ROOT_DIR/Mousecape/mousecloak/vendor" \
    -I"$ROOT_DIR/Mousecape/mousecloak/vendor/GBCli" \
    "$ROOT_DIR/Mousecape/mousecloak/"*.m \
    "$ROOT_DIR/Mousecape/mousecloak/vendor/GBCli/"*.m \
    -o "$BUILD_DIR/mousecloak"

clang -O2 -fstack-protector-strong -D_FORTIFY_SOURCE=2 -fno-objc-arc -fobjc-weak \
    -include "$ROOT_DIR/Mousecape/mousecloak/mousecloak-Prefix.pch" \
    -framework Cocoa -framework SystemConfiguration -framework CoreGraphics -framework ApplicationServices \
    -I"$ROOT_DIR/Mousecape/mousecloak" \
    -I"$ROOT_DIR/Mousecape/mousecloak/CGSInternal" \
    -I"$ROOT_DIR/Mousecape/mousecloak/vendor" \
    -I"$ROOT_DIR/Mousecape/mousecloak/vendor/GBCli" \
    "$ROOT_DIR/Mousecape/mousecloakHelper/main.m" \
    "$ROOT_DIR/Mousecape/mousecloak/apply.m" \
    "$ROOT_DIR/Mousecape/mousecloak/backup.m" \
    "$ROOT_DIR/Mousecape/mousecloak/restore.m" \
    "$ROOT_DIR/Mousecape/mousecloak/listen.m" \
    "$ROOT_DIR/Mousecape/mousecloak/scale.m" \
    "$ROOT_DIR/Mousecape/mousecloak/MCPrefs.m" \
    "$ROOT_DIR/Mousecape/mousecloak/MCDefs.m" \
    "$ROOT_DIR/Mousecape/mousecloak/NSBitmapImageRep+ColorSpace.m" \
    -o "$BUILD_DIR/mousecloakHelper"

echo "🔐 4/4 Applying Ad-Hoc Hardened Runtime code signatures..."
codesign --force --sign - --options runtime "$BUILD_DIR/capeflow-cli"
codesign --force --sign - --options runtime "$BUILD_DIR/mousecloak"
codesign --force --sign - --options runtime "$BUILD_DIR/mousecloakHelper"
codesign --force --sign - --options runtime "$HELPER_APP/Contents/MacOS/capeflow-cli"
codesign --force --deep --sign - --options runtime "$HELPER_APP"
codesign --force --deep --sign - --options runtime "$APP_BUNDLE"

echo "✅ All builds complete!"
ls -lh "$BUILD_DIR/capeflow-cli" "$BUILD_DIR/mousecloak" "$BUILD_DIR/mousecloakHelper"
ls -ld "$APP_BUNDLE"
