<p align="center"><img src="website/AppIcon.png" width="120" alt="MacBright icon"></p>

# MacBright — Extra Brightness for MacBook Pro XDR

A free, open-source menu-bar app that unlocks the HDR brightness reserve of MacBook Pro Liquid Retina XDR displays — a huge one-tap toggle, a fine-tune drag slider from 1.0× to 3.0×, automatic display detection, six languages (English, 中文， 日本語, Deutsch, Русский, Português), and a Liquid Glass interface.

Requires macOS 13 or later and a MacBook Pro with a Liquid Retina XDR display.

## Download

**[⬇ Download MacBright v2.4.0 (DMG)](https://github.com/EricLauGH/MacBright/releases/latest)**

Open the DMG and drag **Extra Brightness** into Applications. First launch: **right-click the app → Open** (the app is ad-hoc signed, not notarized, so a normal double-click may be blocked by Gatekeeper the first time).

Prefer to build it yourself? The full source code is in this repository (and in MacBright-v2.4.0-source.zip): unzip if needed, then run ./build_app.sh and ./make_dmg.sh on a Mac to build the app and its DMG locally.

## Screenshots

<p align="center">
<img src="docs/screenshots/screenshot-popover-on.png" width="300" alt="Extra Brightness ON at the recommended 1.5x">
<img src="docs/screenshots/screenshot-popover-off.png" width="300" alt="Extra Brightness OFF, with the Recommended button">
</p>
<p align="center">
<img src="docs/screenshots/screenshot-popover-zh.png" width="300" alt="Chinese interface">
<img src="docs/screenshots/screenshot-settings.png" width="300" alt="Settings window">
</p>

## Features

- Huge animated ON/OFF switch — one tap for up to 3.0× brightness (≈1500 nit peak on XDR panels)
- Free-drag slider for fine tuning, plus a one-click Recommended level (1.5×)
- Automatic display check: panel, chip and current headroom, with a clear supported / not-supported result
- Six languages with symbol badges — no flags, language is not a country
- Settings: Launch at Login (real system status) and restore-last-state
- Honest "Good to know" notes about HDR clipping, heat and white crush

Support the project: https://ko-fi.com/laueric

Developed by Eric Lau · gogoericlou@gmail.com
Independent project — not affiliated with BetterDisplay or Apple. MIT licensed.
