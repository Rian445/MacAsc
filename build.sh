#!/bin/bash

# Exit on any error
set -e

echo "=== Building Mac ASC.app ==="

# Define directories
APP_DIR="Mac ASC.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

# Create standard macOS App Bundle structure
echo "Creating app directory structure..."
rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}"
mkdir -p "${RESOURCES_DIR}"

# Sync app icon from Resources/MacASC_logo.png
if [ -f "Resources/MacASC_logo.png" ]; then
    cp "Resources/MacASC_logo.png" "app_icon.png" 2>/dev/null || true
    cp "Resources/MacASC_logo.png" "${RESOURCES_DIR}/MacASC_logo.png" 2>/dev/null || true
fi

if [ -f "Resources/asc_menubaricon.png" ]; then
    cp "Resources/asc_menubaricon.png" "${RESOURCES_DIR}/asc_menubaricon.png" 2>/dev/null || true
fi

# Copy customized App Logos
cp Resources/icons8-walter-white.svg "${RESOURCES_DIR}/" 2>/dev/null || true
cp Resources/icons8-spider-man-new-25.png "${RESOURCES_DIR}/" 2>/dev/null || true
cp Resources/icons8-batman-logo-25.png "${RESOURCES_DIR}/" 2>/dev/null || true
cp Resources/icons8-phoenix-30.apng.apng "${RESOURCES_DIR}/" 2>/dev/null || true
cp Resources/icons8-recording-50.apng.apng "${RESOURCES_DIR}/" 2>/dev/null || true
cp Resources/icons8-fire-40.apng.apng "${RESOURCES_DIR}/" 2>/dev/null || true

# Copy bundled UI fonts (Silkscreen pixel display + JetBrains Mono body)
if [ -d "Resources/Fonts" ]; then
    mkdir -p "${RESOURCES_DIR}/Fonts"
    cp Resources/Fonts/*.ttf "${RESOURCES_DIR}/Fonts/" 2>/dev/null || true
fi

# Compile custom application icon if app_icon.png exists
if [ -f "app_icon.png" ]; then
    echo "Converting app_icon.png into native macOS AppIcon.icns..."
    ICON_SET_DIR="AppIcon.iconset"
    mkdir -p "$ICON_SET_DIR"
    
    # Generate standard macOS icon set sizes using sips
    sips -s format png -z 16 16     app_icon.png --out "${ICON_SET_DIR}/icon_16x16.png" > /dev/null 2>&1
    sips -s format png -z 32 32     app_icon.png --out "${ICON_SET_DIR}/icon_16x16@2x.png" > /dev/null 2>&1
    sips -s format png -z 32 32     app_icon.png --out "${ICON_SET_DIR}/icon_32x32.png" > /dev/null 2>&1
    sips -s format png -z 64 64     app_icon.png --out "${ICON_SET_DIR}/icon_32x32@2x.png" > /dev/null 2>&1
    sips -s format png -z 128 128   app_icon.png --out "${ICON_SET_DIR}/icon_128x128.png" > /dev/null 2>&1
    sips -s format png -z 256 256   app_icon.png --out "${ICON_SET_DIR}/icon_128x128@2x.png" > /dev/null 2>&1
    sips -s format png -z 256 256   app_icon.png --out "${ICON_SET_DIR}/icon_256x256.png" > /dev/null 2>&1
    sips -s format png -z 512 512   app_icon.png --out "${ICON_SET_DIR}/icon_256x256@2x.png" > /dev/null 2>&1
    sips -s format png -z 512 512   app_icon.png --out "${ICON_SET_DIR}/icon_512x512.png" > /dev/null 2>&1
    sips -s format png -z 1024 1024 app_icon.png --out "${ICON_SET_DIR}/icon_512x512@2x.png" > /dev/null 2>&1
    
    # Compile iconset folder to single .icns file
    iconutil -c icns "$ICON_SET_DIR" -o "${RESOURCES_DIR}/AppIcon.icns"
    
    # Clean up temporary icon folder
    rm -rf "$ICON_SET_DIR"
    echo "AppIcon.icns compiled successfully."
else
    echo "Warning: app_icon.png not found. Building without custom icon."
fi



# Find Swift compiler and SDK path (prefer the active Xcode toolchain; CommandLineTools lacks SwiftUI macro plugins)
if [ -z "${DEVELOPER_DIR}" ]; then
    DEVELOPER_DIR="$(xcode-select -p 2>/dev/null || echo /Library/Developer/CommandLineTools)"
fi
export DEVELOPER_DIR
SDK_PATH=$(xcrun --show-sdk-path --sdk macosx)
echo "Using macOS SDK at: ${SDK_PATH}"

# Compile all Swift files together from the Sources directory
echo "Compiling Swift files..."
swiftc -O \
  -sdk "${SDK_PATH}" \
  -target arm64-apple-macosx13.0 \
  Sources/*.swift \
  -o "${MACOS_DIR}/Mac ASC"

# Create Info.plist file to hide Dock icon, set app properties, and lock network access
echo "Creating Info.plist..."
cat <<EOF > "${CONTENTS_DIR}/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>Mac ASC</string>
    <key>CFBundleIdentifier</key>
    <string>com.rian445.MacASC</string>
    <key>CFBundleName</key>
    <string>Mac ASC</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.0.0</string>
    <key>CFBundleSignature</key>
    <string>????</string>
    <key>CFBundleVersion</key>
    <string>2.0.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSRequiresAquaSystemAppearance</key>
    <false/>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>Mac ASC requires microphone access to record voice audio alongside screen recordings.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>Mac ASC requires screen recording access to capture your display or selected windows.</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>com.rian445.MacASC</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>macasc</string>
            </array>
        </dict>
    </array>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <false/>
    </dict>
</dict>
</plist>
EOF

# Make sure binary is executable
chmod +x "${MACOS_DIR}/Mac ASC"

# Sign the app bundle with deep ad-hoc code signing for local execution security
echo "Signing app bundle..."
codesign --force --deep --sign - "Mac ASC.app"

echo "=== Build Completed Successfully! ==="

# Build Installer DMG
echo "=== Packaging Installer DMG ==="
DMG_TEMP_DIR="dmg_temp"
mkdir -p "$DMG_TEMP_DIR"

# Copy the app bundle
cp -R "Mac ASC.app" "$DMG_TEMP_DIR/"

# Create symlink to /Applications
ln -sf /Applications "$DMG_TEMP_DIR/Applications"

# Build DMG using hdiutil
DMG_NAME="Mac_ASC.dmg"
rm -f "$DMG_NAME"
hdiutil create -volname "Mac ASC" -srcfolder "$DMG_TEMP_DIR" -ov -format UDZO "$DMG_NAME"

# Clean up temp dir
rm -rf "$DMG_TEMP_DIR"

echo "=== DMG Created Successfully: ${DMG_NAME} ==="

# Automatically calculate and update SHA-256 checksum in Homebrew Cask
CASK_FILE="Casks/macasc.rb"
if [ -f "$CASK_FILE" ]; then
    echo "=== Updating SHA-256 Checksum in ${CASK_FILE} ==="
    NEW_SHA=$(shasum -a 256 "$DMG_NAME" | awk '{print $1}')
    sed -i '' -E "s/sha256 \"[a-f0-9]{64}\"/sha256 \"${NEW_SHA}\"/" "$CASK_FILE"
    echo "Updated ${CASK_FILE} with SHA-256: ${NEW_SHA}"
fi

