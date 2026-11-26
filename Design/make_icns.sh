#!/bin/bash
# Rebuilds Resources/AppIcon.icns on a Mac from Design/AppIcon.iconset
# using Apple's iconutil. (The .icns committed in Resources/ was built
# with Python Pillow; this script is the native fallback / refresh.)
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v iconutil >/dev/null 2>&1; then
    echo "error: iconutil not found (this script must run on macOS)." >&2
    exit 1
fi

iconutil -c icns Design/AppIcon.iconset -o Resources/AppIcon.icns
echo "Done: Resources/AppIcon.icns"
