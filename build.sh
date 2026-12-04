#!/bin/bash
set -e

echo ""
echo "╔══════════════════════════════════════════╗"
echo "║          HyperMac — Build Script         ║"
echo "╚══════════════════════════════════════════╝"
echo ""

# ── Step 0: Terminate existing instances ──
if [ "$CI" != "true" ] && [ "$1" != "--no-run" ]; then
    echo "🛑 Stopping any running instances..."
    pkill -9 HyperMac 2>/dev/null || true
    pkill -9 DisplayControl 2>/dev/null || true
    sleep 0.5
fi

# ── Step 1: Build (Default: Apple Silicon chip M / Optional: --universal) ──
BUILD_UNIVERSAL=false
for arg in "$@"; do
    if [ "$arg" = "--universal" ]; then
        BUILD_UNIVERSAL=true
    fi
done

if [ "$BUILD_UNIVERSAL" = "true" ]; then
    echo "🔨 Building HyperMac (Release - Universal 2: arm64 + x86_64)..."
    BUILD_ROOT=".build/universal"
    mkdir -p "$BUILD_ROOT/slices"
    rm -f "$BUILD_ROOT/slices/HyperMac.arm64" "$BUILD_ROOT/slices/HyperMac.x86_64" "$BUILD_ROOT/HyperMac"

    for ARCH in arm64 x86_64; do
        echo "  -> Compiling $ARCH..."
        swift build -c release -debug-info-format none --scratch-path "$BUILD_ROOT/$ARCH" --triple "${ARCH}-apple-macosx"
        BIN_DIR=$(swift build -c release -debug-info-format none --scratch-path "$BUILD_ROOT/$ARCH" --triple "${ARCH}-apple-macosx" --show-bin-path)
        lipo "$BIN_DIR/HyperMac" -verify_arch "$ARCH"
        cp "$BIN_DIR/HyperMac" "$BUILD_ROOT/slices/HyperMac.$ARCH"
    done

    BINARY="$BUILD_ROOT/HyperMac"
    echo "  -> Merging with lipo (Universal 2)..."
    lipo -create "$BUILD_ROOT/slices/HyperMac.arm64" "$BUILD_ROOT/slices/HyperMac.x86_64" -output "$BINARY"
    for ARCH in arm64 x86_64; do
        lipo "$BINARY" -verify_arch "$ARCH"
        lipo Resources/smc -verify_arch "$ARCH"
    done
else
    echo "⚡ Building HyperMac (Tốc độ cao - Chip M: M1/M2/M3/M4)..."
    swift build -c release
    BINARY=".build/release/HyperMac"
fi

if [ ! -f "$BINARY" ]; then
    echo "❌ Build failed – binary not found."
    exit 1
fi
echo "🧹 Stripping non-global symbols..."
strip -x "$BINARY" 2>/dev/null || true
echo "✅ Build succeeded: $(file "$BINARY")"

# ── Step 2: Create .app bundle ──
APP_NAME="HyperMac"
BUILD_DIR="build"
APP_DIR="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS="${APP_DIR}/Contents"
MACOS="${CONTENTS}/MacOS"
RESOURCES="${CONTENTS}/Resources"

echo "📦 Creating app bundle..."
rm -rf "${BUILD_DIR}"
mkdir -p "${MACOS}" "${RESOURCES}"

cp "$BINARY" "${MACOS}/"

# Copy Resources (AppIcon.icns, cover.jpg, SMC tools, etc.)
if [ -d "Resources" ]; then
    echo "🎨 Copying app resources (icons, cover image, SMC tools)..."
    cp -R Resources/* "${RESOURCES}/"
    chmod +x "${RESOURCES}/smc" "${RESOURCES}/displaycontrol-power" "${RESOURCES}/install-helper.sh" 2>/dev/null || true
fi
if [ -f "LICENSE" ]; then
    cp "LICENSE" "${RESOURCES}/LICENSE"
fi

# Info.plist — LSUIElement hides dock icon (menu-bar only)
cat > "${CONTENTS}/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>HyperMac</string>
    <key>CFBundleIdentifier</key>
    <string>com.opensource.hypermac</string>
    <key>CFBundleName</key>
    <string>HyperMac</string>
    <key>CFBundleDisplayName</key>
    <string>HyperMac</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleVersion</key>
    <string>2.0.1</string>
    <key>CFBundleShortVersionString</key>
    <string>2.0.1</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Nguyễn Khắc Đại. All rights reserved.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>HyperMac sử dụng Bluetooth để tự động ngắt kết nối khi gập nắp máy (Sleep Guard), giúp chống tụt pin và chống nóng máy khi ngủ.</string>
    <key>NSBluetoothPeripheralUsageDescription</key>
    <string>HyperMac quản lý nguồn Bluetooth khi máy Mac vào chế độ ngủ để tiết kiệm pin.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>HyperMac cần quyền ghi màn hình để hiển thị ảnh xem trước các cửa sổ trong trình chuyển đổi Alt+Tab.</string>
    <key>NSAudioCaptureUsageDescription</key>
    <string>HyperMac cần quyền ghi âm thanh hệ thống để điều chỉnh âm lượng và tắt tiếng riêng cho từng ứng dụng.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>HyperMac sử dụng AppleEvents để điều khiển các ứng dụng và màn hình.</string>
</dict>
</plist>
PLIST

# ── Step 3: Code sign ──
# Dùng chứng chỉ self-signed cố định nếu có (scripts/setup-signing-identity.sh).
# Ký ad-hoc tạo cdhash mới mỗi lần build → macOS thu hồi quyền Accessibility
# sau mỗi lần rebuild. Identity cố định giữ nguyên Designated Requirement.
SIGN_IDENTITY="${HYPERMAC_SIGN_IDENTITY:-HyperMac Self-Signed}"
SIGN_KEYCHAIN="${HYPERMAC_SIGN_KEYCHAIN:-}"
FIND_ARGS=()
if [[ -n "${SIGN_KEYCHAIN}" ]]; then
    FIND_ARGS=("${SIGN_KEYCHAIN}")
fi
# Không dùng -v: trên runner CI, cert tự ký không được trust nên -v (valid only)
# sẽ báo 0 identity dù vẫn ký được. codesign chỉ cần identity + private key.
if security find-identity -p codesigning "${FIND_ARGS[@]}" 2>/dev/null | grep -qF "${SIGN_IDENTITY}"; then
    echo "🔏 Code signing (${SIGN_IDENTITY})..."
    CODESIGN_ARGS=(--force --deep --sign "${SIGN_IDENTITY}" --identifier "com.opensource.hypermac")
    if [[ -n "${SIGN_KEYCHAIN}" ]]; then
        CODESIGN_ARGS+=(--keychain "${SIGN_KEYCHAIN}")
    fi
    codesign "${CODESIGN_ARGS[@]}" "${APP_DIR}"
else
    echo "🔏 Code signing (ad-hoc — quyền Accessibility sẽ mất sau mỗi lần build)..."
    echo "   → Chạy ./scripts/setup-signing-identity.sh một lần để hết bị."
    codesign --force --deep --sign - --identifier "com.opensource.hypermac" "${APP_DIR}" 2>/dev/null || true
fi

# ── Step 3.1: Create release zip package ──
echo "📦 Packaging ${BUILD_DIR}/HyperMac.zip for distribution..."
COPYFILE_DISABLE=1 ditto -c -k --norsrc --keepParent "${APP_DIR}" "${BUILD_DIR}/HyperMac.zip"
echo "✅ Package created: ${BUILD_DIR}/HyperMac.zip"

# ── Step 3.2: Create release DMG package ──
echo "📀 Packaging ${BUILD_DIR}/HyperMac.dmg for distribution..."
DMG_TEMP="${BUILD_DIR}/dmg_temp"
rm -rf "${DMG_TEMP}" "${BUILD_DIR}/HyperMac.dmg"
mkdir -p "${DMG_TEMP}"
cp -R "${APP_DIR}" "${DMG_TEMP}/"
ln -s /Applications "${DMG_TEMP}/Applications"
hdiutil create -volname "HyperMac" -srcfolder "${DMG_TEMP}" -ov -format UDZO "${BUILD_DIR}/HyperMac.dmg" >/dev/null 2>&1 || true
rm -rf "${DMG_TEMP}"
if [ -f "${BUILD_DIR}/HyperMac.dmg" ]; then
    echo "✅ Package created: ${BUILD_DIR}/HyperMac.dmg"
fi

if [ "$CI" = "true" ] || [ "$1" = "--no-run" ]; then
    echo "📦 CI build completed. Artifacts are ready at: ${BUILD_DIR}/HyperMac.zip & ${BUILD_DIR}/HyperMac.dmg"
    exit 0
fi

# ── Step 4: Install to /Applications/ ──
echo "🚀 Installing to /Applications/HyperMac.app..."
pkill -9 HyperMac 2>/dev/null || true
pkill -9 DisplayControl 2>/dev/null || true
sleep 0.3
rm -rf /Applications/HyperMac.app
cp -R "${APP_DIR}" /Applications/HyperMac.app
rm -rf /Applications/DisplayControl.app 2>/dev/null || true

# ── Step 5: Launch ──
echo "▶️ Launching /Applications/HyperMac.app..."
open /Applications/HyperMac.app

sleep 1
PID=$(pgrep -x HyperMac || true)
if [ -n "$PID" ]; then
    echo "✅ HyperMac is running with PID: $PID"
else
    echo "⚠️ HyperMac not detected yet, please check Console."
fi

echo ""
echo "══════════════════════════════════════════"
echo "  ✅  HyperMac updated & running!"
echo "══════════════════════════════════════════"
echo ""
