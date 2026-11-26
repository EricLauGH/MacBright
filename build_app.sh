#!/bin/bash
# Builds ExtraBrightness.app (v2.4, menu-bar app) from Sources/*.swift
# using only the Swift compiler that ships with macOS / Xcode Command
# Line Tools. No Xcode project is required.
#
# Usage:  ./build_app.sh
# Result: ./ExtraBrightness.app  (in this folder)
#
# Signing order (important, do not reorder):
#   compile per-arch -> lipo universal -> copy resources ->
#   xattr -cr -> codesign --force --deep --sign - ->
#   codesign --verify --deep --strict
# This is Path B signing (ad-hoc, no paid Apple Developer account):
# the signature is created locally on your Mac, so the app is never a
# quarantined download. See README.md, "Why macOS warns you".

set -euo pipefail

cd "$(dirname "$0")"

# If this folder arrived via a download/zip, its files may carry the
# com.apple.quarantine flag. Strip it from the *sources* now so nothing
# quarantined flows into the build. The finished .app is created fresh
# on this Mac by this script, so it is not a quarantined download.
xattr -dr com.apple.quarantine . 2>/dev/null || true

APP_NAME="ExtraBrightness"
APP_DIR="${APP_NAME}.app"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
RES_DIR="${APP_DIR}/Contents/Resources"

if ! command -v swiftc >/dev/null 2>&1; then
    echo "error: swiftc not found." >&2
    echo "Install the Xcode Command Line Tools first:  xcode-select --install" >&2
    exit 1
fi

echo "Cleaning previous build…"
rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

echo "Writing Info.plist…"
cat > "${APP_DIR}/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>ExtraBrightness</string>
    <key>CFBundleDisplayName</key>
    <string>Extra Brightness</string>
    <key>CFBundleIdentifier</key>
    <string>local.extrabrightness.app</string>
    <key>CFBundleVersion</key>
    <string>6</string>
    <key>CFBundleShortVersionString</key>
    <string>2.4.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>ExtraBrightness</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 Eric Lau</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
</dict>
</plist>
PLIST

# Build a universal binary (Apple Silicon + Intel) when possible;
# fall back to the host architecture if a target fails.
build_one() {
    local arch="$1"
    echo "Compiling for ${arch}…"
    swiftc \
        -O \
        -parse-as-library \
        -target "${arch}-apple-macos13.0" \
        -framework AppKit \
        -framework SwiftUI \
        -framework Metal \
        -framework QuartzCore \
        -framework CoreGraphics \
        -framework IOKit \
        -framework ServiceManagement \
        Sources/*.swift \
        -o "${MACOS_DIR}/${APP_NAME}-${arch}"
}

ARCHS=()
if build_one arm64; then ARCHS+=("arm64"); fi
if build_one x86_64; then ARCHS+=("x86_64"); fi

if [ "${#ARCHS[@]}" -eq 0 ]; then
    echo "error: compilation failed for every architecture." >&2
    exit 1
fi

if [ "${#ARCHS[@]}" -eq 2 ]; then
    echo "Creating universal binary…"
    lipo -create \
        "${MACOS_DIR}/${APP_NAME}-arm64" \
        "${MACOS_DIR}/${APP_NAME}-x86_64" \
        -output "${MACOS_DIR}/${APP_NAME}"
    rm "${MACOS_DIR}/${APP_NAME}-arm64" "${MACOS_DIR}/${APP_NAME}-x86_64"
else
    mv "${MACOS_DIR}/${APP_NAME}-${ARCHS[0]}" "${MACOS_DIR}/${APP_NAME}"
    echo "note: built for ${ARCHS[0]} only."
fi

chmod +x "${MACOS_DIR}/${APP_NAME}"

# App icon (built ahead of time into Resources/, see Design/make_icon.py
# and Design/make_icns.sh). Fail loudly if it is missing — v2 must not
# ship icon-less.
if [ -f "Resources/AppIcon.icns" ]; then
    echo "Copying app icon…"
    cp "Resources/AppIcon.icns" "${RES_DIR}/AppIcon.icns"
else
    echo "error: Resources/AppIcon.icns is missing." >&2
    echo "Build it with:  python3 Design/make_icon.py   (or, on a Mac: Design/make_icns.sh)" >&2
    exit 1
fi

# PkgInfo is optional on modern macOS, but including the classic file
# keeps bundle validators and older tooling happy.
printf 'APPL????' > "${APP_DIR}/Contents/PkgInfo"

# --- Code signing -----------------------------------------------------
# IMPORTANT, learned the hard way by many generated apps:
#  * Never transport a pre-built, signed .app through a zip / chat /
#    AirDrop: extended attributes and resource forks added in transit
#    invalidate the seal ("code object is not signed at all" /
#    "resource fork, Finder information, or similar detritus not
#    allowed"). That is why this project ships as *source* and the
#    signature is created here, on your Mac, as the last build step.
#  * Sign AFTER lipo creates the universal binary — signing first and
#    merging afterwards would invalidate the signature.
#  * Clear all extended attributes BEFORE signing, then sign, then
#    VERIFY. A build that fails verification must fail loudly, not
#    silently ship a broken app, so there is no "|| true" here.
echo "Clearing extended attributes…"
xattr -cr "${APP_DIR}"

echo "Ad-hoc signing (locally built app, no Developer ID)…"
codesign --force --deep --sign - --timestamp=none "${APP_DIR}"

echo "Verifying signature…"
codesign --verify --deep --strict --verbose=2 "${APP_DIR}"
codesign -dvv "${APP_DIR}" 2>&1 | grep -E '^(Identifier|Format|Signature|TeamIdentifier)=' || true

# Quarantine is not part of the code seal, so removing it after
# signing is safe and saves a Gatekeeper prompt if it snuck in.
xattr -d com.apple.quarantine "${APP_DIR}" 2>/dev/null || true

echo "Signature OK: ad-hoc signed and verified on this Mac."

echo ""
echo "Done: ${APP_DIR}"
echo "Run it with:  open ${APP_DIR}"
echo "It lives in the menu bar (sun icon) — there is no Dock icon or window."
echo "Optional:     ./make_dmg.sh   to package it as ExtraBrightness-2.4.0.dmg"
