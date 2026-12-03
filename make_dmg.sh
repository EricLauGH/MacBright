#!/bin/bash
# Packages ExtraBrightness.app as a drag-to-install DMG.
#
# Usage:  ./build_app.sh && ./make_dmg.sh
# Result: exactly ONE dmg, created in your Downloads folder:
#         ~/Downloads/ExtraBrightness-2.6.0.dmg
# (v2.1, kept in v2.2-v2.4: the owner was confused by several dmg files in several
# folders, so the temp dmg now lives in a scratch dir that is always
# deleted, any old dmg inside this project folder is removed, and the
# single finished dmg lands in ~/Downloads where it is easy to find
# and easy to share.)
#
# Run this on the Mac, AFTER build_app.sh. The DMG is created fresh on
# this machine and ad-hoc signed here, so it is not a quarantined
# download for the person who builds it. If you give the DMG to
# someone else, their Mac WILL quarantine it (it arrives as a
# download) and, because it is ad-hoc signed (Path B — no paid Apple
# Developer account), they will need the one-time "Open Anyway" /
# xattr step described in README.md. Only Path A (Developer ID +
# notarization) removes that; see README.md.

set -euo pipefail

cd "$(dirname "$0")"

VERSION="2.6.0"
APP_NAME="ExtraBrightness"
APP_DIR="${APP_NAME}.app"
VOLUME_NAME="Extra Brightness"
OUT_DIR="${HOME}/Downloads"
[ -d "${OUT_DIR}" ] || OUT_DIR="."
DMG_FINAL="${OUT_DIR}/${APP_NAME}-${VERSION}.dmg"
WORK_DIR="$(mktemp -d)"
DMG_TEMP="${WORK_DIR}/${APP_NAME}-${VERSION}-rw.dmg"

# Remove any old dmg files from this project folder and any older
# ExtraBrightness dmg in Downloads, so afterwards there is exactly
# ONE ExtraBrightness dmg on the machine: the new one.
rm -f ./*.dmg ./*.dmg.sha256
rm -f "${OUT_DIR}"/ExtraBrightness-*.dmg

if [ ! -d "${APP_DIR}" ]; then
    echo "error: ${APP_DIR} not found. Run ./build_app.sh first." >&2
    exit 1
fi

for tool in hdiutil shasum; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "error: ${tool} not found (this script must run on macOS)." >&2
        exit 1
    fi
done

STAGING="$(mktemp -d)"
MOUNT_DIR="$(mktemp -d)"
cleanup() {
    hdiutil detach "${MOUNT_DIR}" >/dev/null 2>&1 || true
    rm -rf "${STAGING}" "${MOUNT_DIR}" "${WORK_DIR}"
}
trap cleanup EXIT

echo "Staging app…"
cp -R "${APP_DIR}" "${STAGING}/"
ln -s /Applications "${STAGING}/Applications"
mkdir -p "${STAGING}/.background"
if [ -f "Resources/dmg-background.png" ]; then
    cp "Resources/dmg-background.png" "${STAGING}/.background/dmg-background.png"
    [ -f "Resources/dmg-background@2x.png" ] && \
        cp "Resources/dmg-background@2x.png" "${STAGING}/.background/dmg-background@2x.png"
fi

echo "Creating read-write DMG…"
rm -f "${DMG_TEMP}" "${DMG_FINAL}"
hdiutil create -srcfolder "${STAGING}" -volname "${VOLUME_NAME}" \
    -format UDRW -ov "${DMG_TEMP}"

echo "Mounting to arrange the window…"
hdiutil attach -readwrite -noverify -noautoopen -mountpoint "${MOUNT_DIR}" "${DMG_TEMP}" >/dev/null

# Best-effort Finder layout: window size, icon positions, background.
# Guarded: a layout failure must not fail the build.
if command -v osascript >/dev/null 2>&1; then
    osascript - "${VOLUME_NAME}" <<'APPLESCRIPT' || echo "warning: Finder layout step failed; DMG still works, icons just won't be pre-arranged."
on run argv
    set volumeName to item 1 of argv
    tell application "Finder"
        tell disk volumeName
            open
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set bounds of container window to {100, 100, 740, 500}
            set viewOptions to the icon view options of container window
            set arrangement of viewOptions to not arranged
            set icon size of viewOptions to 96
            try
                set background picture of viewOptions to file ".background:dmg-background.png"
            end try
            set position of item "ExtraBrightness.app" of container window to {170, 190}
            set position of item "Applications" of container window to {470, 190}
            update without registering applications
            delay 1
            close container window
        end tell
    end tell
end run
APPLESCRIPT
else
    echo "warning: osascript not available; skipping window layout."
fi

sync
hdiutil detach "${MOUNT_DIR}" >/dev/null

echo "Converting to compressed DMG (UDZO)…"
hdiutil convert "${DMG_TEMP}" -format UDZO -imagekey zlib-level=9 -ov -o "${DMG_FINAL}"
rm -f "${DMG_TEMP}"

# Ad-hoc sign the DMG itself (accepted by codesign for disk images).
# Guarded: if a future macOS rejects DMG signing, the DMG still works.
if command -v codesign >/dev/null 2>&1; then
    if codesign --force --sign - --timestamp=none "${DMG_FINAL}" 2>/dev/null; then
        echo "DMG ad-hoc signed."
    else
        echo "warning: codesign did not accept the DMG; continuing unsigned (the .app inside is signed)."
    fi
fi

echo "Checksum (SHA256):"
shasum -a 256 "${DMG_FINAL}"

trap - EXIT
rm -rf "${STAGING}" "${MOUNT_DIR}" "${WORK_DIR}"

echo ""
echo "Done — your ONE dmg file is here:"
echo "  ${DMG_FINAL}"
echo "Next steps:"
echo "  1. Open ${DMG_FINAL} and drag Extra Brightness onto Applications."
echo "  2. Launch it from Applications — look for the sun icon in the menu bar."
echo "  3. To share it, send that same file: ${DMG_FINAL}"
echo "     Friends may get a one-time 'unidentified developer' prompt;"
echo "     see README.md: 'Why macOS warns you'."
