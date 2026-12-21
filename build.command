#!/bin/bash
# Builds Memoriatus.app and installs it into ~/Applications.
# Double-click this file in Finder, or run: bash build.command
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Memoriatus"
DEST="${MEMORIATUS_DEST:-$HOME/Applications/$APP_NAME.app}"
BUILD_DIR="$(mktemp -d)"
trap 'rm -rf "$BUILD_DIR"' EXIT

echo "Building $APP_NAME..."
mkdir -p "$BUILD_DIR/$APP_NAME.app/Contents/MacOS" "$BUILD_DIR/$APP_NAME.app/Contents/Resources"

cat > "$BUILD_DIR/$APP_NAME.app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Memoriatus</string>
    <key>CFBundleDisplayName</key><string>Memoriatus</string>
    <key>CFBundleIdentifier</key><string>com.memoriatus.app</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleShortVersionString</key><string>0.1.1</string>
    <key>CFBundleExecutable</key><string>Memoriatus</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# App icon: neon memory-palace alley. Stored base64 in the repo so the
# whole project stays text; decoded and packed into an .icns here.
if [ -f assets/icon.png.b64 ]; then
    ICONSET="$BUILD_DIR/AppIcon.iconset"
    mkdir -p "$ICONSET"
    base64 -D -i assets/icon.png.b64 -o "$BUILD_DIR/icon-1024.png"
    for size in 16 32 128 256 512; do
        sips -z $size $size "$BUILD_DIR/icon-1024.png" \
            --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z $double $double "$BUILD_DIR/icon-1024.png" \
            --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" \
        -o "$BUILD_DIR/$APP_NAME.app/Contents/Resources/AppIcon.icns"
fi

ARCH="$(uname -m)"
swiftc -O -whole-module-optimization -Xlinker -dead_strip \
    -target "$ARCH-apple-macos13.0" \
    -framework SwiftUI -framework SceneKit -framework AppKit \
    -framework CryptoKit -framework Security \
    Sources/*.swift \
    -o "$BUILD_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME"
strip -x "$BUILD_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME" || true

if [ -n "${MEMORIATUS_SIGN_IDENTITY:-}" ]; then
    # Developer ID signing with hardened runtime, ready for notarization.
    codesign --force --deep --options runtime --timestamp \
        --sign "$MEMORIATUS_SIGN_IDENTITY" "$BUILD_DIR/$APP_NAME.app"
else
    codesign --force --deep --sign - "$BUILD_DIR/$APP_NAME.app"
fi

echo "Running self-test..."
"$BUILD_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME" --self-test
codesign --verify --deep --strict "$BUILD_DIR/$APP_NAME.app"
echo "Self-test and signature check passed."

if [ "${CI:-}" = "true" ]; then
    echo "Launch test: timing cold start..."
    START=$(date +%s)
    open "$BUILD_DIR/$APP_NAME.app"
    for i in $(seq 1 30); do
        if pgrep -x "$APP_NAME" >/dev/null; then break; fi
        sleep 1
    done
    if ! pgrep -x "$APP_NAME" >/dev/null; then
        echo "LAUNCH TEST FAILED: process never appeared"
        exit 1
    fi
    sleep 3
    if ! pgrep -x "$APP_NAME" >/dev/null; then
        echo "LAUNCH TEST FAILED: process died within 3 seconds"
        exit 1
    fi
    echo "Launch test passed: running after $(( $(date +%s) - START ))s"
    pkill -x "$APP_NAME" || true
fi

mkdir -p "$(dirname "$DEST")"
rm -rf "$DEST"
cp -R "$BUILD_DIR/$APP_NAME.app" "$DEST"

echo "Installed: $DEST"
if [ "${MEMORIATUS_NO_OPEN:-0}" != "1" ]; then
    echo "Opening it now..."
    open "$DEST"
fi
